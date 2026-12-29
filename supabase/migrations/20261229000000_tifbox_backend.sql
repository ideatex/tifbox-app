-- TIFBOX backend: everything the customer app, the kitchen app, the rider app and the admin panel need, for an empty Supabase project.
-- Installed by database_migration/setup.py. It stops on a project that already has tables.
set client_min_messages = warning; set check_function_bodies = false;
do $$ begin if exists (select 1 from pg_class where relnamespace = 'public'::regnamespace and relkind = 'r') then raise exception 'This project is not empty.'; end if; end $$;
create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions; create extension if not exists "uuid-ossp" with schema extensions; create extension if not exists pg_trgm with schema extensions;
-- New functions and tables are closed until a line below opens them. Supabase opens them for visitors by default.
alter default privileges in schema public revoke all on functions from public, anon, authenticated; alter default privileges revoke execute on functions from public;
alter default privileges in schema public revoke all on tables from anon, authenticated; alter default privileges in schema public revoke all on sequences from anon, authenticated;
set search_path = '';

CREATE TYPE public.assignment_type AS ENUM (
    'auto',
    'manual'
);

CREATE TYPE public.credit_request_status AS ENUM (
    'PENDING',
    'APPROVED',
    'REJECTED'
);

CREATE TYPE public.credit_session_type AS ENUM (
    'morning',
    'evening',
    'both'
);

CREATE TYPE public.duty_status AS ENUM (
    'ON_DUTY',
    'OFF_DUTY'
);

CREATE TYPE public.handover_slot AS ENUM (
    'morning',
    'evening'
);

CREATE TYPE public.handover_status AS ENUM (
    'open',
    'received_confirmed',
    'return_pending',
    'closed'
);

CREATE TYPE public.meal_slot AS ENUM (
    'morning',
    'evening',
    'breakfast',
    'lunch',
    'dinner'
);

CREATE TYPE public.meal_status AS ENUM (
    'scheduled',
    'delivered',
    'held',
    'cancelled',
    'out_for_delivery',
    'prepared',
    'picked_up',
    'box_collected',
    'box_returned',
    'ready_to_deliver',
    'preparing',
    'returned',
    'ACCEPTED',
    'PREPARING',
    'READY_FOR_DISPATCH',
    'OUT_FOR_DELIVERY',
    'DELIVERED',
    'RETURNED',
    'CANCELLED',
    'REFUNDED',
    'COMPLETED',
    'completed',
    'REJECTED'
);

CREATE TYPE public.meal_type AS ENUM (
    'STUDENT',
    'OFFICE',
    'HEALTHY'
);

CREATE TYPE public.order_status AS ENUM (
    'pending',
    'completed',
    'cancelled',
    'refunded',
    'placed',
    'accepted',
    'preparing',
    'ready_for_pickup',
    'ready_to_deliver',
    'Assigned',
    'Vendor Assigned',
    'Order Ready',
    'Handed Over',
    'Order Picked Up',
    'Delivered',
    'Tiffin Returned',
    'New Order',
    'Accepted',
    'Preparing',
    'Ready for Delivery',
    'Picked Up',
    'ACCEPTED',
    'REJECTED',
    'READY_FOR_DISPATCH',
    'OUT_FOR_DELIVERY',
    'DELIVERED',
    'RETURNED',
    'PREPARING',
    'COMPLETED',
    'PENDING'
);

CREATE TYPE public.order_type AS ENUM (
    'NORMAL',
    'CREDIT'
);

CREATE TYPE public.payment_status AS ENUM (
    'PENDING',
    'PAY_LATER',
    'PAID',
    'CANCELLED',
    'PARTIAL'
);

CREATE TYPE public.plan_type AS ENUM (
    'trial',
    'weekly',
    'monthly'
);

CREATE TYPE public.subscription_status AS ENUM (
    'active',
    'expired',
    'paused'
);

CREATE TYPE public.user_role AS ENUM (
    'customer',
    'delivery',
    'vendor',
    'admin'
);

CREATE TYPE public.vendor_meal_type AS ENUM (
    'STUDENT',
    'OFFICE',
    'HEALTHY'
);

CREATE TYPE public.vendor_zone_type AS ENUM (
    'Zone A',
    'Zone B',
    'Zone C'
);

CREATE FUNCTION public._tifbox_address_problem(p_details text, p_landmark text, p_locality text, p_city text, p_pincode text) RETURNS text
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public', 'pg_temp'
    AS $_$
  select case
    when length(trim(coalesce(p_details, ''))) not between 4 and 200 or p_details !~ '[^\s0-9.,/#-]' then 'BAD_ADDRESS'
    when greatest(length(p_landmark), length(p_locality), length(p_city)) > 100 then 'BAD_ADDRESS'
    when coalesce(p_pincode, '') <> '' and p_pincode !~ '^[1-9][0-9]{5}$' then 'BAD_PINCODE' end
$_$;

CREATE TABLE public.addresses (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid,
    type text DEFAULT 'Home'::text,
    is_default boolean DEFAULT false,
    details text NOT NULL,
    landmark text,
    pincode text,
    created_at timestamp with time zone DEFAULT now(),
    latitude numeric(10,8),
    longitude numeric(11,8),
    city text,
    locality text,
    updated_at timestamp with time zone
);

CREATE FUNCTION public._tifbox_address_text(a public.addresses) RETURNS text
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public', 'pg_temp'
    AS $$
  select concat_ws(', ', nullif(a.details, ''), nullif(a.landmark, ''), nullif(a.locality, ''), nullif(a.city, ''), nullif(a.pincode, ''))
$$;

CREATE FUNCTION public._tifbox_assign(p_order_id uuid, p_vendor_id uuid, p_rider uuid, p_note text, p_slot text DEFAULT NULL::text) RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $_$
declare o orders; v_loc uuid; d order_deliveries; a addresses; v_slot text := _tifbox_slot(p_slot); v_moved text[] := '{}';
begin
  select * into o from orders where id = p_order_id for update;
  if not found then raise exception 'Order not found.'; end if;
  if p_rider is not null and not exists (select 1 from profiles where id = p_rider and role = 'delivery' and coalesce(is_active, true)) then
    raise exception 'Choose an active delivery partner.';
  end if;
  if p_slot is not null and (v_slot is null or v_slot not in ('lunch', 'dinner')) then raise exception 'Choose lunch or dinner.'; end if;

  -- Orders whose deliveries are kept apart: each half has its own kitchen and rider.
  if v_slot is not null then perform _tifbox_split(o.id); end if;
  if exists (select 1 from order_deliveries where order_id = o.id) then
    if p_vendor_id is null then raise exception 'Choose a kitchen.'; end if;
    for d in select * from order_deliveries where order_id = o.id and (v_slot is null or slot = v_slot) order by slot = 'dinner' for update loop
      v_loc := d.vendor_location_id;
      if p_vendor_id is distinct from d.vendor_id then
        select * into a from addresses where id = d.address_id;
        v_loc := _tifbox_outlet(p_vendor_id, a.latitude, a.longitude);
        if v_loc is null then raise exception 'That kitchen does not deliver to the % address.', d.slot; end if;
        if not _tifbox_vendor_slots(p_vendor_id) @> array[d.slot] then raise exception 'That kitchen does not cook %.', d.slot; end if;
        v_moved := v_moved || d.slot;
      end if;
      update order_deliveries set vendor_id = p_vendor_id, vendor_location_id = v_loc, updated_at = now() where order_id = o.id and slot = d.slot;
      update meals_ledger set vendor_id = p_vendor_id, vendor_location_id = v_loc, delivery_partner_id = p_rider, updated_at = now()
        where order_id = o.id and _tifbox_slot(slot::text) = d.slot and _tifbox_rank(status::text) < 5;
      insert into order_vendor_assignments (order_id, previous_vendor_id, new_vendor_id, previous_rider_id, new_rider_id, assigned_by, note)
      values (o.id, d.vendor_id, p_vendor_id, o.delivery_partner_id, p_rider, auth.uid(), initcap(d.slot) || ': ' || p_note);
    end loop;
    perform _tifbox_order_head(o.id);
    -- The order shows the rider of its first kitchen.
    update orders set delivery_partner_id = case when vendor_id = p_vendor_id then p_rider when delivery_partner_id is not distinct from p_rider then null else delivery_partner_id end, assignment_type = 'manual', assigned_at = now(), updated_by = auth.uid(),
      assignment_status = case when exists (select 1 from meals_ledger where order_id = o.id and _tifbox_rank(status::text) < 5 and delivery_partner_id is null) then 'WAITING_FOR_DELIVERY_ASSIGNMENT' else 'ASSIGNED' end where id = o.id;
    if cardinality(v_moved) > 0 then
      perform _tifbox_notify(o.user_id, 'order', 'Your kitchen has changed', (select coalesce(kitchen_name, name) from vendors where id = p_vendor_id) || ' will cook your ' ||
        case when cardinality(v_moved) = 2 then 'remaining meals' when v_moved[1] = 'lunch' then 'lunches' else 'dinners' end || '. Your price and plan stay the same.', o.id);
    end if;
    return true;
  end if;

  v_loc := o.vendor_location_id;
  if p_vendor_id is distinct from o.vendor_id then
    select id into v_loc from vendor_locations where vendor_id = p_vendor_id and coalesce(active, true) order by is_default desc nulls last limit 1;
    if v_loc is null then raise exception 'That kitchen has no active location.'; end if;
  end if;
  update orders set vendor_id = p_vendor_id, vendor_location_id = v_loc, delivery_partner_id = p_rider, assignment_type = 'manual',
    assignment_status = case when p_rider is null then 'WAITING_FOR_DELIVERY_ASSIGNMENT' else 'ASSIGNED' end,
    assigned_at = now(), updated_by = auth.uid(), updated_at = now() where id = o.id;
  -- assigned_by is uuid in the live database and text in the repository.
  execute format('update orders set assigned_by = $1::%s where id = $2',
    (select format_type(atttypid, null) from pg_attribute where attrelid = 'public.orders'::regclass and attname = 'assigned_by')) using auth.uid()::text, o.id;
  update meals_ledger set vendor_id = p_vendor_id, vendor_location_id = v_loc, delivery_partner_id = p_rider, updated_at = now()
    where order_id = o.id and _tifbox_rank(status::text) < 5;
  insert into order_vendor_assignments (order_id, previous_vendor_id, new_vendor_id, previous_rider_id, new_rider_id, assigned_by, note)
  values (o.id, o.vendor_id, p_vendor_id, o.delivery_partner_id, p_rider, auth.uid(), p_note);
  if o.vendor_id is not null and p_vendor_id is distinct from o.vendor_id then
    perform _tifbox_notify(o.user_id, 'order', 'Your kitchen has changed',
      (select coalesce(kitchen_name, name) from vendors where id = p_vendor_id) || ' will cook your remaining meals. Your price and plan stay the same.', o.id);
  end if;
  return true;
end $_$;

CREATE FUNCTION public._tifbox_cash_news() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
begin
  if new.order_id is not null and new.amount > 0 then
    perform _tifbox_notify((select user_id from orders where id = new.order_id), 'payment', '₹' || trim(to_char(new.amount, 'FM999990.##'), '.') || ' received',
      case when coalesce(new.pending_amount_after, 0) > 0 then '₹' || trim(to_char(new.pending_amount_after, 'FM999990.##'), '.') || ' is still due.' else 'Your order is fully paid. Thank you.' end, new.order_id);
  end if;
  return new;
end $$;

CREATE FUNCTION public._tifbox_check_address() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare v text;
begin
  if current_user not in ('authenticated', 'anon') or is_admin(auth.uid()) then return new; end if;
  -- An older address that breaks a rule can still be made the main one.
  if tg_op = 'UPDATE' and (new.details, new.landmark, new.locality, new.city, new.pincode, new.latitude, new.longitude) is not distinct from
     (old.details, old.landmark, old.locality, old.city, old.pincode, old.latitude, old.longitude) then return new; end if;
  v := _tifbox_address_problem(new.details, new.landmark, new.locality, new.city, new.pincode);
  if v is not null then raise exception '%', v; end if;
  if (new.latitude is null) <> (new.longitude is null) or new.latitude not between 6 and 38 or new.longitude not between 68 and 98 then raise exception 'BAD_PLACE'; end if;
  return new;
end $$;

CREATE FUNCTION public._tifbox_check_profile() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'public', 'pg_temp'
    AS $$
begin
  if current_user not in ('authenticated', 'anon') or old.role <> 'customer' or is_admin(auth.uid()) then return new; end if;
  if new.full_name is distinct from old.full_name then
    new.full_name := _tifbox_name(new.full_name);
    if new.full_name is null then raise exception 'BAD_NAME'; end if;
  end if;
  if new.email is distinct from old.email then
    new.email := nullif(lower(trim(new.email)), '');
    if new.email is not null and not _tifbox_email_ok(new.email) then raise exception 'BAD_EMAIL'; end if;
  end if;
  if new.phone is distinct from old.phone then
    -- The number is what people sign in with. Only the verified one can be written.
    if _tifbox_sign_in_phone() is not null then
      if _tifbox_phone(new.phone) is distinct from _tifbox_sign_in_phone() then raise exception 'PHONE_LOCKED'; end if;
    -- A website account that signs in with an email may still set a number, but not one that is taken.
    elsif _tifbox_phone(new.phone) is null then raise exception 'BAD_PHONE';
    elsif _tifbox_phone_taken(_tifbox_phone(new.phone)) then raise exception 'PHONE_IN_USE';
    end if;
  end if;
  return new;
end $$;

CREATE FUNCTION public._tifbox_cost(p_vendor uuid, p_plan uuid, p_meal text, p_price numeric) RETURNS numeric
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
  select coalesce((select vendor_price from vendor_prices where vendor_id = p_vendor and plan_id = p_plan and meal_type::text = p_meal limit 1),
    (select nullif(negotiated_price, 0) from vendors where id = p_vendor), round(p_price * 0.75))
$$;

CREATE FUNCTION public._tifbox_create_person(p_role public.user_role, p_name text, p_phone text, p_email text DEFAULT NULL::text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare v_id uuid := gen_random_uuid(); v text := _tifbox_phone(p_phone); v_name text := _tifbox_name(p_name); v_email text := nullif(lower(trim(coalesce(p_email, ''))), '');
begin
  if v_name is null then raise exception 'Enter the full name, using letters only.'; end if;
  if v is null then raise exception 'Enter a valid 10-digit mobile number.'; end if;
  if v_email is not null and not _tifbox_email_ok(v_email) then raise exception 'Enter a valid email address.'; end if;
  perform pg_advisory_xact_lock(hashtextextended('tifbox_phone:' || v, 0));
  if exists (select 1 from auth.users where phone = '91' || v)
     or exists (select 1 from profiles where _tifbox_phone(phone) = v and role = p_role and coalesce(status, 'active') <> 'deleted') then
    raise exception 'This mobile number already has a TIFBOX account.';
  end if;
  if v_email is not null and exists (select 1 from profiles where lower(email) = v_email) then raise exception 'This email address already has a TIFBOX account.'; end if;
  -- Empty strings, not nulls: the sign-in server cannot read nulls in these.
  insert into auth.users (instance_id, id, aud, role, phone, phone_confirmed_at, encrypted_password, raw_app_meta_data, raw_user_meta_data,
      created_at, updated_at, confirmation_token, email_change, email_change_token_new, recovery_token, is_super_admin)
  values ('00000000-0000-0000-0000-000000000000', v_id, 'authenticated', 'authenticated', '91' || v, now(), '',
      jsonb_build_object('provider', 'phone', 'providers', jsonb_build_array('phone'), 'role', p_role), jsonb_build_object('full_name', v_name), now(), now(), '', '', '', '', false);
  insert into auth.identities (id, user_id, identity_data, provider, provider_id, last_sign_in_at, created_at, updated_at)
  values (gen_random_uuid(), v_id, jsonb_build_object('sub', v_id, 'phone', '91' || v), 'phone', v_id::text, now(), now(), now());
  update profiles set full_name = v_name, phone = v, email = v_email, status = 'active', is_active = true, created_by_id = auth.uid() where id = v_id;
  return v_id;
end $$;

CREATE FUNCTION public._tifbox_cutoff(p_vendor uuid, p_slot text) RETURNS time without time zone
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
  select coalesce((select min(order_cutoff) from vendor_slots where vendor_id = p_vendor and active and _tifbox_slot(slot_name) = p_slot),
    (case when p_slot = 'dinner' then _tifbox_setting('eveningCutoff', '17:00') else _tifbox_setting('morningCutoff', '09:00') end)::time)
$$;

CREATE FUNCTION public._tifbox_day_problem(p_vendor uuid, p_slot text, p_day date) RETURNS text
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare v_now timestamp := now() at time zone 'Asia/Kolkata';
begin
  if not _tifbox_vendor_slots(p_vendor) @> array[p_slot] then return 'SLOT_UNAVAILABLE'; end if;
  if p_day is null or p_day < v_now::date or p_day > v_now::date + 60 then return 'BAD_DATE'; end if;
  if not extract(isodow from p_day)::int = any (_tifbox_weekdays(p_vendor, p_slot)) then return 'NOT_A_DELIVERY_DAY'; end if;
  if _tifbox_hold_for(p_vendor, null, p_day, p_slot) is not null then return 'KITCHEN_ON_HOLD'; end if;
  if p_day = v_now::date and v_now::time >= _tifbox_cutoff(p_vendor, p_slot) then return 'SLOT_CLOSED'; end if;
  return null;
end $$;

CREATE FUNCTION public._tifbox_days(a date, b date) RETURNS text
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public', 'pg_temp'
    AS $$
  select to_char(a, 'FMDD Mon') || case when b > a then ' to ' || to_char(b, 'FMDD Mon') else '' end
$$;

CREATE FUNCTION public._tifbox_delivery_problem(p_vendor uuid, p_lat numeric, p_lng numeric, p_slot text, p_meal text, p_plan uuid) RETURNS text
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
begin
  if not exists (select 1 from vendors where id = p_vendor and is_active and deleted_at is null) then return 'KITCHEN_UNAVAILABLE'; end if;
  if _tifbox_outlet(p_vendor, p_lat, p_lng) is null then return 'OUT_OF_RANGE'; end if;
  if not _tifbox_vendor_slots(p_vendor) @> array[p_slot] then return 'SLOT_UNAVAILABLE'; end if;
  if not p_meal = any (_tifbox_meal_types(p_vendor)) then return 'MEAL_UNAVAILABLE'; end if;
  if exists (select 1 from vendor_plans x where x.vendor_id = p_vendor and x.plan_id = p_plan and x.meal_type::text = p_meal and not x.is_active) then return 'PLAN_UNAVAILABLE'; end if;
  return null;
end $$;

CREATE FUNCTION public._tifbox_discount(p_code text, p_amount numeric) RETURNS TABLE(code text, discount numeric)
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
#variable_conflict use_column
declare c coupons;
begin
  select * into c from coupons where upper(coupons.code) = upper(trim(p_code)) limit 1;
  if not found then raise exception 'COUPON_UNKNOWN'; end if;
  if c.expiry_date is not null and c.expiry_date < now() then raise exception 'COUPON_EXPIRED'; end if;
  if c.usage_limit is not null and coalesce(c.used_count, 0) >= c.usage_limit then raise exception 'COUPON_USED_UP'; end if;
  if p_amount < coalesce(c.min_amount, 0) then raise exception 'COUPON_MIN_AMOUNT'; end if;
  return query select c.code, greatest(0, least(p_amount,
    case when c.discount_type = 'flat' then c.value else least(round(p_amount * c.value / 100), coalesce(c.max_discount, p_amount)) end));
end $$;

CREATE FUNCTION public._tifbox_email_ok(p text) RETURNS boolean
    LANGUAGE sql IMMUTABLE
    AS $_$
  select length(p) <= 120 and p ~ '^[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}$'
$_$;

CREATE FUNCTION public._tifbox_end_unpaid() RETURNS integer
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare o orders; n int := 0;
begin
  for o in select * from orders where payment_method = 'upi' and payment_status::text = 'PENDING' and lower(status::text) not in ('cancelled', 'rejected', 'refunded', 'completed') for update skip locked loop
    if now() > _tifbox_pay_until(o) and not exists (select 1 from payments where order_id = o.id and status = 'submitted') then
      perform set_config('tifbox.cancel_reason', 'no UPI payment reached the kitchen before the cut-off.', true);
      update orders set status = 'cancelled', updated_at = now() where id = o.id; n := n + 1;
    end if;
  end loop;
  perform set_config('tifbox.cancel_reason', '', true);
  return n;
end $$;

CREATE FUNCTION public._tifbox_guard_image() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'public', 'pg_temp'
    AS $$
begin
  if current_user = 'authenticated' and not is_admin(auth.uid()) then
    if tg_op = 'INSERT' or new.image_url is distinct from old.image_url then new.approved := false;
    elsif new.approved is distinct from old.approved then raise exception 'NOT_ALLOWED'; end if;
  end if;
  return new;
end $$;

CREATE FUNCTION public._tifbox_guard_meal() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'public', 'pg_temp'
    AS $$
begin
  if current_user = 'authenticated' and not is_admin(auth.uid())
     and (new.collected_cash is distinct from old.collected_cash or new.pending_amount is distinct from old.pending_amount
          or new.payment_status is distinct from old.payment_status or new.user_id is distinct from old.user_id
          or new.order_id is distinct from old.order_id or new.delivery_date is distinct from old.delivery_date) then
    raise exception 'NOT_ALLOWED';
  end if;
  return new;
end $$;

CREATE FUNCTION public._tifbox_guard_order() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'public', 'pg_temp'
    AS $$
begin
  if current_user not in ('authenticated', 'anon') or is_admin(auth.uid()) then return new; end if;
  if tg_op = 'INSERT' then
    if new.user_id is distinct from auth.uid() and not _tifbox_serves(new.user_id) then raise exception 'NOT_ALLOWED'; end if;
    if new.payment_status::text = 'PAID' then raise exception 'NOT_ALLOWED'; end if;
  elsif (to_jsonb(new) - array['status', 'delivery_partner_id', 'morning_status', 'evening_status', 'accepted_at', 'preparing_at', 'prepared_at', 'ready_at', 'handed_over_at', 'picked_up_at', 'delivered_at', 'returned_at', 'completed_at', 'updated_at', 'updated_by'])
     is distinct from (to_jsonb(old) - array['status', 'delivery_partner_id', 'morning_status', 'evening_status', 'accepted_at', 'preparing_at', 'prepared_at', 'ready_at', 'handed_over_at', 'picked_up_at', 'delivered_at', 'returned_at', 'completed_at', 'updated_at', 'updated_by']) then
    raise exception 'NOT_ALLOWED';
  end if;
  return new;
end $$;

CREATE FUNCTION public._tifbox_guard_rating() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'public', 'pg_temp'
    AS $$
begin
  if current_user in ('authenticated', 'anon') and not is_admin(auth.uid()) then new.hidden := case when tg_op = 'UPDATE' then old.hidden else false end; end if;
  return new;
end $$;

CREATE FUNCTION public._tifbox_guard_subscription() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'public', 'pg_temp'
    AS $$
begin
  if current_user not in ('authenticated', 'anon') or is_admin(auth.uid()) then return new; end if;
  if tg_op = 'INSERT' then
    if not _tifbox_serves(new.user_id) then raise exception 'NOT_ALLOWED'; end if;
  elsif (to_jsonb(new) - array['status', 'hold_reason', 'hold_start_date', 'hold_end_date', 'hold_timestamp', 'held_by_vendor_id', 'updated_at'])
     is distinct from (to_jsonb(old) - array['status', 'hold_reason', 'hold_start_date', 'hold_end_date', 'hold_timestamp', 'held_by_vendor_id', 'updated_at']) then
    raise exception 'NOT_ALLOWED';
  end if;
  return new;
end $$;

CREATE FUNCTION public._tifbox_guard_vendor() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'public', 'pg_temp'
    AS $$
begin
  if current_user in ('authenticated', 'anon') and not is_admin(auth.uid())
     and (to_jsonb(new) - array['kitchen_name','logo_url','banner_url','description','active_slots','is_veg','cuisine','eta','phone','contact_name','updated_at'])
         is distinct from
         (to_jsonb(old) - array['kitchen_name','logo_url','banner_url','description','active_slots','is_veg','cuisine','eta','phone','contact_name','updated_at']) then
    raise exception 'NOT_ALLOWED';
  end if;
  return new;
end $$;

CREATE FUNCTION public._tifbox_hold_days(p_subscription uuid) RETURNS integer
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
  select count(distinct original_date)::int from kitchen_hold_meals where subscription_id = p_subscription and restored_at is null
$$;

CREATE TABLE public.kitchen_holds (
    id uuid NOT NULL,
    vendor_id uuid NOT NULL,
    start_date date NOT NULL,
    end_date date NOT NULL,
    slots text[] NOT NULL,
    subscription_ids uuid[],
    reason text NOT NULL,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    resumed_from date,
    resumed_at timestamp with time zone,
    resumed_by uuid,
    holiday_id uuid,
    CONSTRAINT kitchen_holds_check CHECK (((end_date >= start_date) AND ((end_date - start_date) <= 30))),
    CONSTRAINT kitchen_holds_reason_check CHECK (((length(reason) >= 3) AND (length(reason) <= 200))),
    CONSTRAINT kitchen_holds_slots_check CHECK (((slots <@ ARRAY['lunch'::text, 'dinner'::text]) AND (cardinality(slots) > 0)))
);

CREATE FUNCTION public._tifbox_hold_end(h public.kitchen_holds) RETURNS date
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public', 'pg_temp'
    AS $$
  select least(h.end_date, coalesce(h.resumed_from - 1, h.end_date))
$$;

CREATE FUNCTION public._tifbox_hold_for(p_vendor uuid, p_subscription uuid, p_day date, p_slot text) RETURNS uuid
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
  select h.id from kitchen_holds h where h.vendor_id = p_vendor and p_day between h.start_date and _tifbox_hold_end(h) and _tifbox_slot(p_slot) = any (h.slots)
    and (h.subscription_ids is null or p_subscription = any (h.subscription_ids)) order by h.subscription_ids is not null, h.created_at limit 1
$$;

CREATE FUNCTION public._tifbox_hold_kitchen(p_vendor uuid) RETURNS uuid
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
begin
  if p_vendor is not null and _tifbox_staff_ok() then return (select id from vendors where id = p_vendor); end if;
  if p_vendor is not null and p_vendor is distinct from get_vendor_id(auth.uid()) then raise exception 'NOT_ALLOWED'; end if;
  return _tifbox_my_kitchen();
end $$;

CREATE FUNCTION public._tifbox_hold_meal(p_hold uuid, p_meal uuid) RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare m meals_ledger; h kitchen_holds; v_day date; v_slot text;
begin
  select * into m from meals_ledger where id = p_meal for update;
  if m.id is null or lower(m.status::text) = 'held' or _tifbox_rank(m.status::text) > 1 or m.delivery_date < _tifbox_today() then return false; end if;
  select * into h from kitchen_holds where id = p_hold;
  v_slot := _tifbox_slot(m.slot::text);
  select greatest(max(x.delivery_date), _tifbox_hold_end(h) + 1) into v_day from meals_ledger x
    where _tifbox_rank(x.status::text) <> 9 and case when m.subscription_id is not null then x.subscription_id = m.subscription_id else x.subscription_id is null and x.user_id = m.user_id end;
  while exists (select 1 from meals_ledger x where x.delivery_date = v_day and _tifbox_slot(x.slot::text) = v_slot and _tifbox_rank(x.status::text) <> 9
                  and case when m.subscription_id is not null then x.subscription_id = m.subscription_id else x.subscription_id is null and x.user_id = m.user_id end)
     or _tifbox_hold_for(m.vendor_id, m.subscription_id, v_day, v_slot) is not null
     or not extract(isodow from v_day)::int = any (_tifbox_weekdays(m.vendor_id, v_slot)) loop
    v_day := v_day + 1;
  end loop;
  insert into kitchen_hold_meals (hold_id, meal_id, subscription_id, user_id, original_date, moved_to, slot) values (h.id, m.id, m.subscription_id, m.user_id, m.delivery_date, v_day, v_slot);
  update meals_ledger set delivery_date = v_day, status = 'scheduled', updated_at = now(), updated_by = auth.uid() where id = m.id;
  return true;
end $$;

CREATE FUNCTION public._tifbox_hold_sync(p_subscription uuid, p_days_before integer) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare h kitchen_holds; v_last date; v_delta int := _tifbox_hold_days(p_subscription) - p_days_before;
begin
  if p_subscription is null then return; end if;
  select max(delivery_date) into v_last from meals_ledger where subscription_id = p_subscription and _tifbox_rank(status::text) <> 9;
  select k.* into h from kitchen_holds k where _tifbox_hold_end(k) >= _tifbox_today() and _tifbox_hold_end(k) >= k.start_date
    and exists (select 1 from kitchen_hold_meals x where x.hold_id = k.id and x.subscription_id = p_subscription and x.restored_at is null) order by k.start_date limit 1;
  update subscriptions set updated_at = now(),
    expiry_date = case when v_delta = 0 then expiry_date else greatest(expiry_date + make_interval(days => v_delta), (v_last + 1)::timestamp at time zone 'Asia/Kolkata' - interval '1 second') end,
    held_by_vendor_id = h.vendor_id, hold_start_date = h.start_date, hold_end_date = case when h.id is not null then _tifbox_hold_end(h) end, hold_reason = h.reason
  where id = p_subscription;
end $$;

CREATE FUNCTION public._tifbox_inner_admin_grant_and_schedule_credit(target_user_id uuid, plan_id uuid, meals_qty integer, start_date date, target_slot text, admin_note text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    AS $$
DECLARE
    current_admin_id uuid;
    v_price numeric;
    v_plan_meals integer;
    v_per_meal_price numeric;
    v_date date;
    v_count integer := 0;
    v_address_id uuid;
BEGIN
    current_admin_id := auth.uid();
    v_date := start_date;

    -- 1. Get Plan Pricing Info
    SELECT price, meals_count INTO v_price, v_plan_meals 
    FROM public.plans 
    WHERE id = plan_id;

    IF v_price IS NULL OR v_plan_meals IS NULL OR v_plan_meals = 0 THEN
        RAISE EXCEPTION 'Invalid plan selected or plan has no meals.';
    END IF;

    v_per_meal_price := v_price / v_plan_meals;

    -- 2. Find user default address
    SELECT id INTO v_address_id 
    FROM public.addresses 
    WHERE user_id = target_user_id 
    ORDER BY is_default DESC, created_at DESC 
    LIMIT 1;

    -- 3. Upsert user_credits balance
    INSERT INTO public.user_credits (user_id, meal_balance, total_granted_meals, updated_at)
    VALUES (target_user_id, meals_qty, meals_qty, now())
    ON CONFLICT (user_id) 
    DO UPDATE SET 
        meal_balance = public.user_credits.meal_balance + EXCLUDED.meal_balance,
        total_granted_meals = public.user_credits.total_granted_meals + EXCLUDED.total_granted_meals,
        updated_at = now();

    -- 4. Schedule Meals in Ledger
    WHILE v_count < meals_qty LOOP
        -- Skip dates that already have a meal scheduled for this slot
        IF NOT EXISTS (
            SELECT 1 FROM public.meals_ledger 
            WHERE user_id = target_user_id 
            AND delivery_date = v_date 
            AND slot = target_slot::public.meal_slot
            AND status != 'cancelled'::public.meal_status
        ) THEN
            INSERT INTO public.meals_ledger (
                user_id,
                delivery_date,
                slot,
                status,
                is_credit_meal,
                credit_price,
                address_id
            ) VALUES (
                target_user_id,
                v_date,
                target_slot::public.meal_slot,
                'scheduled'::public.meal_status,
                true,
                v_per_meal_price,
                v_address_id
            );
            
            v_count := v_count + 1;
        END IF;
        
        v_date := v_date + 1;
        
        -- Safety break to prevent infinite loop if many dates are taken
        IF v_date > start_date + interval '90 days' THEN
            EXIT;
        END IF;
    END LOOP;

    -- 5. Update user_credits with usage stats and outstanding amount
    UPDATE public.user_credits
    SET 
        meal_balance = meal_balance - v_count,
        total_used_meals = total_used_meals + v_count,
        outstanding_amount = COALESCE(outstanding_amount, 0) + (v_count * v_per_meal_price),
        updated_at = now()
    WHERE user_id = target_user_id;

    -- 6. Log Transaction
    INSERT INTO public.credit_transactions (user_id, admin_id, type, amount, meals_count, note)
    VALUES (
        target_user_id, 
        current_admin_id, 
        'GRANT', 
        (v_count * v_per_meal_price), 
        v_count, 
        admin_note || ' (Scheduled ' || v_count || ' meals)'
    );

END;
$$;

CREATE FUNCTION public._tifbox_inner_admin_settle_credit(target_user_id uuid, settle_amount numeric, payment_mode text, admin_note text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    AS $$
DECLARE
    current_admin_id uuid;
BEGIN
    current_admin_id := auth.uid();

    -- Update user_credits
    UPDATE public.user_credits
    SET 
        outstanding_amount = GREATEST(0, outstanding_amount - settle_amount),
        settled_amount = settled_amount + settle_amount,
        updated_at = now()
    WHERE user_id = target_user_id;

    -- Log Transaction
    INSERT INTO public.credit_transactions (user_id, admin_id, type, amount, note)
    VALUES (target_user_id, current_admin_id, 'SETTLE', settle_amount, admin_note || ' (' || payment_mode || ')');
END;
$$;

CREATE FUNCTION public._tifbox_inner_allocate_user_monthly_credits(p_user_id uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    AS $$
DECLARE
    v_month integer;
    v_year integer;
    v_limit integer;
BEGIN
    v_month := EXTRACT(MONTH FROM CURRENT_DATE);
    v_year := EXTRACT(YEAR FROM CURRENT_DATE);
    
    -- Fetch the limit from settings, fallback to 10 if not found
    SELECT monthly_limit INTO v_limit 
    FROM public.user_credit_settings 
    WHERE user_id = p_user_id;
    
    IF v_limit IS NULL THEN v_limit := 10; END IF;

    INSERT INTO public.user_monthly_pay_later_credits (user_id, month, year, credit_limit, available_credits)
    VALUES (p_user_id, v_month, v_year, v_limit, v_limit)
    ON CONFLICT (user_id, month, year) 
    DO UPDATE SET 
        credit_limit = EXCLUDED.credit_limit,
        available_credits = EXCLUDED.credit_limit - public.user_monthly_pay_later_credits.used_credits,
        updated_at = now();
END;
$$;

CREATE FUNCTION public._tifbox_kitchen_rating() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
begin
  perform _tifbox_rate_kitchen((select vendor_id from meals_ledger where id = coalesce(new.meal_id, old.meal_id)));
  return null;
end $$;

CREATE FUNCTION public._tifbox_log(p_action text, p_entity text, p_id uuid, p_details jsonb) RETURNS void
    LANGUAGE sql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
  insert into audit_logs (action, entity_type, entity_id, admin_id, details) values (p_action, p_entity, p_id, auth.uid(), p_details)
$$;

CREATE FUNCTION public._tifbox_meal_news() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare w text := _tifbox_meal_word(new.slot::text); v_from int := _tifbox_rank(old.status::text); v_to int := _tifbox_rank(new.status::text);
begin
  if v_from = v_to then return new; end if;
  if v_to = 4 then perform _tifbox_notify(new.user_id, 'delivery', 'Your ' || w || ' is on the way', 'Please keep your phone nearby.', new.order_id);
  elsif v_to = 5 then perform _tifbox_notify(new.user_id, 'delivery', 'Your ' || w || ' was delivered', 'Enjoy your meal. You can rate it in My Orders.', new.order_id);
  elsif v_to = 9 and exists (select 1 from orders where id = new.order_id and lower(status::text) not in ('cancelled', 'rejected', 'refunded'))
        and (new.status::text <> 'REJECTED' or exists (select 1 from orders where id = new.order_id and accepted_at is not null)) then
    perform _tifbox_notify(new.user_id, 'delivery', initcap(w) || ' on ' || to_char(new.delivery_date, 'FMDD Mon') || ' was cancelled',
      'We are sorry. Please contact TIFBOX support if you need help.', new.order_id);
  end if;
  return new;
end $$;

CREATE FUNCTION public._tifbox_meal_on_hold_day() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare v uuid; v_before int;
begin
  if tg_op = 'UPDATE' and lower(old.status::text) <> 'held' and new.vendor_id is not distinct from old.vendor_id then return null; end if;
  if new.vendor_id is null or new.delivery_date < _tifbox_today() then return null; end if;
  v := _tifbox_hold_for(new.vendor_id, new.subscription_id, new.delivery_date, new.slot::text);
  if v is null then return null; end if;
  v_before := _tifbox_hold_days(new.subscription_id);
  if _tifbox_hold_meal(v, new.id) then perform _tifbox_hold_sync(new.subscription_id, v_before); end if;
  return null;
end $$;

CREATE FUNCTION public._tifbox_meal_types(p_vendor uuid) RETURNS text[]
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare v_types text[];
begin
  select array_agg(distinct t) into v_types
  from vendor_meals m, unnest(array['STUDENT', 'OFFICE', 'HEALTHY']) t
  where m.vendor_id = p_vendor and m.active and upper(m.meal_type) like t || '%';

  if v_types is null then
    -- Meals exist but none is on sale: there is nothing to order.
    if exists (select 1 from vendor_meals m, unnest(array['STUDENT', 'OFFICE', 'HEALTHY']) t
               where m.vendor_id = p_vendor and upper(m.meal_type) like t || '%') then return '{}'; end if;
    select array_agg(distinct meal_type::text) into v_types from vendor_prices where vendor_id = p_vendor;
  end if;
  v_types := coalesce(v_types, array['STUDENT', 'OFFICE', 'HEALTHY']);

  return v_types;
end $$;

CREATE FUNCTION public._tifbox_meal_word(p_slot text) RETURNS text
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public', 'pg_temp'
    AS $$
  select coalesce(_tifbox_slot(p_slot), 'meal')
$$;

CREATE FUNCTION public._tifbox_move_phone(p_id uuid, p_role public.user_role, p_phone10 text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
begin
  if exists (select 1 from auth.users where id = p_id and phone = '91' || p_phone10) then return; end if;
  perform pg_advisory_xact_lock(hashtextextended('tifbox_phone:' || p_phone10, 0));
  if exists (select 1 from auth.users where id <> p_id and phone = '91' || p_phone10)
     or exists (select 1 from profiles where id <> p_id and _tifbox_phone(phone) = p_phone10 and role = p_role and coalesce(status, 'active') <> 'deleted') then
    raise exception 'This mobile number already has a TIFBOX account.';
  end if;
  update auth.users set phone = '91' || p_phone10, phone_confirmed_at = now(), updated_at = now() where id = p_id;
  update auth.identities set identity_data = coalesce(identity_data, '{}') || jsonb_build_object('phone', '91' || p_phone10), updated_at = now() where user_id = p_id and provider = 'phone';
end $$;

CREATE FUNCTION public._tifbox_my_kitchen() RETURNS uuid
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare v uuid;
begin
  select v2.id into v from vendors v2 join profiles p on p.id = v2.profile_id
  where p.id = auth.uid() and p.role = 'vendor' and coalesce(p.is_active, true) and coalesce(p.status, 'active') = 'active' and v2.deleted_at is null;
  if v is null then raise exception 'NOT_ALLOWED'; end if;
  return v;
end $$;

CREATE FUNCTION public._tifbox_name(p text) RETURNS text
    LANGUAGE sql IMMUTABLE
    AS $_$
  select case when length(t) between 2 and 60 and t !~ '[0-9<>@#$%^&*_=+{}|\\/:;"!?~`(),\[\]\x01-\x1f]' and t !~ '[\U0001F000-\U0001FAFF]'
      and length(regexp_replace(t, '[\s.''’-]', '', 'g')) >= 2 and lower(t) <> 'new user' then t end
  from (select trim(regexp_replace(coalesce(p, ''), '\s+', ' ', 'g')) as t) x
$_$;

CREATE FUNCTION public._tifbox_new_kitchen_holidays() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
begin
  if not coalesce(new.is_active, false) or new.deleted_at is not null then return null; end if;
  insert into kitchen_holds (id, vendor_id, start_date, end_date, slots, reason, created_by, holiday_id)
  select md5(h.holiday_id::text || new.id || h.start_date || h.slots::text)::uuid, new.id, h.start_date, h.end_date, h.slots, h.reason, h.created_by, h.holiday_id
  from (select distinct on (x.holiday_id) x.* from kitchen_holds x where x.holiday_id is not null and x.resumed_at is null and x.start_date > _tifbox_today() order by x.holiday_id, x.end_date - x.start_date desc, cardinality(x.slots) desc) h
  where not exists (select 1 from kitchen_holds y where y.vendor_id = new.id and y.holiday_id = h.holiday_id) on conflict do nothing;
  return null;
end $$;

CREATE FUNCTION public._tifbox_next_day(p_vendor uuid, p_slot text, p_from date DEFAULT NULL::date) RETURNS date
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
  select d::date from generate_series(greatest(p_from, _tifbox_today()), _tifbox_today() + 60, interval '1 day') d where _tifbox_day_problem(p_vendor, p_slot, d::date) is null order by d limit 1
$$;

CREATE FUNCTION public._tifbox_notify(p_user uuid, p_kind text, p_title text, p_body text, p_order uuid DEFAULT NULL::uuid) RETURNS void
    LANGUAGE sql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
  insert into notifications (user_id, kind, title, body, order_id) select p_user, p_kind, p_title, p_body, p_order where p_user is not null
$$;

CREATE FUNCTION public._tifbox_one_meal_per_type() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare v_type text;
begin
  if not coalesce(new.active, false) then return new; end if;
  if tg_op = 'UPDATE' and old.active and old.vendor_id is not distinct from new.vendor_id
     and upper(old.meal_type) is not distinct from upper(new.meal_type) then return new; end if;
  select t into v_type from unnest(array['STUDENT', 'OFFICE', 'HEALTHY']) t where upper(new.meal_type) like t || '%';
  if v_type is not null and exists (select 1 from vendor_meals m
      where m.vendor_id = new.vendor_id and m.id <> new.id and m.active and upper(m.meal_type) like v_type || '%') then
    raise exception 'This kitchen already offers a % meal. Edit that one, or switch it off first.', initcap(v_type);
  end if;
  return new;
end $$;

CREATE FUNCTION public._tifbox_order_ended() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare v_used boolean; v_reason text := nullif(current_setting('tifbox.cancel_reason', true), '');
begin
  if lower(new.status::text) not in ('cancelled', 'rejected', 'refunded') or lower(old.status::text) in ('cancelled', 'rejected', 'refunded') then return new; end if;
  select exists (select 1 from meals_ledger where order_id = new.id and _tifbox_rank(status::text) between 5 and 8) into v_used;
  -- An older panel build can reject a running plan by mistake. Leave those meals alone.
  if lower(new.status::text) = 'rejected' and v_used then return new; end if;

  update meals_ledger set status = 'CANCELLED', updated_at = now() where order_id = new.id and _tifbox_rank(status::text) < 5;
  update subscriptions set status = 'expired', updated_at = now() where order_id = new.id and status <> 'expired';
  if not v_used then
    if coalesce(new.wallet_used, 0) > 0 then
      update profiles set wallet_balance = coalesce(wallet_balance, 0) + new.wallet_used where id = new.user_id;
      insert into wallet_transactions (user_id, amount, type, reason) values (new.user_id, new.wallet_used, 'credit', 'Returned from cancelled order #' || upper(left(new.id::text, 8)));
    end if;
    if new.coupon_code is not null then
      update coupons set used_count = greatest(0, coalesce(used_count, 0) - 1) where code = new.coupon_code;
    end if;
  end if;
  perform _tifbox_notify(new.user_id, 'order',
    case when lower(new.status::text) = 'rejected' then 'The kitchen could not take your order' else 'Your order was cancelled' end,
    concat_ws(' ', case when exists (select 1 from payments where order_id = new.id and status in ('submitted', 'captured')) then 'TIFBOX will return your UPI payment.'
      when lower(new.status::text) = 'rejected' then 'You have not been charged. Please choose another kitchen.' else 'No more meals will be delivered for this order.' end,
      'Reason: ' || v_reason), new.id);
  return new;
end $$;

CREATE FUNCTION public._tifbox_order_head(p_order uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare d order_deliveries; a addresses; v_same boolean; v_all timestamptz;
begin
  select * into d from order_deliveries where order_id = p_order order by vendor_id is null, slot = 'dinner' limit 1;
  if d.order_id is null then return; end if;
  select count(distinct coalesce(address_id::text, address_text)) = 1, case when bool_and(vendor_id is not null and accepted_at is not null) then max(accepted_at) end into v_same, v_all from order_deliveries where order_id = p_order;
  select * into a from addresses where id = d.address_id;
  update orders set vendor_id = coalesce(d.vendor_id, vendor_id), vendor_location_id = coalesce(d.vendor_location_id, vendor_location_id),
    vendor_price = (select sum(x.vendor_price) from order_deliveries x where x.order_id = p_order and x.vendor_id is not distinct from d.vendor_id),
    customer_address = case when v_same then coalesce(d.address_text, customer_address) end,
    customer_lat = case when v_same then coalesce(a.latitude, customer_lat) end, customer_lng = case when v_same then coalesce(a.longitude, customer_lng) end,
    -- The customer hears "confirmed" when every kitchen has said yes.
    accepted_at = coalesce(accepted_at, v_all), updated_at = now()
  where id = p_order;
end $$;

CREATE FUNCTION public._tifbox_order_needs_name() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
begin
  if new.user_id = auth.uid() and exists (select 1 from profiles where id = new.user_id and role = 'customer' and full_name = 'New User') then raise exception 'NAME_NEEDED'; end if;
  return new;
end $$;

CREATE FUNCTION public._tifbox_order_news() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
begin
  if old.accepted_at is null and new.accepted_at is not null then
    perform _tifbox_notify(new.user_id, 'order', 'Your order is confirmed',
      'The kitchen accepted it. Your first meal is on ' || to_char(coalesce(new.start_date, new.delivery_date, current_date), 'FMDD Mon') || '.', new.id);
  end if;
  return new;
end $$;

CREATE FUNCTION public._tifbox_order_on_hold_day() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare v_slots text[];
begin
  if new.vendor_id is null then return new; end if;
  perform pg_advisory_xact_lock_shared(hashtextextended('kitchen_hold:' || new.vendor_id, 0));
  v_slots := case when lower(new.slot) = 'both' then array['lunch', 'dinner'] else array[_tifbox_slot(new.slot)] end;
  if new.start_date is not null and v_slots[1] is not null
     and not exists (select 1 from unnest(v_slots) s where _tifbox_hold_for(new.vendor_id, null, new.start_date::date, s) is null) then raise exception 'KITCHEN_ON_HOLD'; end if;
  return new;
end $$;

CREATE FUNCTION public._tifbox_outlet(p_vendor_id uuid, p_lat numeric, p_lng numeric) RETURNS uuid
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
  select l.id
  from vendor_locations l
  join vendors v on v.id = l.vendor_id
  cross join lateral (select calculate_distance(p_lat, p_lng, l.geo_lat::numeric, l.geo_lng::numeric) as km) d
  where l.vendor_id = p_vendor_id
    and v.is_active and v.deleted_at is null
    and l.active and coalesce((to_jsonb(l) ->> 'is_active')::boolean, true) -- the live table has only `active`
    and p_lat is not null and p_lng is not null and l.geo_lat is not null and l.geo_lng is not null
    and d.km <= least(coalesce(l.serviceable_radius, 5000) / 1000.0, 10)
  order by d.km
  limit 1
$$;

CREATE FUNCTION public._tifbox_own_rider(p_rider uuid, p_kitchen uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
  select exists (select 1 from profiles where id = p_rider and role = 'delivery' and created_by_id = auth.uid() and vendor_mapping = jsonb_build_array(p_kitchen) and coalesce(status, 'active') <> 'deleted')
$$;

CREATE TABLE public.orders (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid,
    plan_id uuid,
    amount numeric(12,2) NOT NULL,
    status public.order_status DEFAULT 'pending'::public.order_status,
    payment_method text,
    created_at timestamp with time zone DEFAULT now(),
    slot text,
    vendor_location_id uuid,
    order_type public.order_type DEFAULT 'NORMAL'::public.order_type,
    payment_status public.payment_status DEFAULT 'PENDING'::public.payment_status,
    credit_request_status public.credit_request_status,
    start_date date,
    wallet_used numeric(12,2) DEFAULT 0,
    updated_at timestamp with time zone DEFAULT now(),
    meal_type public.meal_type,
    delivery_zone text,
    customer_address text,
    customer_lat numeric(10,8),
    customer_lng numeric(11,8),
    assigned_zone text,
    delivery_charge numeric(12,2) DEFAULT 0,
    meal_price numeric(12,2) DEFAULT 0,
    total_price numeric(12,2) DEFAULT 0,
    delivery_partner_id uuid,
    assigned_at timestamp with time zone,
    assignment_status text DEFAULT 'PENDING'::text,
    unserviceable_alert boolean DEFAULT false,
    vendor_id uuid,
    quantity integer DEFAULT 1,
    vendor_price numeric(12,2),
    selling_price numeric(12,2),
    profit numeric(12,2),
    assigned_zone_id uuid,
    assignment_type public.assignment_type DEFAULT 'auto'::public.assignment_type,
    updated_by uuid,
    delivery_date date,
    morning_status public.order_status DEFAULT 'pending'::public.order_status,
    evening_status public.order_status DEFAULT 'pending'::public.order_status,
    accepted_at timestamp with time zone,
    prepared_at timestamp with time zone,
    picked_up_at timestamp with time zone,
    delivered_at timestamp with time zone,
    returned_at timestamp with time zone,
    completed_at timestamp with time zone,
    preparing_at timestamp with time zone,
    ready_at timestamp with time zone,
    handed_over_at timestamp with time zone,
    assigned_by uuid,
    coupon_code text,
    discount numeric DEFAULT 0 NOT NULL,
    CONSTRAINT orders_assignment_status_check CHECK ((assignment_status = ANY (ARRAY['PENDING'::text, 'ASSIGNED'::text, 'WAITING_FOR_DELIVERY_ASSIGNMENT'::text, 'FAILED'::text]))),
    CONSTRAINT orders_delivery_zone_check CHECK ((delivery_zone = ANY (ARRAY['Zone A'::text, 'Zone B'::text, 'Zone C'::text]))),
    CONSTRAINT orders_quantity_check CHECK (((quantity >= 1) AND (quantity <= 3)))
);

CREATE FUNCTION public._tifbox_pay_until(o public.orders) RETURNS timestamp with time zone
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
  select min((m.delivery_date + _tifbox_cutoff(m.vendor_id, _tifbox_slot(m.slot::text))) at time zone 'Asia/Kolkata') from meals_ledger m where m.order_id = o.id and _tifbox_rank(m.status::text) <> 9
$$;

CREATE FUNCTION public._tifbox_phone(p text) RETURNS text
    LANGUAGE sql IMMUTABLE PARALLEL SAFE
    AS $_$
  select case when regexp_replace(coalesce(p, ''), '[\s()+.-]', '', 'g') ~ '^(0091|91|0)?[6-9][0-9]{9}$' then right(regexp_replace(p, '[^0-9]', '', 'g'), 10) end
$_$;

CREATE FUNCTION public._tifbox_phone_taken(p_phone10 text) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
  select exists (select 1 from profiles where _tifbox_phone(phone) = p_phone10 and role = 'customer' and id <> auth.uid() and coalesce(status, 'active') <> 'deleted')
      or exists (select 1 from auth.users where phone = '91' || p_phone10 and id <> auth.uid())
$$;

CREATE FUNCTION public._tifbox_rank(p_status text) RETURNS integer
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public', 'pg_temp'
    AS $$
  select case upper(coalesce(p_status, '')) when 'ACCEPTED' then 1 when 'PREPARING' then 2
    when 'PREPARED' then 3 when 'READY_TO_DELIVER' then 3 when 'READY_FOR_DISPATCH' then 3
    when 'PICKED_UP' then 4 when 'OUT_FOR_DELIVERY' then 4
    when 'DELIVERED' then 5 when 'BOX_COLLECTED' then 6 when 'BOX_RETURNED' then 6 when 'RETURNED' then 6 when 'COMPLETED' then 7
    when 'CANCELLED' then 9 when 'REJECTED' then 9 when 'REFUNDED' then 9 else 0 end
$$;

CREATE FUNCTION public._tifbox_rate_kitchen(p_vendor uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $_$
declare v_sum numeric; v_n bigint; s numeric; n bigint;
begin
  if p_vendor is null then return; end if;
  select coalesce(sum(r.rating), 0), count(*) into v_sum, v_n from meal_ratings r join meals_ledger m on m.id = r.meal_id where m.vendor_id = p_vendor and not r.hidden;
  if to_regclass('public.reviews') is not null then
    execute 'select coalesce(sum(rating), 0), count(*) from public.reviews where vendor_id = $1 and is_visible' into s, n using p_vendor;
    v_sum := v_sum + s; v_n := v_n + n;
  end if;
  update vendors set rating = case when v_n > 0 then round(v_sum / v_n, 1) else rating end, rating_count = v_n where id = p_vendor;
end $_$;

CREATE FUNCTION public._tifbox_rider_for_me(p_rider uuid, p_mapping jsonb) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
  select k.id is not null and (coalesce(p_mapping, '[]') in ('[]', 'null') or p_mapping @> to_jsonb(k.id::text)
    -- Already chosen by TIFBOX for one of this kitchen's meals: the name has to show.
    or exists (select 1 from meals_ledger where vendor_id = k.id and delivery_partner_id = p_rider)
    or exists (select 1 from tiffin_handovers where vendor_id in (k.id, auth.uid()) and delivery_partner_id = p_rider))
  from (select get_vendor_id(auth.uid()) as id) k
$$;

CREATE FUNCTION public._tifbox_schedule(p_start date, p_slots text[], p_vendors uuid[], p_meals integer) RETURNS TABLE(slot text, day date)
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
  select s.name, x.day from unnest(p_slots, p_vendors) with ordinality s(name, vendor, ord)
  cross join lateral (select (p_meals + cardinality(p_slots) - s.ord::int) / cardinality(p_slots) as n) c
  cross join lateral (select d::date as day from generate_series(p_start, p_start + c.n * 7, interval '1 day') d
    where extract(isodow from d)::int = any (_tifbox_weekdays(s.vendor, _tifbox_slot(s.name))) order by d limit c.n) x
  order by x.day, s.ord
$$;

CREATE FUNCTION public._tifbox_sees_delivery(p_order uuid, p_slot text) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
  select exists (select 1 from meals_ledger where order_id = p_order and delivery_partner_id = auth.uid() and _tifbox_slot(slot::text) = p_slot)
$$;

CREATE FUNCTION public._tifbox_sees_kitchen(p_vendor uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
  select exists (select 1 from orders o where o.vendor_id = p_vendor and o.user_id = auth.uid())
      or exists (select 1 from meals_ledger m join orders o on o.id = m.order_id where m.delivery_partner_id = auth.uid() and p_vendor in (o.vendor_id, m.vendor_id))
      or exists (select 1 from order_deliveries d where d.vendor_id = p_vendor and d.user_id = auth.uid())
$$;

CREATE FUNCTION public._tifbox_serves(p_customer uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
  select exists (select 1 from orders o join vendors v on v.id = o.vendor_id where o.user_id = p_customer and v.profile_id = auth.uid())
      or exists (select 1 from order_deliveries d join orders o on o.id = d.order_id where o.user_id = p_customer and d.vendor_id = get_vendor_id(auth.uid()))
      or exists (select 1 from meals_ledger m where m.user_id = p_customer and m.delivery_partner_id = auth.uid())
      or exists (select 1 from profiles p where p.id = p_customer and p.role = 'customer' and p.created_by_id = auth.uid() and get_vendor_id(auth.uid()) is not null)
$$;

CREATE FUNCTION public._tifbox_setting(p_key text, p_default text) RETURNS text
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
  select coalesce((select value #>> '{}' from public.system_settings where key = p_key limit 1), p_default)
$$;

CREATE FUNCTION public._tifbox_sign_in_phone() RETURNS text
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
  select _tifbox_phone(phone) from auth.users where id = auth.uid()
$$;

CREATE FUNCTION public._tifbox_slot(p_name text) RETURNS text
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public', 'pg_temp'
    AS $$
  select case lower(trim(p_name))
    when 'breakfast' then 'breakfast'
    when 'lunch' then 'lunch' when 'morning' then 'lunch' when 'afternoon' then 'lunch'
    when 'dinner' then 'dinner' when 'evening' then 'dinner' when 'night' then 'dinner'
  end
$$;

CREATE FUNCTION public._tifbox_split(p_order uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare o orders;
begin
  if exists (select 1 from order_deliveries where order_id = p_order) then return; end if;
  select * into o from orders where id = p_order;
  insert into order_deliveries (order_id, user_id, slot, vendor_id, vendor_location_id, address_id, address_text, vendor_price, accepted_at)
  select o.id, o.user_id, s.slot, m.vendor_id, m.vendor_location_id, m.address_id, coalesce((select nullif(_tifbox_address_text(a), '') from addresses a where a.id = m.address_id), o.customer_address),
    case when s.slot = 'lunch' then coalesce(o.vendor_price, 0) - round(coalesce(o.vendor_price, 0) / 2, 2) else round(coalesce(o.vendor_price, 0) / 2, 2) end, o.accepted_at
  from unnest(array['lunch', 'dinner']) s(slot)
  cross join lateral (select * from meals_ledger x where x.order_id = o.id and _tifbox_slot(x.slot::text) = s.slot order by _tifbox_rank(x.status::text) = 9, x.delivery_date desc limit 1) m;
  if (select count(*) from order_deliveries where order_id = p_order) <> 2 then raise exception 'This order has only one meal a day. Change the whole order instead.'; end if;
end $$;

CREATE FUNCTION public._tifbox_staff_ok() RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
  select coalesce(auth.role() = 'service_role', false) or public.is_admin(auth.uid())
$$;

CREATE FUNCTION public._tifbox_today() RETURNS date
    LANGUAGE sql STABLE
    SET search_path TO 'public', 'pg_temp'
    AS $$ select (now() at time zone 'Asia/Kolkata')::date $$;

CREATE FUNCTION public._tifbox_upi_on(p_vendor uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
  select lower(_tifbox_setting('upiEnabled', 'true')) = 'true' and exists (select 1 from vendors where id = p_vendor and upi_id is not null)
$$;

CREATE FUNCTION public._tifbox_vendor_slots(p_vendor_id uuid) RETURNS text[]
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare v text[];
begin
  if exists (select 1 from vendor_slots where vendor_id = p_vendor_id) then
    select array_agg(distinct _tifbox_slot(slot_name)) into v
      from vendor_slots where vendor_id = p_vendor_id and active and _tifbox_slot(slot_name) is not null;
  else
    select array_agg(distinct _tifbox_slot(s)) into v
      from vendors ven, unnest(coalesce(ven.active_slots, array['Breakfast','Lunch','Dinner'])) s
      where ven.id = p_vendor_id and _tifbox_slot(s) is not null;
  end if;
  return coalesce(v, array[]::text[]);
end $$;

CREATE FUNCTION public._tifbox_weekdays(p_vendor uuid, p_slot text) RETURNS integer[]
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
  select coalesce((select days from vendor_slots where vendor_id = p_vendor and active and _tifbox_slot(slot_name) = p_slot and days is not null order by updated_at desc nulls last limit 1), array[1, 2, 3, 4, 5, 6, 7])
$$;

CREATE FUNCTION public._tifbox_zone(p_outlet_id uuid, p_address text) RETURNS uuid
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
  select coalesce(
    (select za.zone_id from zone_areas za
      where length(trim(za.area_name)) > 2
        and replace(lower(coalesce(p_address, '')), ',', '') like '%' || lower(trim(za.area_name)) || '%'
      order by length(za.area_name) desc limit 1),
    (select zone_id from vendor_locations where id = p_outlet_id))
$$;

CREATE FUNCTION public.admin_add_customer(p_name text, p_phone text, p_email text DEFAULT NULL::text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare v uuid;
begin
  if not _tifbox_staff_ok() then raise exception 'NOT_ALLOWED'; end if;
  v := _tifbox_create_person('customer', p_name, p_phone, p_email);
  perform _tifbox_log('CUSTOMER_ADDED', 'user', v, jsonb_build_object('name', _tifbox_name(p_name)));
  return v;
end $$;

CREATE FUNCTION public.admin_add_holiday(p_id uuid, p_start date, p_end date, p_slots text[], p_reason text) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare k record; v_day date; v_slot text; v_id uuid; r jsonb; n int := 0; v_meals int := 0; v_done boolean; v_error text;
begin
  if not _tifbox_staff_ok() then raise exception 'NOT_ALLOWED'; end if;
  if p_id is null then raise exception 'NOT_ALLOWED'; end if;
  perform pg_advisory_xact_lock(hashtextextended('holiday', 0));
  if exists (select 1 from kitchen_holds where holiday_id = p_id) then return (select jsonb_build_object('kitchens', count(distinct vendor_id), 'already_placed', true) from kitchen_holds where holiday_id = p_id); end if;
  for k in select id from vendors where is_active and deleted_at is null order by id loop
    v_done := false;
    begin
      v_id := md5(p_id::text || k.id)::uuid;
      r := kitchen_place_hold(v_id, p_start, p_end, p_slots, null, p_reason, k.id);
      update kitchen_holds set holiday_id = p_id where id = v_id;
      v_done := true; v_meals := v_meals + (r ->> 'meals')::int;
    exception when others then
      get stacked diagnostics v_error = message_text;
      -- Only a kitchen that is already closed on some of these days may go on: its other days are added one by one.
      if v_error not like 'All meals are already on hold%' then raise; end if;
    end;
    if not v_done then
      for v_day in select d::date from generate_series(p_start, p_end, interval '1 day') d loop
        foreach v_slot in array p_slots loop
          continue when _tifbox_hold_for(k.id, null, v_day, v_slot) is not null;
          v_id := md5(p_id::text || k.id || v_day || v_slot)::uuid;
          r := kitchen_place_hold(v_id, v_day, v_day, array[v_slot], null, p_reason, k.id);
          update kitchen_holds set holiday_id = p_id where id = v_id;
          v_meals := v_meals + (r ->> 'meals')::int; v_done := true;
        end loop;
      end loop;
    end if;
    if v_done then n := n + 1; end if;
  end loop;
  if n = 0 then raise exception 'Every kitchen is already closed on those days.'; end if;
  perform _tifbox_log('HOLIDAY_ADDED', 'holiday', p_id, jsonb_build_object('from', p_start, 'until', p_end, 'slots', p_slots, 'reason', p_reason, 'kitchens', n, 'meals', v_meals));
  return jsonb_build_object('kitchens', n, 'meals', v_meals, 'already_placed', false);
end $$;

CREATE FUNCTION public.admin_adjust_monthly_credits(target_credit_id uuid, adjustment integer) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    AS $$
BEGIN
    -- Check if admin
    IF NOT public.is_admin(auth.uid()) THEN
        RAISE EXCEPTION 'Only admins can adjust credits';
    END IF;

    UPDATE public.monthly_credits
    SET 
        total_credits = total_credits + adjustment,
        remaining_credits = remaining_credits + adjustment,
        updated_at = now()
    WHERE id = target_credit_id;

    -- Ensure credits don't go negative
    UPDATE public.monthly_credits
    SET remaining_credits = 0
    WHERE id = target_credit_id AND remaining_credits < 0;
END;
$$;

CREATE FUNCTION public.admin_adjust_wallet(p_user_id uuid, p_amount numeric, p_type text, p_reason text) RETURNS numeric
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare v numeric;
begin
  if not _tifbox_staff_ok() then raise exception 'NOT_ALLOWED'; end if;
  if p_amount is null or p_amount <= 0 or p_type not in ('credit', 'debit') then raise exception 'Enter a valid amount.'; end if;
  update profiles set wallet_balance = coalesce(wallet_balance, 0) + case when p_type = 'credit' then p_amount else -p_amount end
    where id = p_user_id and (p_type = 'credit' or coalesce(wallet_balance, 0) >= p_amount) returning wallet_balance into v;
  if v is null then raise exception 'The customer does not have that much in their wallet.'; end if;
  insert into wallet_transactions (user_id, amount, type, reason) values (p_user_id, p_amount, p_type, p_reason);
  insert into audit_logs (action, entity_type, entity_id, admin_id, details)
  values ('WALLET_ADJUSTED', 'profile', p_user_id, auth.uid(), jsonb_build_object('amount', p_amount, 'type', p_type, 'reason', p_reason));
  -- The app shows only the balance, so the reason goes into a message.
  perform _tifbox_notify(p_user_id, 'payment', '₹' || trim(to_char(p_amount, 'FM999990.##'), '.') || case when p_type = 'credit' then ' added to your wallet' else ' taken from your wallet' end,
    left(concat_ws(' ', p_reason, 'Balance: ₹' || trim(to_char(v, 'FM999990.##'), '.') || '.'), 600));
  return v;
end $$;

CREATE FUNCTION public.admin_assign_meal(p_meal_id uuid, p_rider uuid, p_vendor_id uuid DEFAULT NULL::uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare m meals_ledger; v_loc uuid;
begin
  if not _tifbox_staff_ok() then raise exception 'NOT_ALLOWED'; end if;
  select * into m from meals_ledger where id = p_meal_id for update;
  if m.id is null then raise exception 'This meal no longer exists. Please refresh.'; end if;
  if _tifbox_rank(m.status::text) >= 5 then raise exception 'This meal is already finished.'; end if;
  if p_rider is not null and not exists (select 1 from profiles where id = p_rider and role = 'delivery' and coalesce(status, 'active') = 'active') then raise exception 'Choose an active rider.'; end if;
  v_loc := m.vendor_location_id;
  if p_vendor_id is not null and p_vendor_id is distinct from m.vendor_id then
    if m.order_id is not null then raise exception 'Change the kitchen on the order, so that the whole plan moves.'; end if;
    select id into v_loc from vendor_locations where vendor_id = p_vendor_id and active order by is_default desc nulls last limit 1;
    if v_loc is null then raise exception 'That kitchen has no active location.'; end if;
  end if;
  update meals_ledger set delivery_partner_id = p_rider, vendor_id = coalesce(p_vendor_id, vendor_id), vendor_location_id = v_loc, updated_at = now(), updated_by = auth.uid() where id = m.id;
  perform _tifbox_log('MEAL_ASSIGNED', case when m.order_id is null then 'user' else 'order' end, coalesce(m.order_id, m.user_id), jsonb_build_object('day', m.delivery_date, 'rider', p_rider, 'kitchen', p_vendor_id));
end $$;

CREATE FUNCTION public.admin_block_user(target_user_id uuid, reason text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin') THEN
        RAISE EXCEPTION 'Access denied';
    END IF;

    UPDATE public.profiles
    SET status = 'blocked',
        blocked_reason = reason,
        blocked_at = now()
    WHERE id = target_user_id;

    INSERT INTO public.audit_logs (action, entity_type, entity_id, details, admin_id)
    VALUES ('USER_BLOCKED', 'user', target_user_id, jsonb_build_object('reason', reason), auth.uid());
END;
$$;

CREATE FUNCTION public.admin_cancel_order(p_order_id uuid, p_reason text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare o orders;
begin
  if not _tifbox_staff_ok() then raise exception 'NOT_ALLOWED'; end if;
  if length(trim(coalesce(p_reason, ''))) < 3 then raise exception 'Enter a reason.'; end if;
  select * into o from orders where id = p_order_id for update;
  if not found then raise exception 'Order not found.'; end if;
  if lower(o.status::text) in ('cancelled', 'rejected', 'refunded') then raise exception 'This order has already ended.'; end if;
  if not exists (select 1 from meals_ledger where order_id = o.id and _tifbox_rank(status::text) < 5)
     and exists (select 1 from meals_ledger where order_id = o.id) then raise exception 'Every meal of this order is already finished.'; end if;
  perform set_config('tifbox.cancel_reason', left(trim(p_reason), 200), true);
  update orders set status = 'cancelled', updated_at = now(), updated_by = auth.uid() where id = o.id;
  perform set_config('tifbox.cancel_reason', '', true);
  insert into audit_logs (action, entity_type, entity_id, admin_id, details)
  values ('ORDER_CANCELLED', 'order', o.id, auth.uid(), jsonb_build_object('reason', p_reason));
end $$;

CREATE FUNCTION public.admin_change_address(p_order_id uuid, p_address_id uuid, p_slot text DEFAULT NULL::text) RETURNS integer
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare o orders; a addresses; v_loc uuid; v_text text; n int; v_slot text := _tifbox_slot(p_slot); d order_deliveries;
begin
  if not _tifbox_staff_ok() then raise exception 'NOT_ALLOWED'; end if;
  if p_slot is not null and (v_slot is null or v_slot not in ('lunch', 'dinner')) then raise exception 'Choose lunch or dinner.'; end if;
  select * into o from orders where id = p_order_id for update;
  if o.id is null then raise exception 'Order not found.'; end if;
  select * into a from addresses where id = p_address_id and user_id = o.user_id;
  if a.id is null then raise exception 'That address does not belong to this customer.'; end if;
  if a.latitude is null then raise exception 'That address has no map location.'; end if;
  v_text := _tifbox_address_text(a);
  if v_slot is not null then perform _tifbox_split(o.id); end if;
  if exists (select 1 from order_deliveries where order_id = o.id) then
    n := 0;
    for d in select * from order_deliveries where order_id = o.id and (v_slot is null or slot = v_slot) order by slot = 'dinner' for update loop
      v_loc := null;
      if d.vendor_id is not null then
        v_loc := _tifbox_outlet(d.vendor_id, a.latitude, a.longitude);
        if v_loc is null then raise exception 'The % kitchen does not deliver to that address. Change that kitchen first.', d.slot; end if;
      end if;
      update order_deliveries set address_id = a.id, address_text = v_text, vendor_location_id = v_loc, updated_at = now() where order_id = o.id and slot = d.slot;
      update meals_ledger set address_id = a.id, vendor_location_id = v_loc, updated_at = now() where order_id = o.id and _tifbox_slot(slot::text) = d.slot and _tifbox_rank(status::text) < 5;
      n := n + (select count(*) from meals_ledger where order_id = o.id and _tifbox_slot(slot::text) = d.slot and _tifbox_rank(status::text) < 5);
    end loop;
    if n = 0 then raise exception 'Every meal of this order is already finished.'; end if;
    perform _tifbox_order_head(o.id);
  else
    v_loc := _tifbox_outlet(o.vendor_id, a.latitude, a.longitude);
    if v_loc is null then raise exception 'This kitchen does not deliver to that address. Change the kitchen first.'; end if;
    update meals_ledger set address_id = a.id, vendor_location_id = v_loc, updated_at = now() where order_id = o.id and _tifbox_rank(status::text) < 5;
    get diagnostics n = row_count;
    if n = 0 then raise exception 'Every meal of this order is already finished.'; end if;
    update orders set customer_address = v_text, customer_lat = a.latitude, customer_lng = a.longitude, vendor_location_id = v_loc, updated_at = now(), updated_by = auth.uid() where id = o.id;
  end if;
  perform _tifbox_log('ADDRESS_CHANGED', 'order', o.id, jsonb_build_object('from', o.customer_address, 'to', v_text, 'meals', coalesce(v_slot, 'all')));
  perform _tifbox_notify(o.user_id, 'plan', 'Your delivery address was changed', left('Your next ' || case v_slot when 'lunch' then 'lunches' when 'dinner' then 'dinners' else 'meals' end || ' go to: ' || v_text, 600), o.id);
  return n;
end $$;

CREATE FUNCTION public.admin_close_account(p_user_id uuid, p_reason text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $_$
declare p profiles; v_mail text := 'closed-' || p_user_id || '@account.invalid';
begin
  if not _tifbox_staff_ok() then raise exception 'NOT_ALLOWED'; end if;
  if length(trim(coalesce(p_reason, ''))) < 3 then raise exception 'Enter a reason.'; end if;
  select * into p from profiles where id = p_user_id for update;
  if p.id is null or p.role <> 'customer' then raise exception 'Only customer accounts can be closed here.'; end if;
  if p.status = 'deleted' then raise exception 'This account is already closed.'; end if;
  if exists (select 1 from meals_ledger where user_id = p_user_id and _tifbox_rank(status::text) < 5 and delivery_date >= (now() at time zone 'Asia/Kolkata')::date) then
    raise exception 'Meals are still planned for this customer. Cancel the running order first.';
  end if;
  if exists (select 1 from orders where user_id = p_user_id and payment_status::text in ('PENDING', 'PARTIAL', 'PAY_LATER') and lower(status::text) not in ('cancelled', 'rejected', 'refunded'))
     or exists (select 1 from user_credits where user_id = p_user_id and outstanding_amount > 0) then
    raise exception 'This customer still has an unpaid order. Record the payment or cancel it first.';
  end if;
  if coalesce(p.wallet_balance, 0) > 0 then raise exception 'The wallet still holds ₹%. Pay it back, then take it out of the wallet.', p.wallet_balance; end if;

  delete from notifications where user_id = p_user_id;
  delete from addresses a where a.user_id = p_user_id and not exists (select 1 from meals_ledger m where m.address_id = a.id);
  update addresses set details = 'Removed', landmark = null, locality = null, pincode = null, latitude = null, longitude = null where user_id = p_user_id;
  update orders set customer_address = 'Removed', customer_lat = null, customer_lng = null where user_id = p_user_id;
  update support_tickets set name = 'Closed account', contact = 'removed', message = 'Removed with the account.', status = 'closed', updated_at = now() where user_id = p_user_id;
  update profiles set full_name = 'Closed account', email = v_mail, phone = null, dietary_preferences = null, spice_level = null, allergens = null,
    status = 'deleted', is_active = false, updated_at = now() where id = p_user_id;
  update auth.users set email = v_mail, phone = null, encrypted_password = '', raw_user_meta_data = '{}', banned_until = '2999-12-31', updated_at = now() where id = p_user_id;
  delete from auth.identities where user_id = p_user_id;
  if to_regclass('auth.sessions') is not null then execute 'delete from auth.sessions where user_id = $1' using p_user_id; end if;
  perform _tifbox_log('ACCOUNT_CLOSED', 'user', p_user_id, jsonb_build_object('reason', p_reason));
end $_$;

CREATE FUNCTION public.admin_cover_rider(p_day date, p_from uuid, p_to uuid) RETURNS integer
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare n int;
begin
  if not _tifbox_staff_ok() then raise exception 'NOT_ALLOWED'; end if;
  if p_day is null or p_day < (now() at time zone 'Asia/Kolkata')::date then raise exception 'Choose today or later.'; end if;
  if p_to is not distinct from p_from then raise exception 'Choose two different riders.'; end if;
  if not exists (select 1 from profiles where id = p_to and role = 'delivery' and coalesce(status, 'active') = 'active') then raise exception 'Choose an active rider.'; end if;
  update meals_ledger set delivery_partner_id = p_to, updated_at = now(), updated_by = auth.uid()
    where delivery_date = p_day and delivery_partner_id is not distinct from p_from and _tifbox_rank(status::text) < 5;
  get diagnostics n = row_count;
  if n = 0 then raise exception 'There are no meals to hand over on that day.'; end if;
  perform _tifbox_log('RIDER_COVERED', 'user', p_to, jsonb_build_object('day', p_day, 'from', p_from, 'meals', n));
  return n;
end $$;

CREATE FUNCTION public.admin_create_user(new_email text, new_password text, new_name text, new_role text DEFAULT 'customer'::text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'extensions'
    AS $$
DECLARE
    new_user_id uuid;
    caller_role text;
    ref_code text;
BEGIN
    -- 1. Check if the caller is an admin
    SELECT p.role::text INTO caller_role
    FROM public.profiles p
    WHERE p.id = auth.uid();

    IF caller_role IS DISTINCT FROM 'admin' THEN
        RAISE EXCEPTION 'Access denied: Only administrators can create users.';
    END IF;

    -- 2. Check if user already exists in auth.users
    IF EXISTS (SELECT 1 FROM auth.users WHERE auth.users.email = new_email) THEN
        RAISE EXCEPTION 'User with email % already exists', new_email;
    END IF;

    new_user_id := gen_random_uuid();
    ref_code := upper(substring(replace(new_user_id::text, '-', ''), 1, 8));

    -- 3. Insert into auth.users (INCLUDES ROLE IN RAW_USER_META_DATA)
    INSERT INTO auth.users (
        instance_id,
        id,
        aud,
        role,
        email,
        encrypted_password,
        email_confirmed_at,
        raw_app_meta_data,
        raw_user_meta_data,
        created_at,
        updated_at,
        confirmation_token,
        email_change,
        email_change_token_new,
        recovery_token,
        is_super_admin
    ) VALUES (
        '00000000-0000-0000-0000-000000000000',
        new_user_id,
        'authenticated',
        'authenticated',
        new_email,
        crypt(new_password, gen_salt('bf')),
        now(),
        '{"provider": "email", "providers": ["email"]}',
        jsonb_build_object('full_name', new_name, 'role', new_role), -- ADDED ROLE HERE
        now(),
        now(),
        '',
        '',
        '',
        '',
        false
    );

    -- 4. Insert into auth.identities
    INSERT INTO auth.identities (
        id,
        user_id,
        identity_data,
        provider,
        provider_id,
        last_sign_in_at,
        created_at,
        updated_at
    ) VALUES (
        gen_random_uuid(),
        new_user_id,
        jsonb_build_object('sub', new_user_id, 'email', new_email),
        'email',
        new_user_id::text,
        now(),
        now(),
        now()
    );

    -- 5. Insert/Update Profile (The trigger will have already created the profile, but we ensure it's correct)
    INSERT INTO public.profiles (
        id, 
        email, 
        full_name, 
        role, 
        referral_code,
        status
    ) VALUES (
        new_user_id, 
        new_email, 
        new_name, 
        new_role::public.user_role,
        ref_code,
        'active'
    )
    ON CONFLICT (id) DO UPDATE 
    SET full_name = EXCLUDED.full_name;

    RETURN new_user_id;
END;
$$;

CREATE FUNCTION public.admin_create_vendor(new_email text, new_password text, new_name text, business_name text, phone text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'extensions'
    AS $$
DECLARE
    new_user_id uuid;
BEGIN
    -- Check if caller is admin
    IF NOT EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin') THEN
        RAISE EXCEPTION 'Access denied';
    END IF;

    -- Create user (reuse existing logic if possible, or direct insert for simplicity in RPC)
    -- Using the previously defined admin_create_user logic but adapted
    
    -- Check existence
    IF EXISTS (SELECT 1 FROM auth.users WHERE email = new_email) THEN
        RAISE EXCEPTION 'User already exists';
    END IF;

    new_user_id := gen_random_uuid();

    -- Insert into auth.users (Mocking auth.users insert for RPC - in real Supabase this is done via API, 
    -- but since we are simulating "Edge Function" logic via RPC for self-contained setup)
    -- Note: Direct insert to auth.users works if the role has permissions (postgres/service_role)
    -- SECURITY DEFINER should handle this.
    
    INSERT INTO auth.users (
        instance_id, id, aud, role, email, encrypted_password, email_confirmed_at, 
        raw_app_meta_data, raw_user_meta_data, created_at, updated_at
    ) VALUES (
        '00000000-0000-0000-0000-000000000000', new_user_id, 'authenticated', 'authenticated', 
        new_email, crypt(new_password, gen_salt('bf')), now(),
        '{"provider": "email", "providers": ["email"]}', 
        jsonb_build_object('full_name', new_name), now(), now()
    );

    INSERT INTO auth.identities (
        id, user_id, identity_data, provider, last_sign_in_at, created_at, updated_at
    ) VALUES (
        gen_random_uuid(), new_user_id, jsonb_build_object('sub', new_user_id, 'email', new_email), 
        'email', now(), now(), now()
    );

    -- Create Profile
    INSERT INTO public.profiles (id, email, full_name, role, status, phone, referral_code)
    VALUES (
        new_user_id, new_email, new_name, 'vendor', 'active', phone,
        upper(substring(replace(new_user_id::text, '-', ''), 1, 8))
    )
    ON CONFLICT (id) DO UPDATE SET role = 'vendor', status = 'active';

    -- Create Vendor Profile
    INSERT INTO public.vendors (profile_id, business_name, contact_name, phone, email, is_active)
    VALUES (new_user_id, business_name, new_name, phone, new_email, true);

    -- Log Action
    INSERT INTO public.audit_logs (action, entity_type, entity_id, details, admin_id)
    VALUES ('VENDOR_CREATED', 'user', new_user_id, jsonb_build_object('email', new_email), auth.uid());

    RETURN new_user_id;
END;
$$;

CREATE FUNCTION public.admin_create_vendor(v_name text, v_contact_name text, v_phone text, v_email text, v_password text, v_business_type text DEFAULT 'kitchen'::text, v_gst_no text DEFAULT ''::text, v_negotiated_price numeric DEFAULT 0, v_details jsonb DEFAULT '{}'::jsonb, v_location_data jsonb DEFAULT NULL::jsonb) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'extensions', 'auth', 'pg_temp'
    AS $$
declare v_user uuid := gen_random_uuid(); v_vendor uuid := gen_random_uuid(); l public.vendor_locations; v_slots text[];
begin
  if not _tifbox_staff_ok() then raise exception 'Access denied: Only administrators can create vendors.'; end if;
  if length(coalesce(v_password, '')) < 8 then raise exception 'The password must have at least 8 characters.'; end if;
  if exists (select 1 from auth.users u where lower(u.email) = lower(v_email)) then raise exception 'User with email % already exists', v_email; end if;
  perform set_config('tifbox.creating_vendor', '1', true);

  insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
      created_at, updated_at, confirmation_token, email_change, email_change_token_new, recovery_token, is_super_admin)
  values ('00000000-0000-0000-0000-000000000000', v_user, 'authenticated', 'authenticated', lower(v_email), crypt(v_password, gen_salt('bf')), now(),
      '{"provider":"email","providers":["email"],"role":"vendor"}', jsonb_build_object('full_name', v_name), now(), now(), '', '', '', '', false);
  insert into auth.identities (id, user_id, identity_data, provider, provider_id, last_sign_in_at, created_at, updated_at)
  values (gen_random_uuid(), v_user, jsonb_build_object('sub', v_user, 'email', lower(v_email)), 'email', v_user::text, now(), now(), now());
  update public.profiles set full_name = v_name, phone = v_phone, status = 'active',
    referral_code = coalesce(referral_code, upper(left(replace(v_user::text, '-', ''), 8))) where id = v_user;

  if jsonb_typeof(v_details -> 'active_slots') = 'array' then
    select array_agg(x) into v_slots from jsonb_array_elements_text(v_details -> 'active_slots') x;
  end if;
  insert into public.vendors (id, profile_id, name, business_name, kitchen_name, contact_name, phone, email, business_type, gst_no, negotiated_price,
      is_active, is_approved, is_verified, slug, banner_url, description, is_veg, cuisine, area, eta, starting_price, active_slots)
  values (v_vendor, v_user, v_name, v_name, coalesce(v_details ->> 'kitchen_name', v_name), v_contact_name, v_phone, lower(v_email), v_business_type, v_gst_no, v_negotiated_price,
      true, coalesce((v_details ->> 'is_approved')::boolean, true), coalesce((v_details ->> 'is_verified')::boolean, false),
      coalesce(v_details ->> 'slug', lower(regexp_replace(v_name, '[^a-zA-Z0-9]+', '-', 'g'))), v_details ->> 'banner_url', v_details ->> 'description',
      coalesce((v_details ->> 'is_veg')::boolean, true), v_details ->> 'cuisine', coalesce(v_details ->> 'area', 'Jaipur'), v_details ->> 'eta',
      (v_details ->> 'starting_price')::numeric::int, coalesce(v_slots, array['Breakfast', 'Lunch', 'Dinner']));

  if v_location_data is not null then
    -- The live table and the repository disagree on two column names (name /
    -- location_name, address_line1 / address). Unknown keys are ignored here.
    l := jsonb_populate_record(null::public.vendor_locations, jsonb_build_object(
      'id', gen_random_uuid(), 'vendor_id', v_vendor, 'is_default', true, 'is_active', true, 'created_at', now(), 'updated_at', now(),
      'name', coalesce(v_location_data ->> 'name', 'Main Outlet'), 'location_name', coalesce(v_location_data ->> 'name', 'Main Outlet'),
      'address', v_location_data ->> 'address_line1', 'address_line1', v_location_data ->> 'address_line1',
      'city', coalesce(v_location_data ->> 'city', 'Jaipur'), 'pincode', coalesce(v_location_data ->> 'pincode', ''), 'locality', v_location_data ->> 'locality',
      'geo_lat', v_location_data -> 'geo_lat', 'geo_lng', v_location_data -> 'geo_lng', 'place_id', v_location_data ->> 'place_id',
      'serviceable_radius', coalesce(v_location_data -> 'serviceable_radius', '5000'), 'service_areas', coalesce(v_location_data -> 'service_areas', '[]'),
      'priority_rank', coalesce(v_location_data -> 'priority_rank', '0'), 'active', coalesce(v_location_data -> 'active', 'true')));
    insert into public.vendor_locations select (l).*;
  end if;
  perform set_config('tifbox.creating_vendor', '', true);
  insert into public.audit_logs (action, entity_type, entity_id, admin_id, details) values ('VENDOR_CREATED', 'vendor', v_vendor, auth.uid(), jsonb_build_object('name', v_name));
  return v_vendor;
end $$;

CREATE FUNCTION public.admin_end_holiday(p_id uuid) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare h record; r jsonb; n int := 0; v_meals int := 0;
begin
  if not _tifbox_staff_ok() then raise exception 'NOT_ALLOWED'; end if;
  for h in select * from kitchen_holds where holiday_id = p_id and resumed_at is null and greatest(start_date, _tifbox_today() + 1) <= end_date order by vendor_id, start_date loop
    r := kitchen_resume_hold(h.id, null); n := n + 1; v_meals := v_meals + (r ->> 'meals')::int;
  end loop;
  if n = 0 then raise exception 'This holiday is already over or was taken back.'; end if;
  perform _tifbox_log('HOLIDAY_ENDED', 'holiday', p_id, jsonb_build_object('meals', v_meals));
  return jsonb_build_object('meals', v_meals);
end $$;

CREATE FUNCTION public.admin_give_meals(p_user_id uuid, p_plan_id uuid, p_count integer, p_from date, p_slot text, p_vendor_id uuid, p_rider uuid, p_reason text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare a addresses; v_loc uuid;
begin
  if not _tifbox_staff_ok() then raise exception 'NOT_ALLOWED'; end if;
  if p_count is null or p_count not between 1 and 60 then raise exception 'Choose 1 to 60 meals.'; end if;
  -- The same address the older function picks.
  select * into a from addresses where user_id = p_user_id order by is_default desc, created_at desc limit 1;
  if a.id is null then raise exception 'This customer has no address yet. Add one first.'; end if;
  if a.latitude is null then raise exception 'The main address has no map location. Add it first.'; end if;
  v_loc := _tifbox_outlet(p_vendor_id, a.latitude, a.longitude);
  if v_loc is null then raise exception 'That kitchen does not deliver to the customer’s main address.'; end if;
  if p_rider is not null and not exists (select 1 from profiles where id = p_rider and role = 'delivery' and coalesce(status, 'active') = 'active') then raise exception 'Choose an active rider.'; end if;
  perform admin_grant_and_schedule_credit(p_user_id, p_plan_id, p_count, p_from, p_slot, p_reason);
  update meals_ledger set vendor_id = p_vendor_id, vendor_location_id = v_loc, delivery_partner_id = p_rider, updated_at = now()
    where user_id = p_user_id and is_credit_meal and order_id is null and vendor_id is null and delivery_date >= p_from and slot::text = p_slot and status::text = 'scheduled';
  perform _tifbox_log('MEALS_GIVEN', 'user', p_user_id, jsonb_build_object('meals', p_count, 'from', p_from, 'reason', p_reason));
  perform _tifbox_notify(p_user_id, 'plan', p_count || case when p_count = 1 then ' meal' else ' meals' end || ' planned for you',
    (select coalesce(kitchen_name, name) from vendors where id = p_vendor_id) || ' cooks them, from ' || to_char(p_from, 'FMDD Mon') || '.');
end $$;

CREATE FUNCTION public.admin_grant_and_schedule_credit(target_user_id uuid, plan_id uuid, meals_qty integer, start_date date, target_slot text, admin_note text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $_$
      begin -- tifbox_admin_guard
        if coalesce(auth.role(), '') not in ('', 'service_role') and not coalesce(public.is_admin(auth.uid()), false) then raise exception 'NOT_ALLOWED'; end if;
        perform public._tifbox_inner_admin_grant_and_schedule_credit($1, $2, $3, $4, $5, $6);
      end $_$;

CREATE FUNCTION public.admin_handle_credit_request(p_order_id uuid, p_status public.credit_request_status, p_note text DEFAULT NULL::text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    AS $$
DECLARE
    v_user_id uuid;
    v_month integer;
    v_year integer;
    v_available integer;
BEGIN
    -- Check if admin
    IF NOT public.is_admin(auth.uid()) THEN
        RAISE EXCEPTION 'Only admins can handle credit requests';
    END IF;

    SELECT user_id INTO v_user_id FROM public.orders WHERE id = p_order_id;
    v_month := EXTRACT(MONTH FROM CURRENT_DATE);
    v_year := EXTRACT(YEAR FROM CURRENT_DATE);

    IF p_status = 'APPROVED' THEN
        -- Check available credits
        SELECT available_credits INTO v_available 
        FROM public.user_monthly_pay_later_credits 
        WHERE user_id = v_user_id AND month = v_month AND year = v_year;

        IF v_available IS NULL OR v_available <= 0 THEN
            RAISE EXCEPTION 'Insufficient credits for this month';
        END IF;

        -- Update order
        UPDATE public.orders 
        SET 
            status = 'completed',
            payment_status = 'PAY_LATER',
            credit_request_status = 'APPROVED'
        WHERE id = p_order_id;

        -- Update meals ledger for this order
        UPDATE public.meals_ledger
        SET payment_status = 'PAY_LATER'
        WHERE order_id = p_order_id;

        -- Deduct credit
        UPDATE public.user_monthly_pay_later_credits
        SET 
            used_credits = used_credits + 1,
            available_credits = available_credits - 1,
            updated_at = now()
        WHERE user_id = v_user_id AND month = v_month AND year = v_year;

        -- Log Approval
        INSERT INTO public.credit_approvals (order_id, user_id, status, approved_by, approved_at, note)
        VALUES (p_order_id, v_user_id, 'APPROVED', auth.uid(), now(), p_note);

    ELSIF p_status = 'REJECTED' THEN
        -- Update order
        UPDATE public.orders 
        SET 
            status = 'cancelled',
            payment_status = 'CANCELLED',
            credit_request_status = 'REJECTED'
        WHERE id = p_order_id;

        -- Log Rejection
        INSERT INTO public.credit_approvals (order_id, user_id, status, approved_by, approved_at, note)
        VALUES (p_order_id, v_user_id, 'REJECTED', auth.uid(), now(), p_note);
    END IF;

    -- Log Audit
    INSERT INTO public.audit_logs (action, entity_type, entity_id, admin_id, details)
    VALUES ('HANDLE_CREDIT_REQUEST', 'order', p_order_id, auth.uid(), jsonb_build_object('status', p_status, 'note', p_note));
END;
$$;

CREATE FUNCTION public.admin_hide_review(p_review_id uuid, p_hidden boolean, p_reason text DEFAULT NULL::text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
begin
  if not _tifbox_staff_ok() then raise exception 'NOT_ALLOWED'; end if;
  update meal_ratings set hidden = p_hidden where id = p_review_id;
  if not found then raise exception 'This review no longer exists.'; end if;
  perform _tifbox_log(case when p_hidden then 'REVIEW_HIDDEN' else 'REVIEW_SHOWN' end, 'meal_rating', p_review_id, jsonb_build_object('reason', p_reason));
end $$;

CREATE FUNCTION public.admin_holidays() RETURNS TABLE(id uuid, start_date date, end_date date, slots text[], reason text, kitchens bigint, meals bigint, ended boolean)
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
#variable_conflict use_column
begin
  if not _tifbox_staff_ok() then raise exception 'NOT_ALLOWED'; end if;
  return query select h.holiday_id, min(h.start_date), max(h.end_date), (select array_agg(distinct s order by s desc) from kitchen_holds y, unnest(y.slots) s where y.holiday_id = h.holiday_id), min(h.reason), count(distinct h.vendor_id),
      (select count(*) from kitchen_hold_meals x join kitchen_holds y on y.id = x.hold_id where y.holiday_id = h.holiday_id and x.restored_at is null), bool_and(h.resumed_at is not null) or max(h.end_date) < _tifbox_today()
    from kitchen_holds h where h.holiday_id is not null group by h.holiday_id order by 2 desc limit 100;
end $$;

CREATE FUNCTION public.admin_message_customer(p_user_id uuid, p_title text, p_body text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
begin
  if not _tifbox_staff_ok() then raise exception 'NOT_ALLOWED'; end if;
  if length(trim(coalesce(p_title, ''))) = 0 or length(trim(coalesce(p_body, ''))) = 0 then raise exception 'Enter a title and a message.'; end if;
  if not exists (select 1 from profiles where id = p_user_id and role = 'customer' and coalesce(status, 'active') <> 'deleted') then raise exception 'This customer has no account.'; end if;
  perform _tifbox_notify(p_user_id, 'general', trim(p_title), trim(p_body));
  perform _tifbox_log('CUSTOMER_MESSAGED', 'user', p_user_id, jsonb_build_object('title', p_title, 'message', p_body));
end $$;

CREATE FUNCTION public.admin_order_money(p_order_id uuid) RETURNS TABLE(paid numeric, refunded numeric, due numeric)
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare o orders; v_wallet numeric;
begin
  if not _tifbox_staff_ok() then raise exception 'NOT_ALLOWED'; end if;
  select * into o from orders where id = p_order_id;
  if not found then raise exception 'Order not found.'; end if;
  -- Cash orders: only recorded collections count. The website also writes a
  -- "captured" payment for cash that nobody has collected yet.
  paid := case when lower(coalesce(o.payment_method, '')) = 'cod' then coalesce((select sum(amount) from cash_collections where order_id = o.id), 0)
               when o.payment_method = 'upi' then coalesce((select sum(p.amount) from payments p where p.order_id = o.id and p.status = 'captured'), 0)
               when o.payment_status::text = 'PAID' then o.amount else 0 end;
  refunded := coalesce((select sum(p.amount) from payments p where p.order_id = o.id and p.status = 'refunded'), 0);
  due := case when o.payment_status::text = 'PAID' or lower(o.status::text) in ('cancelled', 'rejected', 'refunded') then 0 else greatest(o.amount - paid, 0) end;
  -- Wallet money is paid too, unless cancelling the order already gave it back.
  v_wallet := case when exists (select 1 from wallet_transactions w where w.user_id = o.user_id and w.type = 'credit'
                                and w.reason = 'Returned from cancelled order #' || upper(left(o.id::text, 8))) then 0 else coalesce(o.wallet_used, 0) end;
  paid := paid + v_wallet;
  return next;
end $$;

CREATE FUNCTION public.admin_override_order_assignment(p_order_id uuid, p_vendor_id uuid, p_delivery_partner_id uuid DEFAULT NULL::uuid, p_note text DEFAULT NULL::text, p_slot text DEFAULT NULL::text) RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
begin
  if not _tifbox_staff_ok() then raise exception 'Access denied: Only administrators can perform overrides.'; end if;
  return _tifbox_assign(p_order_id, p_vendor_id, p_delivery_partner_id, coalesce(nullif(p_note, ''), 'Changed by admin'), p_slot);
end $$;

CREATE FUNCTION public.admin_plan_meals(p_subscription_id uuid, p_from date, p_count integer, p_slots text[], p_extra boolean, p_reason text) RETURNS integer
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare s subscriptions; o orders; m meals_ledger; v_today date := (now() at time zone 'Asia/Kolkata')::date;
  v_open int; v_done int := 0; v_day date := p_from; v_last date; v_slot text; v_slots text[]; v_own text[]; v_due numeric; d order_deliveries; v_vendor uuid;
begin
  if not _tifbox_staff_ok() then raise exception 'NOT_ALLOWED'; end if;
  if p_count is null or p_count not between 1 and 60 then raise exception 'Choose 1 to 60 meals.'; end if;
  if p_from is null or p_from < v_today then raise exception 'Choose today or later.'; end if;
  if length(trim(coalesce(p_reason, ''))) < 3 then raise exception 'Enter a reason.'; end if;
  select o2.* into o from orders o2 join subscriptions s2 on s2.order_id = o2.id where s2.id = p_subscription_id for update of o2;
  select * into s from subscriptions where id = p_subscription_id for update;
  if s.id is null then raise exception 'Plan not found.'; end if;
  if o.id is null or lower(o.status::text) in ('cancelled', 'rejected', 'refunded') then raise exception 'This order was cancelled, so no meals can be added.'; end if;
  select * into m from meals_ledger where subscription_id = s.id order by delivery_date desc, slot desc limit 1;
  if m.id is null then raise exception 'This plan has no meals to continue from.'; end if;

  select array_agg(distinct slot::text) into v_own from meals_ledger where subscription_id = s.id;
  v_slots := coalesce(nullif(p_slots, '{}'), v_own);
  if not v_own @> v_slots then raise exception 'This plan does not include that meal.'; end if;
  select array_agg(x order by x in ('evening', 'dinner'), x <> 'breakfast') into v_slots from unnest(v_slots) x;

  select count(*) into v_open from meals_ledger where subscription_id = s.id and delivery_date >= v_today and _tifbox_rank(status::text) < 5;
  if not coalesce(p_extra, false) and p_count > s.remaining_meals - v_open then
    raise exception 'This plan has % unplanned meals left. Tick “extra” to give more.', greatest(s.remaining_meals - v_open, 0);
  end if;
  select due into v_due from admin_order_money(o.id);

  while v_done < p_count and v_day <= p_from + 120 loop
    foreach v_slot in array v_slots loop
      exit when v_done >= p_count;
      -- Each delivery keeps its own kitchen, rider and address.
      select * into m from meals_ledger where subscription_id = s.id and slot::text = v_slot order by delivery_date desc limit 1;
      select * into d from order_deliveries where order_id = o.id and slot = _tifbox_slot(v_slot);
      v_vendor := case when d.order_id is null then o.vendor_id else d.vendor_id end;
      if v_vendor is null then raise exception 'Choose a kitchen for this order first.'; end if;
      -- A day on which the kitchen does not deliver is skipped.
      continue when not extract(isodow from v_day)::int = any (_tifbox_weekdays(v_vendor, _tifbox_slot(v_slot)));
      continue when exists (select 1 from meals_ledger x where x.subscription_id = s.id and x.delivery_date = v_day and x.slot::text = v_slot and _tifbox_rank(x.status::text) <> 9);
      insert into meals_ledger (subscription_id, order_id, user_id, delivery_date, slot, status, address_id, vendor_id, vendor_location_id, delivery_partner_id, delivery_otp, pending_amount)
      values (s.id, o.id, s.user_id, v_day, v_slot::meal_slot, 'scheduled', m.address_id, v_vendor, case when d.order_id is null then o.vendor_location_id else d.vendor_location_id end, case when d.order_id is null then o.delivery_partner_id else m.delivery_partner_id end, (1000 + floor(random() * 9000))::int::text, coalesce(v_due, 0));
      v_done := v_done + 1; v_last := v_day;
    end loop;
    v_day := v_day + 1;
  end loop;
  if v_done < p_count then raise exception 'There are not enough free days. Choose a later first day.'; end if;

  update subscriptions set status = 'active', updated_at = now(),
    total_meals = total_meals + case when p_extra then v_done else 0 end,
    remaining_meals = remaining_meals + case when p_extra then v_done else 0 end,
    expiry_date = greatest(expiry_date, (v_last + 1)::timestamp at time zone 'Asia/Kolkata' - interval '1 second')
  where id = s.id;
  if _tifbox_rank(o.status::text) >= 5 or lower(o.status::text) in ('tiffin returned') then
    update orders set status = 'ACCEPTED'::order_status, updated_at = now(), updated_by = auth.uid() where id = o.id;
  end if;
  perform _tifbox_log('MEALS_PLANNED', 'order', o.id, jsonb_build_object('meals', v_done, 'from', p_from, 'until', v_last, 'extra', coalesce(p_extra, false), 'reason', p_reason));
  perform _tifbox_notify(s.user_id, 'plan', v_done || case when v_done = 1 then ' meal' else ' meals' end || ' added to your plan',
    'They are delivered from ' || to_char(p_from, 'FMDD Mon') || ' to ' || to_char(v_last, 'FMDD Mon') || '.', o.id);
  return v_done;
end $$;

CREATE FUNCTION public.admin_record_refund(p_order_id uuid, p_amount numeric, p_method text, p_note text DEFAULT NULL::text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare o orders; v record; v_ref text;
begin
  if not _tifbox_staff_ok() then raise exception 'NOT_ALLOWED'; end if;
  if p_method not in ('cash', 'upi', 'bank', 'wallet') then raise exception 'Choose how the money was returned.'; end if;
  if p_amount is null or p_amount <= 0 then raise exception 'Enter a valid amount.'; end if;
  select * into o from orders where id = p_order_id for update;
  select * into v from admin_order_money(p_order_id);
  if p_amount > v.paid - v.refunded then raise exception 'You can refund at most ₹% on this order.', v.paid - v.refunded; end if;
  v_ref := '#' || upper(left(o.id::text, 8));
  insert into payments (order_id, user_id, amount, status, method, note) values (o.id, o.user_id, p_amount, 'refunded', p_method, left(p_note, 300));
  if p_method = 'wallet' then
    update profiles set wallet_balance = coalesce(wallet_balance, 0) + p_amount where id = o.user_id;
    insert into wallet_transactions (user_id, amount, type, reason) values (o.user_id, p_amount, 'credit', 'Refund for order ' || v_ref);
  end if;
  insert into audit_logs (action, entity_type, entity_id, admin_id, details)
  values ('REFUND_RECORDED', 'order', o.id, auth.uid(), jsonb_build_object('amount', p_amount, 'method', p_method, 'note', p_note));
  perform _tifbox_notify(o.user_id, 'payment', '₹' || trim(to_char(p_amount, 'FM999990.##'), '.') || ' refunded',
    case when p_method = 'wallet' then 'It has been added to your TIFBOX wallet.' else 'Refund for order ' || v_ref || '.' end, o.id);
end $$;

CREATE FUNCTION public.admin_reset_password(target_user_id uuid, new_password text) RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'extensions'
    AS $$
DECLARE
    caller_role text;
BEGIN
    -- 1. Check if the caller is an admin
    SELECT p.role::text INTO caller_role
    FROM public.profiles p
    WHERE p.id = auth.uid();

    IF caller_role IS DISTINCT FROM 'admin' THEN
        RAISE EXCEPTION 'Access denied: Only administrators can reset passwords.';
    END IF;

    -- 2. Update password in auth.users
    -- Note: We use pgcrypto's crypt function to hash the password.
    -- Supabase Auth uses bcrypt (bf) by default.
    UPDATE auth.users 
    SET encrypted_password = crypt(new_password, gen_salt('bf')),
        updated_at = now()
    WHERE id = target_user_id;

    -- 3. Log the action (if audit_logs table exists)
    BEGIN
        INSERT INTO public.audit_logs (
            action,
            admin_id,
            target_user_id,
            details,
            created_at
        ) VALUES (
            'ADMIN_PASSWORD_RESET',
            auth.uid(),
            target_user_id,
            'Admin reset password for user ID ' || target_user_id::text,
            now()
        );
    EXCEPTION WHEN OTHERS THEN
        -- Ignore if audit_logs table doesn't exist or insert fails
    END;

    RETURN true;
END;
$$;

CREATE FUNCTION public.admin_send_notification(p_title text, p_body text, p_audience text DEFAULT 'all'::text, p_kind text DEFAULT 'general'::text) RETURNS integer
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare n int; b uuid := gen_random_uuid();
begin
  if not _tifbox_staff_ok() then raise exception 'NOT_ALLOWED'; end if;
  if length(trim(coalesce(p_title, ''))) = 0 then raise exception 'Enter a title.'; end if;
  if p_kind not in ('offer', 'general') then raise exception 'BAD_KIND'; end if;
  insert into notifications (user_id, kind, title, body, batch_id)
  select p.id, p_kind, trim(p_title), trim(coalesce(p_body, '')), b from profiles p
  where p.role = 'customer' and coalesce(p.is_active, true) and coalesce(p.status, 'active') = 'active'
    and (p_audience = 'all' or p_audience = 'active_plan' and exists (
           select 1 from subscriptions s where s.user_id = p.id and s.status = 'active' and s.expiry_date >= now()));
  get diagnostics n = row_count;
  insert into audit_logs (action, entity_type, entity_id, admin_id, details)
  values ('NOTIFICATION_SENT', 'notification', b, auth.uid(), jsonb_build_object('title', p_title, 'audience', p_audience, 'recipients', n));
  return n;
end $$;

CREATE FUNCTION public.admin_set_sign_in_phone(p_user_id uuid, p_phone text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $_$
declare v text := right(regexp_replace(coalesce(p_phone, ''), '\D', '', 'g'), 10); v_old text;
begin
  if not _tifbox_staff_ok() then raise exception 'NOT_ALLOWED'; end if;
  if v !~ '^[6-9]\d{9}$' then raise exception 'Enter a 10-digit mobile number.'; end if;
  if not exists (select 1 from profiles where id = p_user_id and coalesce(status, 'active') <> 'deleted') then raise exception 'This account does not exist.'; end if;
  if exists (select 1 from auth.users where id <> p_user_id and right(phone, 10) = v)
     or exists (select 1 from profiles where id <> p_user_id and right(regexp_replace(phone, '\D', '', 'g'), 10) = v) then
    raise exception 'This phone number is already used by another account.';
  end if;
  select phone into v_old from auth.users where id = p_user_id;
  update auth.users set phone = '91' || v, phone_confirmed_at = now(), updated_at = now() where id = p_user_id;
  update profiles set phone = v, updated_at = now() where id = p_user_id;
  perform _tifbox_log('SIGN_IN_PHONE_SET', 'user', p_user_id, jsonb_build_object('from', v_old, 'to', '91' || v));
end $_$;

CREATE FUNCTION public.admin_settle_credit(target_user_id uuid, settle_amount numeric, payment_mode text, admin_note text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $_$
      begin -- tifbox_admin_guard
        if coalesce(auth.role(), '') not in ('', 'service_role') and not coalesce(public.is_admin(auth.uid()), false) then raise exception 'NOT_ALLOWED'; end if;
        perform public._tifbox_inner_admin_settle_credit($1, $2, $3, $4);
      end $_$;

CREATE FUNCTION public.admin_settle_pay_later_order(p_order_id uuid, p_paid_amount numeric, p_payment_mode text, p_reference text DEFAULT NULL::text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    AS $$
BEGIN
    -- Check if admin
    IF NOT public.is_admin(auth.uid()) THEN
        RAISE EXCEPTION 'Only admins can settle orders';
    END IF;

    UPDATE public.orders
    SET 
        payment_status = 'PAID'
    WHERE id = p_order_id;

    -- Log Audit
    INSERT INTO public.audit_logs (action, entity_type, entity_id, admin_id, details)
    VALUES ('SETTLE_PAY_LATER_ORDER', 'order', p_order_id, auth.uid(), 
            jsonb_build_object('amount', p_paid_amount, 'mode', p_payment_mode, 'ref', p_reference));
END;
$$;

CREATE FUNCTION public.admin_unblock_user(target_user_id uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin') THEN
        RAISE EXCEPTION 'Access denied';
    END IF;

    UPDATE public.profiles
    SET status = 'active',
        blocked_reason = NULL,
        blocked_at = NULL
    WHERE id = target_user_id;

    INSERT INTO public.audit_logs (action, entity_type, entity_id, details, admin_id)
    VALUES ('USER_UNBLOCKED', 'user', target_user_id, NULL, auth.uid());
END;
$$;

CREATE FUNCTION public.admin_vendor_private() RETURNS TABLE(id uuid, email text, gst_no text, negotiated_price numeric, payout_details jsonb)
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
#variable_conflict use_column
begin
  if not _tifbox_staff_ok() then raise exception 'NOT_ALLOWED'; end if;
  return query select v.id, v.email, v.gst_no, v.negotiated_price, v.payout_details from vendors v;
end $$;

CREATE FUNCTION public.allocate_user_monthly_credits(p_user_id uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $_$
      begin -- tifbox_admin_guard
        if coalesce(auth.role(), '') not in ('', 'service_role') and not coalesce(public.is_admin(auth.uid()), false) then raise exception 'NOT_ALLOWED'; end if;
        perform public._tifbox_inner_allocate_user_monthly_credits($1);
      end $_$;

CREATE FUNCTION public.bulk_toggle_meal_hold_idempotent(p_user_id uuid, p_delivery_date date, p_slots text[], p_action_type text, p_action_id uuid, p_actor_id uuid, p_extras jsonb DEFAULT '{}'::jsonb) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $_$
declare
  v_now timestamp := now() at time zone 'Asia/Kolkata';
  v_hold boolean := upper(p_action_type) = 'HOLD';
  v_sub uuid := case when p_extras ->> 'subscription_id' ~ '^[0-9a-fA-F-]{36}$' then (p_extras ->> 'subscription_id')::uuid end;
  v_slot text; v_cut time; v_ids uuid[] := '{}'; v_id uuid;
begin
  if p_user_id is distinct from auth.uid() and not _tifbox_staff_ok() then return jsonb_build_object('success', false, 'error', 'NOT_ALLOWED'); end if;
  if exists (select 1 from meal_history where action_id = p_action_id) then
    return jsonb_build_object('success', true, 'message', 'Already processed', 'already_processed', true);
  end if;

  if not _tifbox_staff_ok() then
    if p_delivery_date < v_now::date then return jsonb_build_object('success', false, 'error', 'PAST_DAY'); end if;
    if p_delivery_date = v_now::date then
      foreach v_slot in array p_slots loop
        select coalesce((select value #>> '{}' from system_settings
                         where key = case when v_slot in ('evening', 'dinner') then 'eveningHoldCutoff' else 'holdCutoff' end),
                        case when v_slot in ('evening', 'dinner') then '16:00' else '08:00' end)::time into v_cut;
        if v_now::time >= v_cut then return jsonb_build_object('success', false, 'error', 'CUTOFF_PASSED'); end if;
      end loop;
    end if;
  end if;

  -- Existing meals only, and only in the state being changed: a held meal can
  -- be resumed and a scheduled one held.
  for v_id in
    update meals_ledger set status = case when v_hold then 'held' else 'scheduled' end::meal_status, updated_at = now()
    where user_id = p_user_id and delivery_date = p_delivery_date and slot::text = any (p_slots)
      and (v_sub is null or subscription_id = v_sub)
      -- The first meal says ACCEPTED as soon as the kitchen takes the order. It is not being cooked yet.
      and status::text = any (case when v_hold then array['scheduled', 'ACCEPTED'] else array['held'] end)
    returning id
  loop v_ids := v_ids || v_id; end loop;

  -- Monthly-credit customers have no planned meals, so holding a day records
  -- one, as before. Plan customers never get an extra meal this way.
  if v_hold and v_sub is null and cardinality(v_ids) = 0 and exists (
       select 1 from monthly_credits where user_id = p_user_id and remaining_credits > 0
         and month = extract(month from p_delivery_date) and year = extract(year from p_delivery_date)) then
    foreach v_slot in array p_slots loop
      if not exists (select 1 from meals_ledger where user_id = p_user_id and delivery_date = p_delivery_date and slot::text = v_slot) then
        insert into meals_ledger (user_id, delivery_date, slot, status, vendor_location_id)
        values (p_user_id, p_delivery_date, v_slot::meal_slot, 'held',
                case when p_extras ->> 'vendor_location_id' ~ '^[0-9a-fA-F-]{36}$' then (p_extras ->> 'vendor_location_id')::uuid end)
        returning id into v_id;
        v_ids := v_ids || v_id;
      end if;
    end loop;
  end if;

  insert into meal_history (action_type, action_id, actor_user_id, metadata)
  values (case when v_hold then 'HOLD' else 'RESUME' end, p_action_id, coalesce(auth.uid(), p_actor_id),
          jsonb_build_object('delivery_date', p_delivery_date, 'slots', p_slots, 'meal_ids', v_ids));
  return jsonb_build_object('success', true, 'status', case when v_hold then 'held' else 'scheduled' end, 'processed_count', cardinality(v_ids));
end $_$;

CREATE FUNCTION public.calculate_distance(lat1 numeric, lng1 numeric, lat2 numeric, lng2 numeric) RETURNS numeric
    LANGUAGE plpgsql IMMUTABLE
    AS $$
DECLARE
    r numeric := 6371; -- Earth's radius in KM
    dlat numeric;
    dlng numeric;
    a numeric;
    c numeric;
BEGIN
    dlat := radians(lat2 - lat1);
    dlng := radians(lng2 - lng1);
    a := sin(dlat/2)^2 + cos(radians(lat1)) * cos(radians(lat2)) * sin(dlng/2)^2;
    c := 2 * atan2(sqrt(a), sqrt(1-a));
    RETURN r * c;
END;
$$;

CREATE FUNCTION public.confirm_handover_receipt(p_handover_id uuid) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    AS $$
DECLARE
    v_handover RECORD;
BEGIN
    SELECT * INTO v_handover FROM public.tiffin_handovers WHERE id = p_handover_id;
    
    IF v_handover IS NULL THEN
        RETURN jsonb_build_object('success', false, 'error', 'Handover record not found');
    END IF;
    
    IF v_handover.delivery_partner_id != auth.uid() THEN
        RETURN jsonb_build_object('success', false, 'error', 'Unauthorized');
    END IF;
    
    UPDATE public.tiffin_handovers
    SET 
        status = 'received_confirmed',
        received_at = now(),
        updated_at = now(),
        updated_by = auth.uid()
    WHERE id = p_handover_id;
    
    -- Log event
    INSERT INTO public.tiffin_handover_events (handover_id, event_type, count, created_by)
    VALUES (p_handover_id, 'RECEIVED', v_handover.received_count, auth.uid());
    
    RETURN jsonb_build_object('success', true);
END;
$$;

CREATE FUNCTION public.confirm_handover_return(p_handover_id uuid, p_return_count integer) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    AS $$
DECLARE
    v_handover RECORD;
BEGIN
    SELECT * INTO v_handover FROM public.tiffin_handovers WHERE id = p_handover_id;
    
    IF v_handover IS NULL THEN
        RETURN jsonb_build_object('success', false, 'error', 'Handover record not found');
    END IF;
    
    IF v_handover.delivery_partner_id != auth.uid() THEN
        RETURN jsonb_build_object('success', false, 'error', 'Unauthorized');
    END IF;
    
    UPDATE public.tiffin_handovers
    SET 
        returned_count = p_return_count,
        status = CASE WHEN p_return_count >= received_count THEN 'closed'::public.handover_status ELSE 'return_pending'::public.handover_status END,
        returned_at = now(),
        updated_at = now(),
        updated_by = auth.uid()
    WHERE id = p_handover_id;
    
    -- Log event
    INSERT INTO public.tiffin_handover_events (handover_id, event_type, count, created_by)
    VALUES (p_handover_id, 'RETURNED', p_return_count, auth.uid());
    
    RETURN jsonb_build_object('success', true);
END;
$$;

CREATE FUNCTION public.customer_booking_rules(p_vendor_id uuid) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
  select jsonb_build_object('upi', _tifbox_upi_on(p_vendor_id), 'now', to_char(now() at time zone 'Asia/Kolkata', 'YYYY-MM-DD"T"HH24:MI:SS'),
    'slots', coalesce((select jsonb_agg(jsonb_build_object('slot', s, 'cutoff', to_char(_tifbox_cutoff(p_vendor_id, s), 'HH24:MI'), 'days', _tifbox_weekdays(p_vendor_id, s), 'next', _tifbox_next_day(p_vendor_id, s)) order by s = 'dinner')
      from unnest(_tifbox_vendor_slots(p_vendor_id)) s where s in ('lunch', 'dinner')), '[]'),
    'closed', coalesce((select jsonb_agg(jsonb_build_object('start_date', c.start_date, 'end_date', c.end_date, 'slots', c.slots)) from customer_kitchen_closed(p_vendor_id) c), '[]'))
$$;

CREATE FUNCTION public.customer_check_coupon(p_code text, p_amount numeric) RETURNS TABLE(code text, discount numeric)
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
  select * from _tifbox_discount(p_code, p_amount) where auth.uid() is not null
$$;

CREATE FUNCTION public.customer_create_cod_order(p_request_id uuid, p_vendor_id uuid, p_plan_id uuid, p_meal_type text, p_slots text[], p_start_date date, p_address_id uuid, p_expected_total numeric, p_second jsonb DEFAULT NULL::jsonb) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare
  v_uid uuid := auth.uid();
  v_order orders;
  v_sub subscriptions;
  v_addr addresses;
  v_plan record;
  v_outlet uuid;
  v_zone uuid;
  v_zone_name text;
  v_meal public.meal_type;
  v_slots text[];
  v_slot text;
  v_ledger_slots text[];
  v_cost numeric;
  v_text text;
  v_role text;
  v_status text;
  v_new public.order_status;
  -- The delivery that goes somewhere else: {"slot", "address_id", "vendor_id"}.
  v_addr2 addresses;
  v_slot2 text;
  v_vendor2 uuid;
  v_outlet2 uuid;
  v_vendors uuid[];
  v_cost2 numeric := 0;
  v_last date;
begin
  if v_uid is null then raise exception 'NOT_SIGNED_IN'; end if;
  if p_request_id is null then raise exception 'BAD_REQUEST'; end if;

  -- One order at a time per customer; a second tap waits for the first.
  perform pg_advisory_xact_lock(hashtextextended('customer_cod_order:' || v_uid, 0));

  select * into v_order from orders where id = p_request_id;
  if found then
    if v_order.user_id is distinct from v_uid then raise exception 'BAD_REQUEST'; end if;
    select * into v_sub from subscriptions where order_id = v_order.id limit 1;
    return jsonb_build_object('order_id', v_order.id, 'subscription_id', v_sub.id, 'total', v_order.amount,
                              'status', v_order.status, 'payment_status', v_order.payment_status, 'already_placed', true);
  end if;

  select role::text, status into v_role, v_status from profiles where id = v_uid;
  if not found then raise exception 'PROFILE_MISSING'; end if;
  if coalesce(v_status, 'active') <> 'active' then raise exception 'ACCOUNT_BLOCKED'; end if;

  if lower(_tifbox_setting('maintenanceMode', 'false')) = 'true' then raise exception 'ORDERS_PAUSED'; end if;
  if coalesce(current_setting('tifbox.pay_by', true), '') <> 'upi' and lower(_tifbox_setting('codEnabled', 'true')) <> 'true' then raise exception 'COD_DISABLED'; end if;

  select * into v_addr from addresses where id = p_address_id and user_id = v_uid;
  if not found then raise exception 'ADDRESS_NOT_FOUND'; end if;
  if v_addr.latitude is null or v_addr.longitude is null then raise exception 'ADDRESS_NEEDS_PIN'; end if;
  v_text := concat_ws(', ', nullif(v_addr.details, ''), nullif(v_addr.landmark, ''), nullif(v_addr.locality, ''),
                      nullif(v_addr.city, ''), nullif(v_addr.pincode, ''));

  if not exists (select 1 from vendors where id = p_vendor_id and is_active and deleted_at is null) then
    raise exception 'KITCHEN_UNAVAILABLE';
  end if;
  v_outlet := _tifbox_outlet(p_vendor_id, v_addr.latitude, v_addr.longitude);
  if v_outlet is null then raise exception 'OUT_OF_RANGE'; end if;

  -- A kitchen that is being closed or put on hold at this moment finishes first.
  v_vendor2 := coalesce((p_second ->> 'vendor_id')::uuid, p_vendor_id);
  perform pg_advisory_xact_lock_shared(hashtextextended('kitchen_hold:' || x, 0)) from (select distinct unnest(array[p_vendor_id, v_vendor2]) x order by 1) y;
  perform 1 from vendors where id in (p_vendor_id, v_vendor2) order by id for share;

  if not exists (select 1 from customer_meal_categories(p_vendor_id, v_addr.latitude, v_addr.longitude, v_text) c
                 where c.meal_type = upper(p_meal_type)) then
    raise exception 'MEAL_UNAVAILABLE';
  end if;
  v_meal := upper(p_meal_type)::public.meal_type;

  select * into v_plan from customer_plan_quotes(p_vendor_id, v_meal::text, v_addr.latitude, v_addr.longitude, v_text) q
    where q.plan_id = p_plan_id;
  if not found then raise exception 'PLAN_UNAVAILABLE'; end if;
  if p_expected_total is distinct from v_plan.price then raise exception 'PRICE_CHANGED'; end if;

  -- Slots: as many as the plan has meals per day, all served by the kitchen.
  select array_agg(distinct _tifbox_slot(s)) into v_slots from unnest(p_slots) s;
  if v_slots is null or array_position(v_slots, null) is not null
     or cardinality(v_slots) <> v_plan.meals_per_day
     or (v_plan.meals_per_day = 2 and not v_slots @> array['lunch', 'dinner']) then
    raise exception 'WRONG_SLOTS';
  end if;
  if not _tifbox_vendor_slots(p_vendor_id) @> v_slots then raise exception 'SLOT_UNAVAILABLE'; end if;

  -- The second address is checked on its own, and so is the kitchen that serves it.
  if p_second is not null and jsonb_typeof(p_second) = 'object' then
    v_slot2 := _tifbox_slot(p_second ->> 'slot');
    if v_plan.meals_per_day <> 2 or v_slot2 is null or v_slot2 not in ('lunch', 'dinner') then raise exception 'WRONG_SLOTS'; end if;
    select * into v_addr2 from addresses where id = (p_second ->> 'address_id')::uuid and user_id = v_uid;
    if not found then raise exception 'ADDRESS_NOT_FOUND'; end if;
    if v_addr2.latitude is null or v_addr2.longitude is null then raise exception 'ADDRESS_NEEDS_PIN'; end if;
    if v_addr2.id = v_addr.id and v_vendor2 = p_vendor_id then
      v_slot2 := null; -- The same delivery twice is an ordinary order.
    else
      v_status := _tifbox_delivery_problem(v_vendor2, v_addr2.latitude, v_addr2.longitude, v_slot2, v_meal::text, p_plan_id);
      if v_status is not null then raise exception 'SECOND_KITCHEN' using detail = v_status; end if;
      v_outlet2 := _tifbox_outlet(v_vendor2, v_addr2.latitude, v_addr2.longitude);
    end if;
  end if;
  if v_slot2 is null then v_vendor2 := p_vendor_id; end if;

  -- The first day has to work for every delivery. An order is never moved to
  -- another day, meal or kitchen here: it is refused, and the customer decides.
  foreach v_slot in array v_slots loop
    v_status := _tifbox_day_problem(case when v_slot = v_slot2 then v_vendor2 else p_vendor_id end, v_slot, p_start_date);
    if v_status is not null then raise exception '%', v_status using detail = v_slot; end if;
  end loop;

  v_zone := _tifbox_zone(v_outlet, v_text);
  select name into v_zone_name from zones where id = v_zone;

  v_cost := _tifbox_cost(p_vendor_id, p_plan_id, v_meal::text, v_plan.price);

  -- 'both' is how the vendor and delivery panels already mark lunch + dinner,
  -- with morning / evening rows in the ledger.
  if v_plan.meals_per_day = 2 then
    v_slot := 'both';
    v_ledger_slots := array['morning', 'evening'];
  else
    v_slot := v_slots[1];
    v_ledger_slots := v_slots;
  end if;
  v_vendors := array[p_vendor_id, p_vendor_id];
  if v_slot2 is not null then
    v_vendors := case when v_slot2 = 'lunch' then array[v_vendor2, p_vendor_id] else array[p_vendor_id, v_vendor2] end;
    -- Each kitchen earns for the meals it cooks. Lunch is the first of the day.
    v_cost2 := round(_tifbox_cost(v_vendor2, p_plan_id, v_meal::text, v_plan.price) * case when v_slot2 = 'lunch' then (v_plan.meals_count + 1) / 2 else v_plan.meals_count / 2 end / v_plan.meals_count, 2);
    v_cost := case when v_vendor2 = p_vendor_id then v_cost - v_cost2
                   else round(v_cost * case when v_slot2 = 'lunch' then v_plan.meals_count / 2 else (v_plan.meals_count + 1) / 2 end / v_plan.meals_count, 2) end;
  end if;
  v_vendors := v_vendors[1:cardinality(v_ledger_slots)];
  select max(day) into v_last from _tifbox_schedule(p_start_date, v_ledger_slots, v_vendors, v_plan.meals_count);

  -- The website writes 'PENDING'. The repository's migrations never add that
  -- label to the enum, so fall back to the original 'pending' where it is absent.
  select e.enumlabel::public.order_status into v_new
  from pg_enum e where e.enumtypid = 'public.order_status'::regtype and e.enumlabel in ('PENDING', 'pending')
  order by e.enumlabel = 'PENDING' desc limit 1;

  insert into orders (id, user_id, plan_id, amount, status, payment_status, payment_method, slot, quantity,
      start_date, delivery_date, wallet_used, vendor_id, vendor_location_id, assigned_zone, delivery_zone,
      assigned_zone_id, delivery_charge, meal_price, total_price, vendor_price, selling_price, profit,
      customer_address, customer_lat, customer_lng, assignment_type, meal_type)
  values (p_request_id, v_uid, p_plan_id, v_plan.price, v_new, 'PENDING', 'cod', v_slot, 1,
      p_start_date, p_start_date, 0, p_vendor_id, v_outlet, v_zone_name,
      case when v_zone_name in ('Zone A', 'Zone B', 'Zone C') then v_zone_name end,
      v_zone, 0, v_plan.price, v_plan.price, v_cost, v_plan.price, v_plan.price - v_cost - v_cost2,
      v_text, v_addr.latitude, v_addr.longitude, 'manual', v_meal);

  -- The insert trigger may have assigned a delivery partner. Read it back.
  select * into v_order from orders where id = p_request_id;

  insert into subscriptions (user_id, plan_id, order_id, status, start_date, expiry_date, quantity, total_meals, remaining_meals)
  values (v_uid, p_plan_id, p_request_id, 'active', p_start_date, greatest(p_start_date + v_plan.validity_days, v_last + 1), 1, v_plan.meals_count, v_plan.meals_count)
  returning * into v_sub;

  insert into meals_ledger (subscription_id, order_id, user_id, delivery_date, slot, status, address_id,
      vendor_id, vendor_location_id, delivery_partner_id, delivery_otp)
  select v_sub.id, p_request_id, v_uid, x.day, x.slot::public.meal_slot, 'scheduled',
         case when y.other then v_addr2.id else p_address_id end, case when y.other then v_vendor2 else p_vendor_id end, case when y.other then v_outlet2 else v_outlet end,
         -- A rider that was assigned by itself rides for the kitchen of the order.
         case when y.other and v_vendor2 <> p_vendor_id then null else v_order.delivery_partner_id end, (1000 + floor(random() * 9000))::int::text
  from _tifbox_schedule(p_start_date, v_ledger_slots, v_vendors, v_plan.meals_count) x cross join lateral (select v_slot2 is not null and _tifbox_slot(x.slot) = v_slot2 as other) y;

  if v_slot2 is not null then
    insert into order_deliveries (order_id, user_id, slot, vendor_id, vendor_location_id, address_id, address_text, vendor_price)
    values (p_request_id, v_uid, v_slot2, v_vendor2, v_outlet2, v_addr2.id, _tifbox_address_text(v_addr2), v_cost2),
           (p_request_id, v_uid, case v_slot2 when 'lunch' then 'dinner' else 'lunch' end, p_vendor_id, v_outlet, v_addr.id, v_text, v_cost);
    perform _tifbox_order_head(p_request_id);
  end if;

  -- No payments row: nothing is paid until the delivery partner records cash
  -- through submit_cash_collection.
  return jsonb_build_object('order_id', v_order.id, 'subscription_id', v_sub.id, 'total', v_order.amount,
                            'status', v_order.status, 'payment_status', v_order.payment_status, 'already_placed', false);
end $$;

CREATE FUNCTION public.customer_delivery_kitchens(p_address_id uuid, p_slot text, p_meal_type text, p_plan_id uuid, p_start_date date DEFAULT NULL::date) RETURNS TABLE(vendor_id uuid, name text, km numeric, meal_title text, meal_types text[], cutoff text, next_day date, on_start boolean)
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
#variable_conflict use_column
declare a addresses; v_slot text := _tifbox_slot(p_slot); v_meal text := upper(p_meal_type);
begin
  select * into a from addresses where id = p_address_id and user_id = auth.uid();
  if a.id is null then raise exception 'ADDRESS_NOT_FOUND'; end if;
  if a.latitude is null or a.longitude is null then raise exception 'ADDRESS_NEEDS_PIN'; end if;
  return query
  select v.id, coalesce(nullif(trim(v.kitchen_name), ''), v.name), round(calculate_distance(a.latitude, a.longitude, l.geo_lat::numeric, l.geo_lng::numeric)::numeric, 1),
    (select m.title from vendor_meals m where m.vendor_id = v.id and m.active and upper(m.meal_type) like v_meal || '%' order by m.created_at, m.id limit 1),
    _tifbox_meal_types(v.id), to_char(_tifbox_cutoff(v.id, v_slot), 'HH24:MI'), _tifbox_next_day(v.id, v_slot, p_start_date),
    p_start_date is null or _tifbox_day_problem(v.id, v_slot, p_start_date) is null
  from vendors v join vendor_locations l on l.id = _tifbox_outlet(v.id, a.latitude, a.longitude)
  where v.is_active and v.deleted_at is null and _tifbox_delivery_problem(v.id, a.latitude, a.longitude, v_slot, v_meal, p_plan_id) is null
  order by 3, 2;
end $$;

CREATE FUNCTION public.customer_kitchen_closed(p_vendor_id uuid) RETURNS TABLE(start_date date, end_date date, slots text[])
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
  select h.start_date, _tifbox_hold_end(h), h.slots from kitchen_holds h where h.vendor_id = p_vendor_id and h.subscription_ids is null and _tifbox_hold_end(h) >= greatest(_tifbox_today(), h.start_date) order by h.start_date
$$;

CREATE FUNCTION public.customer_meal_categories(p_vendor_id uuid, p_lat numeric, p_lng numeric, p_address text DEFAULT NULL::text) RETURNS TABLE(meal_type text, title text, description text, includes text, image_url text, is_veg boolean, calories integer, plan_count integer, from_per_meal numeric)
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
#variable_conflict use_column
declare v_types text[];
begin
  if _tifbox_outlet(p_vendor_id, p_lat, p_lng) is null then return; end if;

  select array_agg(distinct t) into v_types
  from vendor_meals m, unnest(array['STUDENT', 'OFFICE', 'HEALTHY']) t
  where m.vendor_id = p_vendor_id and m.active and upper(m.meal_type) like t || '%';

  if v_types is null then
    -- Meals exist but none is on sale: there is nothing to order.
    if exists (select 1 from vendor_meals m, unnest(array['STUDENT', 'OFFICE', 'HEALTHY']) t
               where m.vendor_id = p_vendor_id and upper(m.meal_type) like t || '%') then return; end if;
    select array_agg(distinct meal_type::text) into v_types from vendor_prices where vendor_id = p_vendor_id;
  end if;
  v_types := coalesce(v_types, array['STUDENT', 'OFFICE', 'HEALTHY']);

  return query
  select t.code, m.title, coalesce(nullif(m.description, ''), s.description), m.includes,
         coalesce(nullif(m.image_url, ''), nullif(s.image_url, '')), m.is_veg, m.calories,
         q.n::int, q.low
  from unnest(array['STUDENT', 'OFFICE', 'HEALTHY']) with ordinality t(code, ord)
  left join lateral (
    select vm.* from vendor_meals vm
    where vm.vendor_id = p_vendor_id and vm.active and upper(vm.meal_type) like t.code || '%'
    order by vm.created_at, vm.id limit 1) m on true
  left join meal_category_settings s on upper(s.meal_type) = t.code
  cross join lateral (
    select count(*) as n, min(ceil(x.price / x.meals_count)) as low
    from customer_plan_quotes(p_vendor_id, t.code, p_lat, p_lng, p_address) x) q
  where t.code = any (v_types)
  order by t.ord;
end $$;

CREATE FUNCTION public.customer_pay_cash_instead(p_order_id uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare o orders;
begin
  select * into o from orders where id = p_order_id and user_id = auth.uid() for update;
  if not found then raise exception 'ORDER_NOT_FOUND'; end if;
  if o.payment_method is distinct from 'upi' or o.payment_status::text = 'PAID' then raise exception 'ALREADY_PAID'; end if;
  if lower(o.status::text) in ('cancelled', 'rejected', 'refunded') then raise exception 'ORDER_ENDED'; end if;
  if exists (select 1 from payments where order_id = o.id and status = 'submitted') then raise exception 'PAYMENT_IN_CHECK'; end if;
  if lower(_tifbox_setting('codEnabled', 'true')) <> 'true' then raise exception 'COD_DISABLED'; end if;
  if now() > _tifbox_pay_until(o) then raise exception 'PAYMENT_LATE'; end if;
  update orders set payment_method = 'cod', updated_at = now() where id = o.id;
end $$;

CREATE FUNCTION public.customer_payment(p_order_id uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare o orders; v vendors; p payments;
begin
  select * into o from orders where id = p_order_id and user_id = auth.uid();
  if not found then raise exception 'ORDER_NOT_FOUND'; end if;
  if o.payment_method is distinct from 'upi' then return null; end if;
  select * into v from vendors where id = o.vendor_id;
  select * into p from payments where order_id = o.id and status <> 'refunded' order by created_at desc limit 1;
  return jsonb_build_object('state', case when o.payment_status::text = 'PAID' then 'paid' when p.status = 'submitted' then 'checking' when lower(o.status::text) in ('cancelled', 'rejected', 'refunded') then 'ended'
      when now() > _tifbox_pay_until(o) then 'late' when p.status = 'failed' then 'refused' else 'waiting' end,
    'amount', o.amount, 'upi_id', v.upi_id, 'payee', coalesce(v.upi_name, v.kitchen_name, v.name), 'note', 'TIFBOX ' || upper(left(o.id::text, 8)),
    'until', _tifbox_pay_until(o), 'reference', p.reference, 'reason', case when p.status = 'failed' then p.note end, 'cash', lower(_tifbox_setting('codEnabled', 'true')) = 'true');
end $$;

CREATE FUNCTION public.customer_place_order(p_request_id uuid, p_vendor_id uuid, p_plan_id uuid, p_meal_type text, p_slots text[], p_start_date date, p_address_id uuid, p_plan_price numeric, p_expected_total numeric, p_coupon text DEFAULT NULL::text, p_use_wallet boolean DEFAULT false, p_second jsonb DEFAULT NULL::jsonb, p_pay_by text DEFAULT 'cod'::text) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare r jsonb; v_off numeric := 0; v_code text; v_wallet numeric := 0; v_cash numeric;
begin
  if p_pay_by not in ('cod', 'upi') then raise exception 'BAD_PAYMENT'; end if;
  if p_pay_by = 'upi' then
    -- One UPI payment goes to one kitchen.
    if coalesce((p_second ->> 'vendor_id')::uuid, p_vendor_id) <> p_vendor_id then raise exception 'UPI_ONE_KITCHEN'; end if;
    if not _tifbox_upi_on(p_vendor_id) then raise exception 'UPI_OFF'; end if;
  end if;
  perform set_config('tifbox.pay_by', p_pay_by, true);
  r := customer_create_cod_order(p_request_id, p_vendor_id, p_plan_id, p_meal_type, p_slots, p_start_date, p_address_id, p_plan_price, p_second);
  if (r ->> 'already_placed')::boolean then return r; end if;

  if nullif(trim(coalesce(p_coupon, '')), '') is not null then
    select code, discount into v_code, v_off from _tifbox_discount(p_coupon, p_plan_price);
    update coupons set used_count = coalesce(used_count, 0) + 1 where code = v_code and (usage_limit is null or coalesce(used_count, 0) < usage_limit);
    if not found then raise exception 'COUPON_USED_UP'; end if;
  end if;
  if p_use_wallet then
    select least(coalesce(wallet_balance, 0), p_plan_price - v_off) into v_wallet from profiles where id = auth.uid() for update;
    v_wallet := greatest(coalesce(v_wallet, 0), 0);
  end if;
  v_cash := p_plan_price - v_off - v_wallet;
  if p_expected_total is distinct from v_cash then raise exception 'PRICE_CHANGED'; end if;

  if v_off > 0 or v_wallet > 0 then
    -- amount is what remains to be collected in cash, as on the website.
    update orders set amount = v_cash, discount = v_off, coupon_code = v_code, wallet_used = v_wallet, total_price = p_plan_price - v_off,
      profit = profit - v_off,
      -- Nothing is left to collect when the wallet covers everything.
      payment_status = case when v_cash = 0 then 'PAID' else payment_status::text end::payment_status
    where id = p_request_id;
    if v_wallet > 0 then
      update profiles set wallet_balance = wallet_balance - v_wallet where id = auth.uid();
      insert into wallet_transactions (user_id, amount, type, reason) values (auth.uid(), v_wallet, 'debit', 'Payment for order #' || upper(left(p_request_id::text, 8)));
    end if;
  end if;
  if p_pay_by = 'upi' and v_cash > 0 then update orders set payment_method = 'upi' where id = p_request_id; end if;
  return r || jsonb_build_object('total', v_cash, 'discount', v_off, 'wallet_used', v_wallet, 'payment_status', case when v_cash = 0 then 'PAID' else r ->> 'payment_status' end);
end $$;

CREATE FUNCTION public.customer_plan_quotes(p_vendor_id uuid, p_meal_type text, p_lat numeric, p_lng numeric, p_address text DEFAULT NULL::text) RETURNS TABLE(plan_id uuid, plan_name text, plan_type text, meals_per_day integer, meals_count integer, validity_days integer, price numeric, description text, image_url text)
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
#variable_conflict use_column
declare
  v_outlet uuid := _tifbox_outlet(p_vendor_id, p_lat, p_lng);
  v_zone uuid;
  v_meal public.meal_type;
  v_slots text[] := _tifbox_vendor_slots(p_vendor_id);
begin
  if v_outlet is null or upper(p_meal_type) not in ('STUDENT', 'OFFICE', 'HEALTHY') then return; end if;
  v_meal := upper(p_meal_type)::public.meal_type;
  v_zone := _tifbox_zone(v_outlet, p_address);

  return query
  with priced as (
    select p.id, p.name, p.type::text as kind,
      case when p.type::text = 'trial' then 1
           when p.name ~* '\m(two|twice|double)' then 2
           when p.name ~* '\m(one|once|single)' then 1
           when p.type::text = 'weekly' and p.meals_count >= 14 then 2
           when p.type::text = 'monthly' and p.meals_count >= 45 then 2
           else 1 end as per_day,
      p.meals_count, coalesce(p.validity_days, 35) as days, p.description, p.image_url, p.created_at,
      vp.selling_price as kitchen_price, zp.selling_price as zone_price,
      coalesce(vp.selling_price, zp.selling_price, (p.meal_prices ->> v_meal::text)::numeric,
        p.price + case v_meal when 'OFFICE' then 10 when 'HEALTHY' then 20 else 0 end) as amount
    from plans p
    left join vendor_prices vp on vp.vendor_id = p_vendor_id and vp.plan_id = p.id and vp.meal_type::text = v_meal::text and vp.selling_price > 0
    left join plan_prices zp on zp.zone_id = v_zone and zp.plan_id = p.id and zp.meal_type = v_meal and zp.selling_price > 0
    where p.is_active
      and p.type::text in ('trial', 'weekly', 'monthly')
      and (p.meal_type is null or p.meal_type = v_meal)
      and not exists (select 1 from vendor_plans x
                      where x.vendor_id = p_vendor_id and x.plan_id = p.id and x.meal_type = v_meal and not x.is_active)
  ), one_each as (
    select distinct on (kind, per_day) *
    from priced
    where amount > 0 and meals_count > 0
      -- Two meals a day are always lunch and dinner, as on the website.
      and (per_day = 1 and cardinality(v_slots) > 0 or per_day = 2 and v_slots @> array['lunch', 'dinner'])
    order by kind, per_day, (kitchen_price is not null) desc, (zone_price is not null) desc,
             (name ~* '\m(one|two)') desc, created_at desc, days, id
  )
  select o.id, o.name, o.kind, o.per_day, o.meals_count, o.days, o.amount, o.description, o.image_url
  from one_each o
  order by array_position(array['trial', 'weekly', 'monthly'], o.kind), o.per_day;
end $$;

CREATE FUNCTION public.customer_submit_payment(p_order_id uuid, p_reference text, p_proof_path text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $_$
declare o orders; v_ref text := regexp_replace(coalesce(p_reference, ''), '\s', '', 'g');
begin
  select * into o from orders where id = p_order_id and user_id = auth.uid() for update;
  if not found then raise exception 'ORDER_NOT_FOUND'; end if;
  if o.payment_method is distinct from 'upi' or o.payment_status::text = 'PAID' then raise exception 'ALREADY_PAID'; end if;
  if lower(o.status::text) in ('cancelled', 'rejected', 'refunded') then raise exception 'ORDER_ENDED'; end if;
  if exists (select 1 from payments where order_id = o.id and status = 'submitted') then raise exception 'PAYMENT_IN_CHECK'; end if;
  if now() > _tifbox_pay_until(o) then raise exception 'PAYMENT_LATE'; end if;
  if v_ref !~ '^\d{12}$' then raise exception 'BAD_REFERENCE'; end if;
  if exists (select 1 from payments where reference = v_ref and status in ('submitted', 'captured')) then raise exception 'REFERENCE_USED'; end if;
  if p_proof_path is null or p_proof_path not like auth.uid() || '/' || o.id || '/%' or not exists (select 1 from storage.objects where bucket_id = 'payment-proofs' and name = p_proof_path) then raise exception 'PROOF_MISSING'; end if;
  insert into payments (order_id, user_id, vendor_id, amount, status, method, reference, proof_path) values (o.id, o.user_id, o.vendor_id, o.amount, 'submitted', 'upi', v_ref, p_proof_path);
exception when unique_violation then raise exception 'REFERENCE_USED';
end $_$;

CREATE FUNCTION public.deduct_monthly_credit() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare v_was boolean := tg_op = 'UPDATE' and _tifbox_rank(old.status::text) between 5 and 8; v_is boolean := _tifbox_rank(new.status::text) between 5 and 8;
begin
  if v_was = v_is then return new; end if;
  update monthly_credits set used_credits = used_credits + case when v_is then 1 else -1 end,
    remaining_credits = remaining_credits - case when v_is then 1 else -1 end, updated_at = now()
  where user_id = new.user_id and month = extract(month from new.delivery_date) and year = extract(year from new.delivery_date)
    and (not v_is or remaining_credits > 0);
  return new;
end $$;

CREATE FUNCTION public.deduct_subscription_meal_balance() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare v_was boolean := tg_op = 'UPDATE' and _tifbox_rank(old.status::text) between 5 and 8; v_is boolean := _tifbox_rank(new.status::text) between 5 and 8;
begin
  if new.subscription_id is null or v_was = v_is then return new; end if;
  update subscriptions set remaining_meals = greatest(0, least(total_meals, remaining_meals + case when v_is then -1 else 1 end)), updated_at = now()
  where id = new.subscription_id;
  return new;
end $$;

CREATE FUNCTION public.finish_phone_sign_in() RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $_$
declare v_id uuid := auth.uid(); v_session text := auth.jwt() ->> 'session_id';
begin
  if v_id is null then raise exception 'NOT_SIGNED_IN'; end if;
  -- Only a session that was itself opened with a code may do this.
  if not coalesce(auth.jwt() -> 'amr', '[]') @> '[{"method": "otp"}]' then return; end if;
  if not exists (select 1 from auth.users where id = v_id and raw_app_meta_data @> '{"phone_linked": true}') then return; end if;
  update auth.users set encrypted_password = '', email = null, raw_app_meta_data = raw_app_meta_data - 'phone_linked', updated_at = now() where id = v_id;
  delete from auth.identities where user_id = v_id and provider = 'email';
  if to_regclass('auth.sessions') is not null then execute 'delete from auth.sessions where user_id = $1 and id::text is distinct from $2' using v_id, v_session; end if;
  insert into audit_logs (action, entity_type, entity_id, admin_id, details) values ('PASSWORD_SIGN_IN_ENDED', 'user', v_id, v_id, '{}');
end $_$;

CREATE FUNCTION public.get_vendor_id(uid uuid) RETURNS uuid
    LANGUAGE sql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  SELECT id FROM public.vendors WHERE profile_id = uid;
$$;

CREATE FUNCTION public.handle_new_user() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare v_role public.user_role := 'customer';
  v_phone text := coalesce(nullif(new.phone, ''), nullif(new.raw_user_meta_data ->> 'phone', ''));
  v_name text := coalesce(nullif(trim(new.raw_user_meta_data ->> 'full_name'), ''), 'New User');
begin
  if new.raw_app_meta_data ->> 'role' is not null then
    v_role := (new.raw_app_meta_data ->> 'role')::public.user_role;
  elsif new.raw_user_meta_data ->> 'role' is not null and _tifbox_staff_ok() then
    v_role := (new.raw_user_meta_data ->> 'role')::public.user_role;
  end if;
  if v_role = 'customer' then
    v_name := coalesce(_tifbox_name(v_name), 'New User');
    if _tifbox_phone(v_phone) is not null then
      perform pg_advisory_xact_lock(hashtextextended('tifbox_phone:' || _tifbox_phone(v_phone), 0));
      if exists (select 1 from profiles where _tifbox_phone(phone) = _tifbox_phone(v_phone) and role = 'customer' and id <> new.id and coalesce(status, 'active') <> 'deleted') then
        raise exception 'PHONE_IN_USE';
      end if;
      -- Ten digits, as in every other profile, so that searches and exports match.
      v_phone := _tifbox_phone(v_phone);
    end if;
  end if;

  insert into profiles (id, email, phone, full_name, role, is_active)
  values (new.id, nullif(new.email, ''), v_phone, v_name, v_role, true)
  on conflict (id) do update set
    email = coalesce(excluded.email, profiles.email),
    phone = coalesce(profiles.phone, excluded.phone),
    full_name = case when profiles.full_name = 'New User' then excluded.full_name else profiles.full_name end;
  return new;
end $$;

CREATE FUNCTION public.is_admin(uid uuid) RETURNS boolean
    LANGUAGE sql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.profiles
    WHERE id = uid AND role = 'admin'::public.user_role
  );
$$;

CREATE FUNCTION public.is_location_owner(uid uuid, loc_id uuid) RETURNS boolean
    LANGUAGE sql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.vendor_locations vl
    JOIN public.vendors v ON v.id = vl.vendor_id
    WHERE v.profile_id = uid AND vl.id = loc_id
  );
$$;

CREATE FUNCTION public.kitchen_add_customer(p_name text, p_phone text, p_address jsonb DEFAULT NULL::jsonb) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare v_kitchen uuid := _tifbox_my_kitchen(); v uuid; v_problem text; a jsonb := coalesce(p_address, '{}');
begin
  if (select count(*) from profiles where created_by_id = auth.uid() and created_at > now() - interval '1 day') >= 100 then raise exception 'You have added 100 people today. Please go on tomorrow.'; end if;
  if coalesce(trim(a ->> 'details'), '') <> '' then
    v_problem := _tifbox_address_problem(a ->> 'details', a ->> 'landmark', a ->> 'locality', a ->> 'city', a ->> 'pincode');
    if v_problem is not null then raise exception '%', case v_problem when 'BAD_PINCODE' then 'Enter a 6-digit pincode.' else 'Enter the flat, building and street.' end; end if;
  end if;
  v := _tifbox_create_person('customer', p_name, p_phone);
  if coalesce(trim(a ->> 'details'), '') <> '' then
    -- No map position yet: the customer places the pin before the first order.
    insert into addresses (user_id, type, details, landmark, locality, city, pincode, is_default)
    values (v, 'Home', trim(a ->> 'details'), nullif(trim(a ->> 'landmark'), ''), nullif(trim(a ->> 'locality'), ''), nullif(trim(a ->> 'city'), ''), nullif(trim(a ->> 'pincode'), ''), true);
  end if;
  perform _tifbox_log('CUSTOMER_ADDED', 'user', v, jsonb_build_object('name', _tifbox_name(p_name), 'kitchen', v_kitchen));
  return v;
end $$;

CREATE FUNCTION public.kitchen_customers() RETURNS TABLE(id uuid, name text, phone text, area text, added boolean, signed_in boolean, since timestamp with time zone, plans jsonb)
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
#variable_conflict use_column
declare v uuid := _tifbox_my_kitchen(); v_me uuid := auth.uid();
begin
  return query
  -- The second kitchen of an order knows its customer too, and only its own meals of the plan.
  with mine as (select o.id from orders o where o.vendor_id = v union select d.order_id from order_deliveries d where d.vendor_id = v),
  who as (select o.user_id as id from orders o where o.id in (select id from mine) and o.user_id is not null and lower(o.status::text) not in ('rejected') union select p.id from profiles p where p.role = 'customer' and p.created_by_id = v_me)
  select p.id, p.full_name, p.phone, coalesce((select a.locality from meals_ledger m join addresses a on a.id = m.address_id where m.user_id = p.id and m.vendor_id = v order by m.delivery_date desc limit 1),
      (select a.locality from addresses a where a.user_id = p.id and not exists (select 1 from mine join orders o on o.id = mine.id where o.user_id = p.id) order by a.is_default desc nulls last, a.created_at desc limit 1)),
    coalesce(p.created_by_id = v_me, false), exists (select 1 from auth.users u where u.id = p.id and u.last_sign_in_at is not null) or exists (select 1 from orders o where o.user_id = p.id), p.created_at,
    coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'plan', pl.name, 'meal', o.meal_type, 'total', case when t.shared then t.total else s.total_meals end, 'left', case when t.shared then t.left_ else s.remaining_meals end, 'start', (s.start_date at time zone 'Asia/Kolkata')::date,
        'ends', (s.expiry_date at time zone 'Asia/Kolkata')::date,
        'running', s.status <> 'expired' and s.remaining_meals > 0 and lower(o.status::text) not in ('cancelled', 'rejected', 'refunded') and s.expiry_date >= now(),
        'next', (select min(m.delivery_date) from meals_ledger m where m.subscription_id = s.id and m.vendor_id = v and m.delivery_date >= _tifbox_today() and _tifbox_rank(m.status::text) < 5 and m.status::text <> 'held'),
        'paused', (select count(*) from meals_ledger m where m.subscription_id = s.id and m.vendor_id = v and m.delivery_date >= _tifbox_today() and m.status::text = 'held'),
        'added_days', _tifbox_hold_days(s.id),
        'hold_start', case when s.hold_end_date >= _tifbox_today() then s.hold_start_date end, 'hold_end', case when s.hold_end_date >= _tifbox_today() then s.hold_end_date end) order by s.created_at desc)
      from subscriptions s join orders o on o.id = s.order_id left join plans pl on pl.id = s.plan_id
      cross join lateral (select exists (select 1 from order_deliveries d where d.order_id = o.id and d.vendor_id is distinct from v) as shared,
        count(*) filter (where m.vendor_id = v and _tifbox_rank(m.status::text) <> 9) as total, count(*) filter (where m.vendor_id = v and _tifbox_rank(m.status::text) < 5) as left_ from meals_ledger m where m.subscription_id = s.id) t
      where s.user_id = p.id and o.id in (select id from mine)), '[]')
  from who join profiles p on p.id = who.id where p.role = 'customer' and coalesce(p.status, 'active') <> 'deleted' order by p.full_name;
end $$;

CREATE FUNCTION public.kitchen_hold_list(p_vendor_id uuid DEFAULT NULL::uuid) RETURNS TABLE(id uuid, start_date date, end_date date, planned_end date, slots text[], for_everyone boolean, reason text, created_at timestamp with time zone, created_by text, resumed_from date, resumed_at timestamp with time zone, resumed_by text, meals bigint, customers text[])
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
#variable_conflict use_column
declare v uuid := _tifbox_hold_kitchen(p_vendor_id);
begin
  return query select h.id, h.start_date, _tifbox_hold_end(h), h.end_date, h.slots, h.subscription_ids is null, h.reason, h.created_at, a.full_name, h.resumed_from, h.resumed_at, b.full_name,
      (select count(*) from kitchen_hold_meals x where x.hold_id = h.id),
      coalesce((select array_agg(distinct p.full_name) from kitchen_hold_meals x join profiles p on p.id = x.user_id where x.hold_id = h.id), '{}')
    from kitchen_holds h left join profiles a on a.id = h.created_by left join profiles b on b.id = h.resumed_by where h.vendor_id = v order by h.created_at desc limit 200;
end $$;

CREATE FUNCTION public.kitchen_place_hold(p_id uuid, p_start date, p_end date, p_slots text[], p_subscriptions uuid[], p_reason text, p_vendor_id uuid DEFAULT NULL::uuid) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare v uuid := _tifbox_hold_kitchen(p_vendor_id); v_today date := _tifbox_today(); v_slots text[]; v_subs uuid[]; o kitchen_holds; r record; n int := 0;
  v_reason text := trim(regexp_replace(coalesce(p_reason, ''), '\s+', ' ', 'g')); v_name text; c record; v_people int := 0; v_before jsonb;
begin
  if v is null or p_id is null then raise exception 'NOT_ALLOWED'; end if;
  perform pg_advisory_xact_lock(hashtextextended('kitchen_hold:' || v, 0));
  select * into o from kitchen_holds where id = p_id;
  if o.id is not null then
    if o.vendor_id <> v then raise exception 'NOT_ALLOWED'; end if;
    return (select jsonb_build_object('id', p_id, 'meals', count(*), 'customers', count(distinct user_id), 'already_placed', true) from kitchen_hold_meals where hold_id = p_id);
  end if;
  if p_start is null or p_end is null or p_start < v_today then raise exception 'Choose today or a later day.'; end if;
  if p_start > v_today + 60 then raise exception 'Choose a first day within the next 60 days.'; end if;
  if p_end < p_start then raise exception 'The last day must not be before the first day.'; end if;
  if p_end - p_start > 30 then raise exception 'A hold can last 31 days at most.'; end if;
  if length(v_reason) not between 3 and 200 then raise exception 'Enter a reason of 3 to 200 letters. Customers can read it.'; end if;
  select array_agg(distinct _tifbox_slot(s)) into v_slots from unnest(p_slots) s;
  if v_slots is null or array_position(v_slots, null) is not null or not v_slots <@ array['lunch', 'dinner'] then raise exception 'Choose lunch, dinner or both.'; end if;

  if p_subscriptions is not null then
    select array_agg(distinct s) into v_subs from unnest(p_subscriptions) s;
    if v_subs is null then raise exception 'Choose at least one customer.'; end if;
    if exists (select 1 from unnest(v_subs) x where not exists (select 1 from subscriptions s join orders ord on ord.id = s.order_id where s.id = x and (ord.vendor_id = v or exists (select 1 from order_deliveries d where d.order_id = ord.id and d.vendor_id = v)))) then raise exception 'NOT_ALLOWED'; end if;
  else
    select * into o from kitchen_holds h where h.vendor_id = v and h.subscription_ids is null and h.slots && v_slots and h.start_date <= p_end and _tifbox_hold_end(h) >= greatest(p_start, h.start_date) order by h.start_date limit 1;
    if o.id is not null then raise exception 'All meals are already on hold for %. Choose other days.', _tifbox_days(o.start_date, _tifbox_hold_end(o)); end if;
  end if;

  insert into kitchen_holds (id, vendor_id, start_date, end_date, slots, subscription_ids, reason, created_by) values (p_id, v, p_start, p_end, v_slots, v_subs, v_reason, auth.uid());
  select jsonb_object_agg(x.subscription_id, _tifbox_hold_days(x.subscription_id)) into v_before from (select distinct subscription_id from meals_ledger where vendor_id = v and subscription_id is not null and delivery_date between p_start and p_end) x;
  for r in select id from meals_ledger m where m.vendor_id = v and m.delivery_date between p_start and p_end and _tifbox_slot(m.slot::text) = any (v_slots)
             and (v_subs is null or m.subscription_id = any (v_subs)) and lower(m.status::text) <> 'held' and _tifbox_rank(m.status::text) <= 1
           order by m.subscription_id, m.delivery_date, _tifbox_slot(m.slot::text) = 'dinner', m.id loop
    if _tifbox_hold_meal(p_id, r.id) then n := n + 1; end if;
  end loop;
  for r in select distinct subscription_id as id from kitchen_hold_meals where hold_id = p_id and subscription_id is not null loop perform _tifbox_hold_sync(r.id, (v_before ->> r.id::text)::int); end loop;
  if n = 0 and v_subs is not null then raise exception 'There is nothing to hold for these customers on those days.'; end if;

  select coalesce(nullif(trim(kitchen_name), ''), name) into v_name from vendors where id = v;
  for c in select x.user_id, count(*) as meals, count(distinct x.subscription_id) as plans, max(x.moved_to) as last, (select max(s.expiry_date) from subscriptions s where s.id = any (array_agg(x.subscription_id))) as ends,
             (array_agg(m.order_id))[1] as order_id from kitchen_hold_meals x join meals_ledger m on m.id = x.meal_id where x.hold_id = p_id and x.user_id is not null group by x.user_id loop
    v_people := v_people + 1;
    perform _tifbox_notify(c.user_id, 'plan', 'No ' || case when cardinality(v_slots) = 2 then 'meals' else v_slots[1] end || ' on ' || _tifbox_days(p_start, p_end),
      left(v_name || ' is not cooking then. Reason: ' || v_reason || '. You lose nothing: ' || c.meals || case when c.meals = 1 then ' meal moves' else ' meals move' end || ' to the end of your plan'
        || coalesce(', which now runs until ' || to_char(c.ends at time zone 'Asia/Kolkata', 'FMDD Mon'), '') || '.', 600), c.order_id);
  end loop;
  perform _tifbox_log('MEALS_HELD', 'vendor', v, jsonb_build_object('hold', p_id, 'from', p_start, 'until', p_end, 'slots', v_slots, 'customers', v_people, 'meals', n, 'for_everyone', v_subs is null, 'reason', v_reason));
  return jsonb_build_object('id', p_id, 'meals', n, 'customers', v_people, 'already_placed', false);
end $$;

CREATE FUNCTION public.kitchen_resume_hold(p_id uuid, p_from date DEFAULT NULL::date) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare h kitchen_holds; v_from date; r record; m meals_ledger; n int := 0; v_before jsonb; v_users uuid[] := '{}'; v_name text; u uuid; v_plan record; v_kitchen uuid;
begin
  select * into h from kitchen_holds where id = p_id;
  if h.id is null then raise exception 'This hold no longer exists. Please refresh.'; end if;
  v_kitchen := _tifbox_hold_kitchen(h.vendor_id);
  perform pg_advisory_xact_lock(hashtextextended('kitchen_hold:' || h.vendor_id, 0));
  select * into h from kitchen_holds where id = p_id for update;
  if h.resumed_at is not null then raise exception 'This hold was already ended.'; end if;
  v_from := greatest(coalesce(p_from, _tifbox_today() + 1), _tifbox_today() + 1, h.start_date);
  if v_from > h.end_date then raise exception 'This hold ends on % by itself.', to_char(h.end_date, 'FMDD Mon'); end if;
  update kitchen_holds set resumed_from = v_from, resumed_at = now(), resumed_by = auth.uid() where id = p_id;
  select jsonb_object_agg(x.subscription_id, _tifbox_hold_days(x.subscription_id)) into v_before from (select distinct subscription_id from kitchen_hold_meals where hold_id = p_id and subscription_id is not null) x;

  for r in select * from kitchen_hold_meals where hold_id = p_id and restored_at is null and original_date >= v_from order by subscription_id, original_date, slot = 'dinner', id loop
    select * into m from meals_ledger where id = r.meal_id for update;
    -- Paused, cancelled, cooked, or given to another kitchen since: it stays where it is.
    continue when m.status::text <> 'scheduled' or m.delivery_date < _tifbox_today() or m.vendor_id is distinct from h.vendor_id
      or _tifbox_hold_for(m.vendor_id, m.subscription_id, r.original_date, r.slot) is not null
      or exists (select 1 from meals_ledger x where x.id <> m.id and x.delivery_date = r.original_date and _tifbox_slot(x.slot::text) = r.slot and _tifbox_rank(x.status::text) <> 9
                   and case when m.subscription_id is not null then x.subscription_id = m.subscription_id else x.subscription_id is null and x.user_id = m.user_id end);
    update meals_ledger set delivery_date = r.original_date, updated_at = now(), updated_by = auth.uid() where id = m.id;
    -- A later hold may have moved the same meal once more. That move is undone with it.
    update kitchen_hold_meals set restored_at = now() where meal_id = m.id and restored_at is null and id >= r.id;
    n := n + 1;
    if r.user_id is not null and not r.user_id = any (v_users) then v_users := v_users || r.user_id; end if;
  end loop;
  -- Also for plans whose meals all stayed: they still have to show the hold's new last day.
  for r in select distinct subscription_id from kitchen_hold_meals where hold_id = p_id and subscription_id is not null loop perform _tifbox_hold_sync(r.subscription_id, (v_before ->> r.subscription_id::text)::int); end loop;

  select coalesce(nullif(trim(kitchen_name), ''), name) into v_name from vendors where id = h.vendor_id;
  foreach u in array v_users loop
    select max(s.expiry_date) as ends, (array_agg(s.order_id))[1] as order_id into v_plan from subscriptions s where s.id in (select subscription_id from kitchen_hold_meals where hold_id = p_id and user_id = u);
    perform _tifbox_notify(u, 'plan', 'Your meals start again on ' || to_char(v_from, 'FMDD Mon'),
      v_name || ' is cooking again earlier than planned.' || coalesce(' Your plan runs until ' || to_char(v_plan.ends at time zone 'Asia/Kolkata', 'FMDD Mon') || '.', ''), v_plan.order_id);
  end loop;
  perform _tifbox_log('MEALS_RESUMED_BY_KITCHEN', 'vendor', h.vendor_id, jsonb_build_object('hold', p_id, 'from', v_from, 'customers', cardinality(v_users), 'meals', n));
  return jsonb_build_object('id', p_id, 'from', v_from, 'meals', n, 'customers', cardinality(v_users));
end $$;

CREATE FUNCTION public.kitchen_review_payment(p_payment_id uuid, p_received boolean, p_reason text DEFAULT NULL::text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare p payments; o orders; v_reason text := nullif(trim(coalesce(p_reason, '')), '');
begin
  select o2.* into o from orders o2 join payments p2 on p2.order_id = o2.id where p2.id = p_payment_id for update of o2;
  select * into p from payments where id = p_payment_id for update;
  if p.id is null or not (_tifbox_staff_ok() or coalesce(p.vendor_id = get_vendor_id(auth.uid()), false)) then raise exception 'NOT_ALLOWED'; end if;
  if p.status <> 'submitted' then raise exception 'PAYMENT_ANSWERED'; end if;
  if p_received is null or not p_received and length(coalesce(v_reason, '')) < 3 then raise exception 'REASON_NEEDED'; end if;
  update payments set status = case when p_received then 'captured' else 'failed' end, note = case when p_received then null else left(v_reason, 200) end, reviewed_by = auth.uid(), reviewed_at = now(), captured_at = case when p_received then now() end, updated_at = now() where id = p.id;
  if p_received then update orders set payment_status = 'PAID', updated_at = now(), updated_by = auth.uid() where id = o.id; end if;
  insert into order_status_logs (order_id, previous_status, new_status, changed_by, metadata) values (o.id, o.payment_status::text, case when p_received then 'UPI_RECEIVED' else 'UPI_REFUSED' end, auth.uid(), jsonb_build_object('reference', p.reference, 'reason', v_reason));
  perform _tifbox_notify(o.user_id, 'payment', case when p_received then 'Payment received' else 'We could not find your payment' end,
    case when p_received then '₹' || trim(to_char(p.amount, 'FM999990.##'), '.') || ' for order #' || upper(left(o.id::text, 8)) || '.' || case when lower(o.status::text) in ('cancelled', 'rejected') then ' The order has ended, so TIFBOX will return it.' else '' end
         else left(v_reason, 200) || ' Open the order to send it again.' end, o.id);
end $$;

CREATE FUNCTION public.kitchen_reviews(p_vendor_id uuid) RETURNS TABLE(reviewer text, rating integer, feedback text, created_at timestamp with time zone)
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
  select coalesce(nullif(split_part(trim(p.full_name), ' ', 1), ''), 'Customer'), r.rating, r.feedback, r.created_at
  from meal_ratings r join meals_ledger m on m.id = r.meal_id join profiles p on p.id = r.user_id
  where m.vendor_id = p_vendor_id and not r.hidden order by r.created_at desc limit 30
$$;

CREATE FUNCTION public.kitchen_save_rider(p_id uuid, p_name text, p_phone text, p_vehicle text, p_licence text DEFAULT NULL::text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $_$
declare v_kitchen uuid := _tifbox_my_kitchen(); v uuid := p_id; v_phone text := _tifbox_phone(p_phone); v_name text := _tifbox_name(p_name); v_licence text := nullif(upper(trim(coalesce(p_licence, ''))), '');
begin
  if p_vehicle is null or p_vehicle not in ('Bike', 'Scooter', 'Bicycle', 'Car') then raise exception 'Choose the vehicle.'; end if;
  if v_licence is not null and v_licence !~ '^[A-Z0-9 /-]{5,20}$' then raise exception 'Check the licence number. It has 5 to 20 letters and digits.'; end if;
  if v is null then
    if (select count(*) from profiles where created_by_id = auth.uid() and created_at > now() - interval '1 day') >= 100 then raise exception 'You have added 100 people today. Please go on tomorrow.'; end if;
    v := _tifbox_create_person('delivery', p_name, p_phone);
    update profiles set vendor_mapping = jsonb_build_array(v_kitchen), assigned_areas = '[]', max_active_orders = 5, is_on_duty = false,
      delivery_details = jsonb_build_object('vehicle_type', p_vehicle, 'license_number', v_licence) where id = v;
    perform _tifbox_log('RIDER_ADDED', 'user', v, jsonb_build_object('name', v_name, 'kitchen', v_kitchen));
  else
    if not _tifbox_own_rider(v, v_kitchen) then raise exception 'TIFBOX manages this rider. Please ask support to change the details.'; end if;
    if v_name is null then raise exception 'Enter the full name, using letters only.'; end if;
    if v_phone is null then raise exception 'Enter a valid 10-digit mobile number.'; end if;
    perform _tifbox_move_phone(v, 'delivery', v_phone);
    update profiles set full_name = v_name, phone = v_phone, updated_at = now(),
      delivery_details = coalesce(delivery_details, '{}') || jsonb_build_object('vehicle_type', p_vehicle, 'license_number', v_licence) where id = v;
    perform _tifbox_log('RIDER_UPDATED', 'user', v, jsonb_build_object('name', v_name, 'kitchen', v_kitchen));
  end if;
  return v;
end $_$;

CREATE FUNCTION public.kitchen_save_upi(p_upi_id text, p_upi_name text, p_vendor_id uuid DEFAULT NULL::uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $_$
declare k uuid := case when _tifbox_staff_ok() then p_vendor_id else get_vendor_id(auth.uid()) end; v_id text := nullif(lower(trim(coalesce(p_upi_id, ''))), ''); v_name text := nullif(trim(coalesce(p_upi_name, '')), ''); v_old text;
begin
  if k is null then raise exception 'NOT_ALLOWED'; end if;
  if v_id is not null and v_id !~ '^[a-z0-9._-]{2,64}@[a-z][a-z0-9]{1,31}$' then raise exception 'BAD_UPI'; end if;
  if v_id is not null and length(coalesce(v_name, '')) not between 2 and 60 then raise exception 'BAD_UPI_NAME'; end if;
  select upi_id into v_old from vendors where id = k for update;
  if not found then raise exception 'NOT_ALLOWED'; end if;
  update vendors set upi_id = v_id, upi_name = case when v_id is null then null else v_name end, updated_at = now() where id = k;
  -- Money goes to this id, so every change can be traced.
  insert into audit_logs (action, entity_type, entity_id, admin_id, details) values ('UPI_ID_CHANGED', 'vendor', k, auth.uid(), jsonb_build_object('from', v_old, 'to', v_id));
end $_$;

CREATE FUNCTION public.kitchen_set_rider_active(p_id uuid, p_active boolean) RETURNS integer
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare v_kitchen uuid := _tifbox_my_kitchen(); n int := 0; v_orders uuid[];
begin
  if not _tifbox_own_rider(p_id, v_kitchen) then raise exception 'TIFBOX manages this rider. Please ask support to change the details.'; end if;
  if p_active then
    if exists (select 1 from profiles where id = p_id and status = 'blocked' and blocked_reason is distinct from 'Switched off by the kitchen') then raise exception 'TIFBOX blocked this rider. Please contact support.'; end if;
    update profiles set status = 'active', blocked_reason = null, blocked_at = null, updated_at = now() where id = p_id;
  else
    if exists (select 1 from profiles where id = p_id and is_on_duty) then raise exception 'This rider is on duty. Ask them to end duty and hand in the cash first.'; end if;
    if exists (select 1 from meals_ledger where delivery_partner_id = p_id and _tifbox_rank(status::text) = 4) then raise exception 'This rider still has meals on the way.'; end if;
    select array_agg(distinct order_id) into v_orders from meals_ledger where delivery_partner_id = p_id and _tifbox_rank(status::text) < 4 and order_id is not null;
    perform 1 from orders where id = any (v_orders) order by id for update;
    update meals_ledger set delivery_partner_id = null, updated_at = now(), updated_by = auth.uid() where delivery_partner_id = p_id and _tifbox_rank(status::text) < 4;
    get diagnostics n = row_count;
    update orders set delivery_partner_id = null, updated_at = now(), updated_by = auth.uid() where id = any (v_orders) and delivery_partner_id = p_id;
    update profiles set status = 'blocked', blocked_reason = 'Switched off by the kitchen', blocked_at = now(), is_on_duty = false, updated_at = now() where id = p_id;
  end if;
  perform _tifbox_log(case when p_active then 'RIDER_SWITCHED_ON' else 'RIDER_SWITCHED_OFF' end, 'user', p_id, jsonb_build_object('kitchen', v_kitchen, 'meals_without_rider', n));
  return n;
end $$;

CREATE FUNCTION public.kitchen_update_customer(p_id uuid, p_name text, p_phone text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare v_kitchen uuid := _tifbox_my_kitchen(); p profiles; v text := _tifbox_phone(p_phone); v_name text := _tifbox_name(p_name);
begin
  select * into p from profiles where id = p_id and role = 'customer' and created_by_id = auth.uid() and coalesce(status, 'active') <> 'deleted' for update;
  if p.id is null then raise exception 'NOT_ALLOWED'; end if;
  if exists (select 1 from auth.users where id = p_id and last_sign_in_at is not null) then raise exception 'This customer has signed in, so only they can change their details.'; end if;
  if v_name is null then raise exception 'Enter the full name, using letters only.'; end if;
  if v is null then raise exception 'Enter a valid 10-digit mobile number.'; end if;
  perform _tifbox_move_phone(p_id, 'customer', v);
  update profiles set full_name = v_name, phone = v, updated_at = now() where id = p_id;
  perform _tifbox_log('CUSTOMER_UPDATED', 'user', p_id, jsonb_build_object('name', v_name, 'phone_changed', _tifbox_phone(p.phone) is distinct from v, 'kitchen', v_kitchen));
end $$;

CREATE FUNCTION public.kitchen_upi(p_vendor_id uuid DEFAULT NULL::uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare k uuid := case when _tifbox_staff_ok() then p_vendor_id else get_vendor_id(auth.uid()) end;
begin
  if k is null then raise exception 'NOT_ALLOWED'; end if;
  return (select jsonb_build_object('upi_id', upi_id, 'upi_name', upi_name) from vendors where id = k);
end $$;

CREATE FUNCTION public.panel_set_meal_status(p_meal_id uuid, p_status text, p_reason text DEFAULT NULL::text) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare
  m meals_ledger; o orders; d order_deliveries; v_name text;
  v_to text := upper(trim(p_status));
  v_admin boolean := _tifbox_staff_ok();
  v_kitchen boolean; v_rider boolean;
  v_from int; v_step int; v_whole boolean := false; v_open boolean; v_order text;
begin
  -- Lock the order before the meal, the same way round as everywhere else.
  select o2.* into o from orders o2 join meals_ledger m2 on m2.order_id = o2.id where m2.id = p_meal_id for update of o2;
  select * into m from meals_ledger where id = p_meal_id for update;
  if m.id is null then raise exception 'This meal no longer exists. Please refresh.'; end if;
  v_kitchen := coalesce(m.vendor_id = get_vendor_id(auth.uid()), false) or is_location_owner(auth.uid(), m.vendor_location_id);
  v_rider := coalesce(m.delivery_partner_id = auth.uid(), false);
  if not (v_admin
          or v_kitchen and v_to in ('ACCEPTED', 'REJECTED', 'PREPARING', 'READY_FOR_DISPATCH', 'OUT_FOR_DELIVERY', 'DELIVERED')
          or v_rider and v_to in ('OUT_FOR_DELIVERY', 'DELIVERED', 'RETURNED', 'COMPLETED', 'CANCELLED')) then
    raise exception 'NOT_ALLOWED';
  end if;
  v_from := _tifbox_rank(m.status::text); v_step := _tifbox_rank(v_to);
  if v_step = 0 then raise exception 'BAD_STATUS'; end if;
  if lower(m.status::text) = 'held' then raise exception 'The customer has put this meal on hold.'; end if;
  if v_from = 9 then raise exception 'This meal was cancelled.'; end if;
  if v_step = 9 and v_from >= 5 then raise exception 'This meal has already been delivered.'; end if;
  if v_step <= v_from then
    return jsonb_build_object('meal_status', m.status, 'order_status', o.status, 'changed', false);
  end if;

  -- A UPI order starts when the money has arrived.
  if v_step between 1 and 8 and o.payment_method = 'upi' and o.payment_status::text <> 'PAID' then raise exception 'NOT_PAID_YET'; end if;

  -- Turning down a new order ends the whole order. Turning down one day of a
  -- plan that is already running cancels that day only.
  select * into d from order_deliveries where order_id = o.id and slot = _tifbox_slot(m.slot::text) for update;
  v_whole := v_to = 'REJECTED' and o.id is not null and case when d.order_id is null then o.accepted_at else d.accepted_at end is null;

  -- One of two kitchens turns down its half. The other one keeps its own, and
  -- TIFBOX finds a kitchen for these meals. Nobody loses a meal or pays twice.
  if v_whole and exists (select 1 from order_deliveries where order_id = o.id and vendor_id <> d.vendor_id) then
    select coalesce(nullif(trim(kitchen_name), ''), name) into v_name from vendors where id = d.vendor_id;
    update order_deliveries set vendor_id = null, vendor_location_id = null, accepted_at = null, updated_at = now() where order_id = o.id and slot = d.slot;
    update meals_ledger set vendor_id = null, vendor_location_id = null, delivery_partner_id = null, status = case when status::text = 'held' then status else 'scheduled'::meal_status end, updated_at = now(), updated_by = auth.uid()
      where order_id = o.id and _tifbox_slot(slot::text) = d.slot and _tifbox_rank(status::text) < 5;
    perform _tifbox_order_head(o.id);
    insert into order_status_logs (order_id, meal_ledger_id, previous_status, new_status, changed_by, metadata)
    values (o.id, m.id, m.status::text, 'KITCHEN_NEEDED', auth.uid(), jsonb_build_object('reason', concat_ws(': ', v_name || ' turned down ' || d.slot, left(p_reason, 400))));
    perform _tifbox_notify(o.user_id, 'order', v_name || ' cannot cook your ' || d.slot, 'We are finding another kitchen for it. Your ' || case d.slot when 'dinner' then 'lunch' else 'dinner' end || ' is not affected.', o.id);
    return jsonb_build_object('meal_status', 'scheduled', 'order_status', o.status, 'changed', true);
  end if;
  if d.order_id is not null and v_step between 1 and 8 then
    update order_deliveries set accepted_at = now(), updated_at = now() where order_id = o.id and vendor_id = m.vendor_id and accepted_at is null;
    perform _tifbox_order_head(o.id);
  end if;

  update meals_ledger set status = v_to::meal_status, updated_at = now(), updated_by = auth.uid(),
    delivered_at = case when v_to = 'DELIVERED' then now() else delivered_at end
  where id = m.id;

  if o.id is not null then
    -- A meal that was still on hold when its day passed no longer keeps the order open.
    select exists (select 1 from meals_ledger where order_id = o.id and _tifbox_rank(status::text) < 5
                   and not (status::text = 'held' and delivery_date < (now() at time zone 'Asia/Kolkata')::date)) into v_open;
    v_order := case
      when v_whole then 'REJECTED'
      -- Taking back yesterday's box does not change what today's meal is doing.
      when v_step = 6 and v_open then o.status::text
      -- The other kitchen has not answered yet.
      when v_to = 'ACCEPTED' and exists (select 1 from order_deliveries where order_id = o.id and accepted_at is null) then o.status::text
      when v_step = 9 or v_step >= 5 then case when v_open then 'ACCEPTED' when v_to = 'RETURNED' then 'RETURNED' else 'COMPLETED' end
      else v_to end;
    update orders set status = v_order::order_status, updated_at = now(), updated_by = auth.uid(),
      morning_status = case when _tifbox_slot(m.slot::text) in ('breakfast', 'lunch') and v_to <> 'CANCELLED' then v_to::order_status else morning_status end,
      evening_status = case when _tifbox_slot(m.slot::text) = 'dinner' and v_to <> 'CANCELLED' then v_to::order_status else evening_status end,
      accepted_at = case when d.order_id is null and v_step between 1 and 8 then coalesce(accepted_at, now()) else accepted_at end,
      preparing_at = case when v_to = 'PREPARING' then now() else preparing_at end,
      ready_at = case when v_to = 'READY_FOR_DISPATCH' then now() else ready_at end,
      prepared_at = case when v_to = 'READY_FOR_DISPATCH' then now() else prepared_at end,
      handed_over_at = case when v_to = 'OUT_FOR_DELIVERY' then coalesce(handed_over_at, now()) else handed_over_at end,
      picked_up_at = case when v_to = 'OUT_FOR_DELIVERY' then now() else picked_up_at end,
      delivered_at = case when v_to = 'DELIVERED' then now() else delivered_at end,
      returned_at = case when v_to = 'RETURNED' then now() else returned_at end,
      completed_at = case when v_order = 'COMPLETED' then now() else completed_at end
    where id = o.id;
    if p_reason is not null then
      insert into order_status_logs (order_id, meal_ledger_id, previous_status, new_status, changed_by, metadata)
      values (o.id, m.id, m.status::text, v_to, auth.uid(), jsonb_build_object('reason', left(p_reason, 500)));
    end if;
  end if;
  return jsonb_build_object('meal_status', v_to, 'order_status', coalesce(v_order, ''), 'changed', true);
end $$;

CREATE FUNCTION public.prepare_phone_sign_in(p_phone text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare v text := _tifbox_phone(p_phone); v_ids uuid[];
begin
  if v is null then return; end if;
  perform pg_advisory_xact_lock(hashtextextended('tifbox_phone:' || v, 0));
  if exists (select 1 from auth.users where phone = '91' || v) then return; end if;
  select array_agg(id) into v_ids from profiles where _tifbox_phone(phone) = v and role = 'customer' and coalesce(status, 'active') <> 'deleted';
  if coalesce(cardinality(v_ids), 0) <> 1 then return; end if;
  -- An account that signs in with another number is not touched.
  update auth.users set phone = '91' || v, phone_confirmed_at = now(), updated_at = now(),
    raw_app_meta_data = coalesce(raw_app_meta_data, '{}') || '{"phone_linked": true}'
  where id = v_ids[1] and coalesce(phone, '') = '';
  if not found then return; end if;
  insert into auth.identities (id, user_id, identity_data, provider, provider_id, last_sign_in_at, created_at, updated_at)
  values (gen_random_uuid(), v_ids[1], jsonb_build_object('sub', v_ids[1], 'phone', '91' || v, 'phone_verified', true), 'phone', v_ids[1]::text, now(), now(), now())
  on conflict do nothing;
  insert into audit_logs (action, entity_type, entity_id, details) values ('SIGN_IN_PHONE_LINKED', 'user', v_ids[1], '{}');
end $$;

CREATE FUNCTION public.prevent_role_update() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'public', 'pg_temp'
    AS $$
begin
  -- Admins, the server and the SQL editor may change a role. Nobody else.
  if new.role is distinct from old.role and current_user in ('authenticated', 'anon') and not is_admin(auth.uid()) then
    raise exception 'User role cannot be modified after creation';
  end if;
  -- current_user is authenticated/anon only for direct table writes. Database
  -- functions run as their owner and make their own checks.
  if current_user in ('authenticated', 'anon') and not is_admin(auth.uid())
     and (new.wallet_balance is distinct from old.wallet_balance or new.status is distinct from old.status
          or new.is_active is distinct from old.is_active or new.referral_code is distinct from old.referral_code
          or new.blocked_reason is distinct from old.blocked_reason or new.blocked_at is distinct from old.blocked_at
          or new.max_active_orders is distinct from old.max_active_orders
          or new.assigned_areas is distinct from old.assigned_areas or new.vendor_mapping is distinct from old.vendor_mapping
          -- Columns that exist only in the live database.
          or to_jsonb(new) -> 'vendor_id' is distinct from to_jsonb(old) -> 'vendor_id'
          or to_jsonb(new) -> 'created_by_id' is distinct from to_jsonb(old) -> 'created_by_id') then
    raise exception 'NOT_ALLOWED';
  end if;
  return new;
end $$;

CREATE FUNCTION public.submit_cash_collection(p_meal_id uuid, p_collected_amount numeric, p_payment_method text DEFAULT 'cash'::text, p_reference_id text DEFAULT NULL::text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare m meals_ledger; o orders; v_due numeric; v_left numeric; v_vendor uuid; v_open boolean;
begin
  select * into m from meals_ledger where id = p_meal_id for update;
  if not found then raise exception 'Meal not found. Please refresh the page.'; end if;
  if m.delivery_partner_id is distinct from auth.uid() and not _tifbox_staff_ok() then
    raise exception 'Only the assigned delivery partner can record this payment.';
  end if;
  if p_collected_amount is null or p_collected_amount < 0 then raise exception 'Enter a valid amount.'; end if;
  v_vendor := coalesce(m.vendor_id, (select vendor_id from vendor_locations where id = m.vendor_location_id));

  if m.order_id is not null then
    select * into o from orders where id = m.order_id for update;
    -- What the customer still owes on the whole order.
    v_due := case when o.payment_status::text = 'PAID' or lower(coalesce(o.payment_method, '')) <> 'cod' then coalesce(m.pending_amount, 0)
                  else o.amount - coalesce((select sum(amount) from cash_collections where order_id = o.id), 0) end;
  else
    v_due := coalesce(m.pending_amount, 0);
  end if;
  v_due := greatest(v_due, 0);
  if p_collected_amount > v_due then
    raise exception 'Collected amount (₹%) cannot exceed total due (₹%)', p_collected_amount, v_due;
  end if;
  v_left := v_due - p_collected_amount;

  if p_collected_amount > 0 then
    insert into cash_collections (meal_id, order_id, delivery_partner_id, vendor_id, amount, pending_amount_after, payment_method, reference_id, collected_at)
    values (p_meal_id, m.order_id, coalesce(m.delivery_partner_id, auth.uid()), v_vendor, p_collected_amount, v_left, p_payment_method, p_reference_id, now());
  end if;

  update meals_ledger set collected_cash = coalesce(collected_cash, 0) + p_collected_amount, pending_amount = v_left,
    -- A meal whose box is already back stays that way.
    status = case when v_left <= 0 and lower(status::text) not in ('returned', 'completed', 'box_collected', 'box_returned') then 'DELIVERED'::meal_status else status end,
    delivered_at = case when v_left <= 0 then coalesce(delivered_at, now()) else delivered_at end, updated_at = now()
  where id = p_meal_id;

  if m.order_id is not null then
    -- The next delivery shows only what is still owed.
    update meals_ledger set pending_amount = v_left, updated_at = now()
      where order_id = m.order_id and id <> p_meal_id and lower(status::text) not in ('delivered', 'completed', 'returned', 'cancelled', 'rejected', 'refunded');
    select exists (select 1 from meals_ledger where order_id = m.order_id
                   and lower(status::text) not in ('delivered', 'completed', 'returned', 'box_collected', 'box_returned', 'cancelled', 'rejected', 'refunded')) into v_open;
    update orders set
      payment_status = case when v_left <= 0 then 'PAID' when p_collected_amount > 0 then 'PARTIAL' else payment_status::text end::payment_status,
      status = case when v_open or v_left > 0 then status else 'COMPLETED'::order_status end, updated_at = now()
    where id = m.order_id;
  end if;
end $$;

CREATE FUNCTION public.submit_support_ticket(p_name text, p_contact text, p_topic text, p_message text, p_source text DEFAULT 'website'::text, p_website text DEFAULT ''::text) RETURNS text
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare v uuid;
begin
  if coalesce(p_website, '') <> '' then return 'OK'; end if;
  if (select count(*) from support_tickets where lower(contact) = lower(trim(p_contact)) and created_at > now() - interval '1 hour') >= 3
     or (select count(*) from support_tickets where created_at > now() - interval '1 hour') >= 100 then raise exception 'TOO_MANY'; end if;
  insert into support_tickets (user_id, name, contact, topic, message, source)
  values (auth.uid(), trim(p_name), trim(p_contact), p_topic, trim(p_message), p_source) returning id into v;
  return upper(left(v::text, 8));
end $$;

CREATE FUNCTION public.vendor_assign_delivery_partner(p_order_id uuid, p_delivery_partner_id uuid DEFAULT NULL::uuid, p_note text DEFAULT NULL::text) RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare v uuid := get_vendor_id(auth.uid()); v_slot text;
begin
  if v is null or not exists (select 1 from orders where id = p_order_id and vendor_id = v union all select 1 from order_deliveries where order_id = p_order_id and vendor_id = v) then raise exception 'Forbidden: Order not owned by your kitchen.'; end if;
  if p_delivery_partner_id is not null and not exists (select 1 from profiles where id = p_delivery_partner_id and role = 'delivery' and coalesce(is_active, true)
      and coalesce(status, 'active') = 'active' and (coalesce(vendor_mapping, '[]') in ('[]', 'null') or vendor_mapping @> to_jsonb(v::text))) then
    raise exception 'This rider cannot be chosen. Pick another one.';
  end if;
  -- Only the deliveries this kitchen cooks.
  if exists (select 1 from order_deliveries where order_id = p_order_id) then
    for v_slot in select slot from order_deliveries where order_id = p_order_id and vendor_id = v order by slot = 'dinner' loop
      perform _tifbox_assign(p_order_id, v, p_delivery_partner_id, coalesce(nullif(p_note, ''), 'Assigned by kitchen'), v_slot);
    end loop;
    return true;
  end if;
  return _tifbox_assign(p_order_id, v, p_delivery_partner_id, coalesce(nullif(p_note, ''), 'Assigned by kitchen'));
end $$;

CREATE TABLE public.audit_logs (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    action text NOT NULL,
    entity_type text,
    entity_id uuid,
    details jsonb,
    admin_id uuid,
    ip_address text,
    created_at timestamp with time zone DEFAULT now()
);

CREATE TABLE public.cash_collections (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    meal_id uuid,
    delivery_partner_id uuid,
    amount numeric(12,2) NOT NULL,
    collected_at timestamp with time zone DEFAULT now(),
    payment_method text DEFAULT 'cash'::text,
    reference_id text,
    created_at timestamp with time zone DEFAULT now(),
    order_id uuid,
    vendor_id uuid,
    pending_amount_after numeric(12,2)
);

CREATE TABLE public.coupons (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    code text NOT NULL,
    discount_type text NOT NULL,
    value numeric(12,2) NOT NULL,
    max_discount numeric(12,2),
    min_amount numeric(12,2) DEFAULT 0,
    expiry_date timestamp with time zone,
    usage_limit integer DEFAULT 100,
    used_count integer DEFAULT 0,
    created_at timestamp with time zone DEFAULT now()
);

CREATE TABLE public.credit_approvals (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    order_id uuid,
    user_id uuid,
    status public.credit_request_status DEFAULT 'PENDING'::public.credit_request_status,
    requested_at timestamp with time zone DEFAULT now(),
    approved_by uuid,
    approved_at timestamp with time zone,
    note text,
    created_at timestamp with time zone DEFAULT now()
);

CREATE TABLE public.credit_transactions (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid,
    admin_id uuid,
    type text,
    amount numeric,
    meals_count integer,
    note text,
    created_at timestamp with time zone DEFAULT now(),
    CONSTRAINT credit_transactions_type_check CHECK ((type = ANY (ARRAY['GRANT'::text, 'USAGE'::text, 'SETTLE'::text, 'ADJUST'::text])))
);

CREATE TABLE public.duty_sessions (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    delivery_partner_id uuid NOT NULL,
    vendor_id uuid,
    date date DEFAULT CURRENT_DATE NOT NULL,
    start_time timestamp with time zone DEFAULT now() NOT NULL,
    end_time timestamp with time zone,
    start_odometer_km numeric(10,2),
    end_odometer_km numeric(10,2),
    session_km numeric(10,2),
    status public.duty_status DEFAULT 'ON_DUTY'::public.duty_status NOT NULL,
    start_location_json jsonb,
    end_location_json jsonb,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now(),
    system_cash_collected numeric(10,2) DEFAULT 0,
    manual_cash_submitted numeric(10,2) DEFAULT 0,
    cash_discrepancy_reason text
);

CREATE TABLE public.kitchen_hold_meals (
    id bigint NOT NULL,
    hold_id uuid NOT NULL,
    meal_id uuid NOT NULL,
    subscription_id uuid,
    user_id uuid,
    original_date date NOT NULL,
    moved_to date NOT NULL,
    slot text NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    restored_at timestamp with time zone
);

ALTER TABLE public.kitchen_hold_meals ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.kitchen_hold_meals_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);

CREATE TABLE public.meal_category_settings (
    meal_type text NOT NULL,
    image_url text,
    description text,
    updated_at timestamp with time zone DEFAULT now()
);

CREATE TABLE public.meal_history (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    meal_id uuid,
    action_type text NOT NULL,
    action_id uuid NOT NULL,
    actor_user_id uuid,
    created_at timestamp with time zone DEFAULT now(),
    metadata jsonb DEFAULT '{}'::jsonb,
    CONSTRAINT meal_history_action_type_check CHECK ((action_type = ANY (ARRAY['HOLD'::text, 'RESUME'::text])))
);

CREATE TABLE public.meal_ratings (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    meal_id uuid NOT NULL,
    user_id uuid NOT NULL,
    rating integer NOT NULL,
    feedback text,
    created_at timestamp with time zone DEFAULT now(),
    hidden boolean DEFAULT false NOT NULL,
    CONSTRAINT meal_ratings_rating_check CHECK (((rating >= 1) AND (rating <= 5)))
);

CREATE TABLE public.meals_ledger (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    subscription_id uuid,
    user_id uuid,
    delivery_date date NOT NULL,
    slot public.meal_slot NOT NULL,
    status public.meal_status DEFAULT 'scheduled'::public.meal_status,
    delivery_partner_id uuid,
    address_id uuid,
    collected_cash numeric(12,2) DEFAULT 0,
    pending_amount numeric(12,2) DEFAULT 0,
    delivery_otp text,
    delivered_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now(),
    proof_image text,
    vendor_location_id uuid,
    is_credit_meal boolean DEFAULT false,
    credit_price numeric DEFAULT 0,
    order_id uuid,
    payment_status public.payment_status DEFAULT 'PENDING'::public.payment_status,
    start_odometer numeric,
    end_odometer numeric,
    distance_km numeric,
    vendor_id uuid,
    updated_by uuid,
    accepted_at timestamp with time zone,
    completed_at timestamp with time zone,
    picked_up_at timestamp with time zone,
    prepared_at timestamp with time zone,
    returned_at timestamp with time zone
);

CREATE TABLE public.monthly_credits (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid,
    plan_id uuid,
    month integer NOT NULL,
    year integer NOT NULL,
    total_month_days integer NOT NULL,
    total_credits integer NOT NULL,
    used_credits integer DEFAULT 0,
    remaining_credits integer NOT NULL,
    session_type public.credit_session_type NOT NULL,
    is_held boolean DEFAULT false,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now(),
    CONSTRAINT monthly_credits_month_check CHECK (((month >= 1) AND (month <= 12)))
);

CREATE TABLE public.notifications (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid NOT NULL,
    kind text NOT NULL,
    title text NOT NULL,
    body text DEFAULT ''::text NOT NULL,
    order_id uuid,
    batch_id uuid,
    read_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT notifications_body_check CHECK ((length(body) <= 600)),
    CONSTRAINT notifications_kind_check CHECK ((kind = ANY (ARRAY['order'::text, 'delivery'::text, 'payment'::text, 'plan'::text, 'offer'::text, 'general'::text]))),
    CONSTRAINT notifications_title_check CHECK (((length(title) >= 1) AND (length(title) <= 120)))
);

CREATE TABLE public.order_deliveries (
    order_id uuid NOT NULL,
    slot text NOT NULL,
    user_id uuid,
    vendor_id uuid,
    vendor_location_id uuid,
    address_id uuid,
    address_text text,
    vendor_price numeric DEFAULT 0 NOT NULL,
    accepted_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT order_deliveries_slot_check CHECK ((slot = ANY (ARRAY['lunch'::text, 'dinner'::text])))
);

CREATE TABLE public.order_status_logs (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    order_id uuid,
    meal_ledger_id uuid,
    previous_status text,
    new_status text NOT NULL,
    changed_by uuid,
    changed_at timestamp with time zone DEFAULT now(),
    metadata jsonb DEFAULT '{}'::jsonb
);

CREATE TABLE public.order_vendor_assignments (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    order_id uuid NOT NULL,
    previous_vendor_id uuid,
    new_vendor_id uuid,
    assigned_by uuid,
    assigned_at timestamp with time zone DEFAULT timezone('utc'::text, now()) NOT NULL,
    note text,
    previous_rider_id uuid,
    new_rider_id uuid,
    assignment_type public.assignment_type
);

CREATE TABLE public.payments (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    order_id uuid,
    user_id uuid,
    amount numeric(12,2) NOT NULL,
    currency text DEFAULT 'INR'::text,
    status text NOT NULL,
    method text,
    note text,
    captured_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now(),
    vendor_id uuid,
    reference text,
    proof_path text,
    reviewed_by uuid,
    reviewed_at timestamp with time zone,
    CONSTRAINT payments_status_check CHECK ((status = ANY (ARRAY['submitted'::text, 'captured'::text, 'failed'::text, 'refunded'::text])))
);

CREATE TABLE public.plan_prices (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    zone_id uuid,
    meal_type public.meal_type NOT NULL,
    plan_id uuid,
    selling_price numeric(12,2) NOT NULL,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now()
);

CREATE TABLE public.plans (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    name text NOT NULL,
    type public.plan_type NOT NULL,
    price numeric(12,2) NOT NULL,
    meals_count integer NOT NULL,
    description text,
    created_at timestamp with time zone DEFAULT now(),
    validity_days integer DEFAULT 30,
    is_active boolean DEFAULT true,
    meal_type public.meal_type,
    image_url text,
    updated_at timestamp with time zone DEFAULT now(),
    meal_prices jsonb,
    vendor_id uuid,
    slots text[],
    order_rank integer
);

CREATE TABLE public.profiles (
    id uuid NOT NULL,
    email text,
    phone text,
    role public.user_role DEFAULT 'customer'::public.user_role NOT NULL,
    full_name text,
    dietary_preferences text,
    spice_level text,
    allergens text[],
    wallet_balance numeric(12,2) DEFAULT 0,
    referral_code text DEFAULT upper("substring"(replace((gen_random_uuid())::text, '-'::text, ''::text), 1, 8)),
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now(),
    vendor_details jsonb DEFAULT '{}'::jsonb,
    delivery_details jsonb DEFAULT '{}'::jsonb,
    is_active boolean DEFAULT true,
    status text DEFAULT 'active'::text,
    blocked_reason text,
    blocked_at timestamp with time zone,
    last_login_at timestamp with time zone,
    assigned_areas jsonb DEFAULT '[]'::jsonb,
    vendor_mapping jsonb DEFAULT '[]'::jsonb,
    max_active_orders integer DEFAULT 5,
    is_on_duty boolean DEFAULT false,
    username text,
    vendor_id uuid,
    created_by_id uuid,
    whatsapp_number text,
    address text,
    CONSTRAINT profiles_check CHECK (((email IS NOT NULL) OR (phone IS NOT NULL))),
    CONSTRAINT profiles_full_name_check CHECK (((full_name IS NOT NULL) AND (length(TRIM(BOTH FROM full_name)) > 0))),
    CONSTRAINT profiles_status_check CHECK ((status = ANY (ARRAY['active'::text, 'blocked'::text, 'deleted'::text])))
);

CREATE TABLE public.referrals (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    referrer_id uuid,
    referee_id uuid,
    reward_amount numeric(12,2) DEFAULT 99,
    status text DEFAULT 'pending'::text,
    created_at timestamp with time zone DEFAULT now()
);

CREATE TABLE public.subscriptions (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid,
    plan_id uuid,
    status public.subscription_status DEFAULT 'active'::public.subscription_status,
    start_date timestamp with time zone DEFAULT now(),
    expiry_date timestamp with time zone NOT NULL,
    total_meals integer NOT NULL,
    remaining_meals integer NOT NULL,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now(),
    slot text,
    quantity integer DEFAULT 1,
    order_id uuid,
    held_by_vendor_id uuid,
    hold_start_date date,
    hold_end_date date,
    hold_reason text,
    meal_type public.meal_type,
    CONSTRAINT subscriptions_quantity_check CHECK ((quantity >= 1)),
    CONSTRAINT subscriptions_slot_check CHECK ((slot = ANY (ARRAY['morning'::text, 'evening'::text])))
);

CREATE TABLE public.support_tickets (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid,
    name text NOT NULL,
    contact text NOT NULL,
    topic text NOT NULL,
    message text NOT NULL,
    source text DEFAULT 'website'::text NOT NULL,
    status text DEFAULT 'open'::text NOT NULL,
    admin_note text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT support_tickets_contact_check CHECK (((length(contact) >= 5) AND (length(contact) <= 120))),
    CONSTRAINT support_tickets_message_check CHECK (((length(message) >= 5) AND (length(message) <= 2000))),
    CONSTRAINT support_tickets_name_check CHECK (((length(name) >= 2) AND (length(name) <= 80))),
    CONSTRAINT support_tickets_source_check CHECK ((source = ANY (ARRAY['website'::text, 'app'::text]))),
    CONSTRAINT support_tickets_status_check CHECK ((status = ANY (ARRAY['open'::text, 'in_progress'::text, 'closed'::text]))),
    CONSTRAINT support_tickets_topic_check CHECK ((topic = ANY (ARRAY['general'::text, 'order'::text, 'plan'::text, 'delivery'::text, 'payment'::text, 'refund'::text, 'kitchen'::text, 'bulk'::text, 'delete_account'::text])))
);

CREATE TABLE public.system_settings (
    key text NOT NULL,
    value jsonb NOT NULL,
    updated_by uuid,
    updated_at timestamp with time zone DEFAULT now()
);

CREATE TABLE public.tiffin_handover_events (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    handover_id uuid,
    event_type text NOT NULL,
    count integer NOT NULL,
    notes text,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now()
);

CREATE TABLE public.tiffin_handovers (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    vendor_id uuid,
    delivery_partner_id uuid,
    date date NOT NULL,
    slot public.handover_slot NOT NULL,
    received_count integer DEFAULT 0,
    returned_count integer DEFAULT 0,
    status public.handover_status DEFAULT 'open'::public.handover_status,
    received_at timestamp with time zone,
    returned_at timestamp with time zone,
    created_by uuid,
    updated_by uuid,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now(),
    CONSTRAINT tiffin_handovers_received_count_check CHECK ((received_count >= 0)),
    CONSTRAINT tiffin_handovers_returned_count_check CHECK ((returned_count >= 0))
);

CREATE TABLE public.user_credit_settings (
    user_id uuid NOT NULL,
    is_enabled boolean DEFAULT true,
    monthly_limit integer DEFAULT 10,
    enabled_by uuid,
    enabled_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now()
);

CREATE TABLE public.user_credits (
    user_id uuid NOT NULL,
    meal_balance integer DEFAULT 0,
    total_granted_meals integer DEFAULT 0,
    total_used_meals integer DEFAULT 0,
    outstanding_amount numeric DEFAULT 0,
    settled_amount numeric DEFAULT 0,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now()
);

CREATE TABLE public.user_monthly_pay_later_credits (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid,
    month integer NOT NULL,
    year integer NOT NULL,
    credit_limit integer DEFAULT 10,
    used_credits integer DEFAULT 0,
    available_credits integer DEFAULT 10,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now(),
    CONSTRAINT user_monthly_pay_later_credits_month_check CHECK (((month >= 1) AND (month <= 12)))
);

CREATE TABLE public.vendor_images (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    vendor_id uuid,
    type text,
    image_url text,
    thumb_url text,
    approved boolean DEFAULT false,
    created_at timestamp with time zone DEFAULT now()
);

CREATE TABLE public.vendor_locations (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    vendor_id uuid NOT NULL,
    city text DEFAULT 'Mumbai'::text,
    pincode text,
    is_default boolean DEFAULT false NOT NULL,
    deleted_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    geo_lat numeric(10,8),
    geo_lng numeric(11,8),
    active boolean DEFAULT true,
    place_id text,
    locality text,
    serviceable_radius integer DEFAULT 5000,
    zone_a_charge numeric(10,2) DEFAULT 0,
    zone_b_charge numeric(10,2) DEFAULT 0,
    zone_c_charge numeric(10,2) DEFAULT 0,
    operating_areas text[],
    service_range numeric(10,2) DEFAULT 10.0,
    zone_config jsonb DEFAULT '{"Zone A": {"max": 2, "min": 0, "charge": 0}, "Zone B": {"max": 4, "min": 2, "charge": 20}, "Zone C": {"max": 6, "min": 4, "charge": 40}}'::jsonb,
    meal_price_config jsonb DEFAULT '{"trial": 99, "weekly": 599, "monthly": 2199}'::jsonb,
    priority_rank integer DEFAULT 0,
    zone_id uuid,
    service_areas jsonb,
    address_line1 text NOT NULL,
    address_line2 text,
    name text NOT NULL,
    state text
);

COMMENT ON COLUMN public.vendor_locations.serviceable_radius IS 'Serviceable radius in meters from the location coordinates';

CREATE TABLE public.vendor_meals (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    vendor_id uuid,
    meal_type text,
    title text NOT NULL,
    description text,
    price numeric(10,2) DEFAULT 0 NOT NULL,
    offer_price numeric(10,2),
    is_veg boolean DEFAULT true,
    calories integer,
    includes text,
    image_url text,
    active boolean DEFAULT true,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now(),
    status text,
    meal_slot text
);

CREATE TABLE public.vendor_payouts (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    vendor_id uuid,
    amount numeric(12,2) NOT NULL,
    payment_date date DEFAULT CURRENT_DATE NOT NULL,
    reference_id text,
    notes text,
    created_at timestamp with time zone DEFAULT now(),
    created_by uuid
);

CREATE TABLE public.vendor_plans (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    vendor_id uuid,
    plan_id uuid,
    price numeric(12,2) NOT NULL,
    is_active boolean DEFAULT true,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now(),
    meal_type public.meal_type NOT NULL
);

CREATE TABLE public.vendor_prices (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    vendor_id uuid,
    meal_type public.meal_type NOT NULL,
    plan_id uuid,
    vendor_price numeric(12,2) NOT NULL,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now(),
    selling_price numeric(12,2) DEFAULT 0
);

CREATE TABLE public.vendor_slots (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    vendor_id uuid,
    slot_name text NOT NULL,
    start_time time without time zone,
    end_time time without time zone,
    active boolean DEFAULT true,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now(),
    order_cutoff time without time zone,
    days integer[],
    CONSTRAINT vendor_slots_days_ok CHECK (((days IS NULL) OR ((days <@ ARRAY[1, 2, 3, 4, 5, 6, 7]) AND (cardinality(days) > 0))))
);

COMMENT ON COLUMN public.vendor_slots.order_cutoff IS 'Orders for the same day close at this time in India. Empty: the time in system_settings.';

COMMENT ON COLUMN public.vendor_slots.days IS 'Weekdays with delivery, 1 = Monday to 7 = Sunday. Empty: every day.';

CREATE TABLE public.vendors (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    profile_id uuid,
    name text,
    contact_name text NOT NULL,
    phone text,
    email text NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    deleted_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    business_type text,
    gst_no text,
    payout_details jsonb,
    negotiated_price numeric(12,2) DEFAULT 0,
    kitchen_name text,
    slug text,
    logo_url text,
    banner_url text,
    description text,
    is_approved boolean DEFAULT false,
    is_veg boolean DEFAULT true,
    is_verified boolean DEFAULT false,
    cuisine text,
    area text DEFAULT 'Jaipur'::text,
    rating numeric(2,1),
    eta text,
    starting_price integer,
    active_slots text[] DEFAULT '{Breakfast,Lunch,Dinner}'::text[],
    business_name text,
    whatsapp text,
    rating_count integer DEFAULT 0 NOT NULL,
    upi_id text,
    upi_name text,
    CONSTRAINT vendors_upi_id_check CHECK ((upi_id ~ '^[a-zA-Z0-9._-]{2,64}@[a-zA-Z][a-zA-Z0-9]{1,31}$'::text)),
    CONSTRAINT vendors_upi_name_check CHECK (((length(upi_name) >= 2) AND (length(upi_name) <= 60)))
);

COMMENT ON COLUMN public.vendors.upi_id IS 'Not readable through the API. Customers get it for their own order from customer_payment().';

CREATE TABLE public.wallet_transactions (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid,
    amount numeric(12,2) NOT NULL,
    type text NOT NULL,
    reason text,
    created_at timestamp with time zone DEFAULT now()
);

CREATE TABLE public.zone_areas (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    zone_id uuid,
    area_name text NOT NULL,
    pincode text,
    created_at timestamp with time zone DEFAULT now()
);

CREATE TABLE public.zones (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    name text NOT NULL,
    created_at timestamp with time zone DEFAULT now()
);

ALTER TABLE ONLY public.addresses
    ADD CONSTRAINT addresses_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.audit_logs
    ADD CONSTRAINT audit_logs_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.cash_collections
    ADD CONSTRAINT cash_collections_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.coupons
    ADD CONSTRAINT coupons_code_key UNIQUE (code);

ALTER TABLE ONLY public.coupons
    ADD CONSTRAINT coupons_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.credit_approvals
    ADD CONSTRAINT credit_approvals_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.credit_transactions
    ADD CONSTRAINT credit_transactions_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.duty_sessions
    ADD CONSTRAINT duty_sessions_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.kitchen_hold_meals
    ADD CONSTRAINT kitchen_hold_meals_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.kitchen_holds
    ADD CONSTRAINT kitchen_holds_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.meal_category_settings
    ADD CONSTRAINT meal_category_settings_pkey PRIMARY KEY (meal_type);

ALTER TABLE ONLY public.meal_history
    ADD CONSTRAINT meal_history_action_id_key UNIQUE (action_id);

ALTER TABLE ONLY public.meal_history
    ADD CONSTRAINT meal_history_pkey PRIMARY KEY (id);

ALTER TABLE public.meal_ratings
    ADD CONSTRAINT meal_ratings_feedback_length CHECK ((length(feedback) <= 500)) NOT VALID;

ALTER TABLE ONLY public.meal_ratings
    ADD CONSTRAINT meal_ratings_meal_id_user_id_key UNIQUE (meal_id, user_id);

ALTER TABLE ONLY public.meal_ratings
    ADD CONSTRAINT meal_ratings_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.meals_ledger
    ADD CONSTRAINT meals_ledger_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.monthly_credits
    ADD CONSTRAINT monthly_credits_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.monthly_credits
    ADD CONSTRAINT monthly_credits_user_id_month_year_key UNIQUE (user_id, month, year);

ALTER TABLE ONLY public.notifications
    ADD CONSTRAINT notifications_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.order_deliveries
    ADD CONSTRAINT order_deliveries_pkey PRIMARY KEY (order_id, slot);

ALTER TABLE ONLY public.order_status_logs
    ADD CONSTRAINT order_status_logs_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.order_vendor_assignments
    ADD CONSTRAINT order_vendor_assignments_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.orders
    ADD CONSTRAINT orders_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.payments
    ADD CONSTRAINT payments_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.plan_prices
    ADD CONSTRAINT plan_prices_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.plan_prices
    ADD CONSTRAINT plan_prices_zone_id_meal_type_plan_id_key UNIQUE (zone_id, meal_type, plan_id);

ALTER TABLE ONLY public.plans
    ADD CONSTRAINT plans_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.profiles
    ADD CONSTRAINT profiles_email_key UNIQUE (email);

ALTER TABLE ONLY public.profiles
    ADD CONSTRAINT profiles_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.profiles
    ADD CONSTRAINT profiles_referral_code_key UNIQUE (referral_code);

ALTER TABLE ONLY public.profiles
    ADD CONSTRAINT profiles_username_key UNIQUE (username);

ALTER TABLE ONLY public.referrals
    ADD CONSTRAINT referrals_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.subscriptions
    ADD CONSTRAINT subscriptions_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.support_tickets
    ADD CONSTRAINT support_tickets_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.system_settings
    ADD CONSTRAINT system_settings_pkey PRIMARY KEY (key);

ALTER TABLE ONLY public.tiffin_handover_events
    ADD CONSTRAINT tiffin_handover_events_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.tiffin_handovers
    ADD CONSTRAINT tiffin_handovers_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.tiffin_handovers
    ADD CONSTRAINT unique_handover_record UNIQUE (vendor_id, delivery_partner_id, date, slot);

ALTER TABLE ONLY public.user_credit_settings
    ADD CONSTRAINT user_credit_settings_pkey PRIMARY KEY (user_id);

ALTER TABLE ONLY public.user_credits
    ADD CONSTRAINT user_credits_pkey PRIMARY KEY (user_id);

ALTER TABLE ONLY public.user_monthly_pay_later_credits
    ADD CONSTRAINT user_monthly_pay_later_credits_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.user_monthly_pay_later_credits
    ADD CONSTRAINT user_monthly_pay_later_credits_user_id_month_year_key UNIQUE (user_id, month, year);

ALTER TABLE ONLY public.vendor_images
    ADD CONSTRAINT vendor_images_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.vendor_locations
    ADD CONSTRAINT vendor_locations_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.vendor_meals
    ADD CONSTRAINT vendor_meals_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.vendor_payouts
    ADD CONSTRAINT vendor_payouts_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.vendor_plans
    ADD CONSTRAINT vendor_plans_matrix_unique UNIQUE (vendor_id, plan_id, meal_type);

ALTER TABLE ONLY public.vendor_plans
    ADD CONSTRAINT vendor_plans_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.vendor_prices
    ADD CONSTRAINT vendor_prices_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.vendor_prices
    ADD CONSTRAINT vendor_prices_vendor_id_meal_type_plan_id_key UNIQUE (vendor_id, meal_type, plan_id);

ALTER TABLE ONLY public.vendor_slots
    ADD CONSTRAINT vendor_slots_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.vendors
    ADD CONSTRAINT vendors_phone_key UNIQUE (phone);

ALTER TABLE ONLY public.vendors
    ADD CONSTRAINT vendors_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.vendors
    ADD CONSTRAINT vendors_profile_id_key UNIQUE (profile_id);

ALTER TABLE ONLY public.wallet_transactions
    ADD CONSTRAINT wallet_transactions_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.zone_areas
    ADD CONSTRAINT zone_areas_area_name_zone_id_key UNIQUE (area_name, zone_id);

ALTER TABLE ONLY public.zone_areas
    ADD CONSTRAINT zone_areas_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.zones
    ADD CONSTRAINT zones_name_key UNIQUE (name);

ALTER TABLE ONLY public.zones
    ADD CONSTRAINT zones_pkey PRIMARY KEY (id);

CREATE INDEX idx_audit_logs_admin_id ON public.audit_logs USING btree (admin_id);

CREATE INDEX idx_audit_logs_created_at ON public.audit_logs USING btree (created_at);

CREATE INDEX idx_cash_collections_meal_id ON public.cash_collections USING btree (meal_id);

CREATE INDEX idx_cash_collections_partner_date ON public.cash_collections USING btree (delivery_partner_id, collected_at);

CREATE INDEX idx_duty_sessions_partner_date ON public.duty_sessions USING btree (delivery_partner_id, date);

CREATE INDEX idx_duty_sessions_status ON public.duty_sessions USING btree (status);

CREATE INDEX idx_duty_sessions_vendor_date ON public.duty_sessions USING btree (vendor_id, date);

CREATE INDEX idx_kitchen_hold_meals_hold ON public.kitchen_hold_meals USING btree (hold_id);

CREATE UNIQUE INDEX idx_kitchen_hold_meals_once ON public.kitchen_hold_meals USING btree (meal_id, original_date) WHERE (restored_at IS NULL);

CREATE INDEX idx_kitchen_hold_meals_plan ON public.kitchen_hold_meals USING btree (subscription_id);

CREATE INDEX idx_kitchen_holds_holiday ON public.kitchen_holds USING btree (holiday_id) WHERE (holiday_id IS NOT NULL);

CREATE INDEX idx_kitchen_holds_vendor ON public.kitchen_holds USING btree (vendor_id, end_date);

CREATE INDEX idx_meal_ratings_meal_id ON public.meal_ratings USING btree (meal_id);

CREATE INDEX idx_meals_ledger_delivery_date ON public.meals_ledger USING btree (delivery_date);

CREATE INDEX idx_meals_ledger_status ON public.meals_ledger USING btree (status);

CREATE INDEX idx_meals_ledger_subscription ON public.meals_ledger USING btree (subscription_id, delivery_date);

CREATE INDEX idx_meals_ledger_vendor_location ON public.meals_ledger USING btree (vendor_location_id);

CREATE INDEX idx_notifications_batch ON public.notifications USING btree (batch_id) WHERE (batch_id IS NOT NULL);

CREATE INDEX idx_notifications_user ON public.notifications USING btree (user_id, created_at DESC);

CREATE INDEX idx_order_deliveries_user ON public.order_deliveries USING btree (user_id);

CREATE INDEX idx_order_deliveries_vendor ON public.order_deliveries USING btree (vendor_id, accepted_at);

CREATE INDEX idx_orders_created_at ON public.orders USING btree (created_at);

CREATE INDEX idx_orders_customer_geo ON public.orders USING btree (customer_lat, customer_lng);

CREATE INDEX idx_orders_vendor_location ON public.orders USING btree (vendor_location_id);

CREATE INDEX idx_payments_order_id ON public.payments USING btree (order_id);

CREATE INDEX idx_payments_user_id ON public.payments USING btree (user_id);

CREATE INDEX idx_payments_vendor ON public.payments USING btree (vendor_id, created_at DESC);

CREATE INDEX idx_profiles_full_name ON public.profiles USING gin (full_name extensions.gin_trgm_ops);

CREATE INDEX idx_profiles_phone ON public.profiles USING btree (phone);

CREATE INDEX idx_profiles_phone10 ON public.profiles USING btree (public._tifbox_phone(phone));

CREATE INDEX idx_tickets_status ON public.support_tickets USING btree (status, created_at DESC);

CREATE INDEX idx_tiffin_handovers_date ON public.tiffin_handovers USING btree (date);

CREATE INDEX idx_vendor_locations_geo ON public.vendor_locations USING btree (geo_lat, geo_lng);

CREATE INDEX idx_vendor_locations_vendor_id ON public.vendor_locations USING btree (vendor_id);

CREATE INDEX idx_vendors_active ON public.vendors USING btree (is_active);

CREATE UNIQUE INDEX idx_vendors_email ON public.vendors USING btree (email);

CREATE INDEX idx_vendors_profile_id ON public.vendors USING btree (profile_id);

CREATE UNIQUE INDEX payments_one_reference ON public.payments USING btree (reference) WHERE ((reference IS NOT NULL) AND (status = ANY (ARRAY['submitted'::text, 'captured'::text])));

CREATE UNIQUE INDEX payments_one_waiting ON public.payments USING btree (order_id) WHERE (status = 'submitted'::text);

CREATE TRIGGER on_meal_status_change_deduct_credit AFTER INSERT OR UPDATE OF status ON public.meals_ledger FOR EACH ROW EXECUTE FUNCTION public.deduct_monthly_credit();

CREATE TRIGGER tifbox_one_meal_per_type BEFORE INSERT OR UPDATE ON public.vendor_meals FOR EACH ROW EXECUTE FUNCTION public._tifbox_one_meal_per_type();

CREATE TRIGGER tr_cash_news AFTER INSERT ON public.cash_collections FOR EACH ROW EXECUTE FUNCTION public._tifbox_cash_news();

CREATE TRIGGER tr_check_address BEFORE INSERT OR UPDATE ON public.addresses FOR EACH ROW EXECUTE FUNCTION public._tifbox_check_address();

CREATE TRIGGER tr_check_profile BEFORE UPDATE ON public.profiles FOR EACH ROW EXECUTE FUNCTION public._tifbox_check_profile();

CREATE TRIGGER tr_guard_image BEFORE INSERT OR UPDATE ON public.vendor_images FOR EACH ROW EXECUTE FUNCTION public._tifbox_guard_image();

CREATE TRIGGER tr_guard_meal BEFORE UPDATE ON public.meals_ledger FOR EACH ROW EXECUTE FUNCTION public._tifbox_guard_meal();

CREATE TRIGGER tr_guard_order BEFORE INSERT OR UPDATE ON public.orders FOR EACH ROW EXECUTE FUNCTION public._tifbox_guard_order();

CREATE TRIGGER tr_guard_rating BEFORE INSERT OR UPDATE ON public.meal_ratings FOR EACH ROW EXECUTE FUNCTION public._tifbox_guard_rating();

CREATE TRIGGER tr_guard_subscription BEFORE INSERT OR UPDATE ON public.subscriptions FOR EACH ROW EXECUTE FUNCTION public._tifbox_guard_subscription();

CREATE TRIGGER tr_guard_vendor BEFORE UPDATE ON public.vendors FOR EACH ROW EXECUTE FUNCTION public._tifbox_guard_vendor();

CREATE TRIGGER tr_kitchen_rating AFTER INSERT OR DELETE OR UPDATE ON public.meal_ratings FOR EACH ROW EXECUTE FUNCTION public._tifbox_kitchen_rating();

CREATE TRIGGER tr_meal_news AFTER UPDATE OF status ON public.meals_ledger FOR EACH ROW EXECUTE FUNCTION public._tifbox_meal_news();

CREATE TRIGGER tr_meal_on_hold_day AFTER INSERT OR UPDATE OF status, vendor_id ON public.meals_ledger FOR EACH ROW WHEN (((new.status)::text = 'scheduled'::text)) EXECUTE FUNCTION public._tifbox_meal_on_hold_day();

CREATE TRIGGER tr_new_kitchen_holidays AFTER INSERT OR UPDATE OF is_active ON public.vendors FOR EACH ROW EXECUTE FUNCTION public._tifbox_new_kitchen_holidays();

CREATE TRIGGER tr_on_meal_delivered_deduct_subscription AFTER INSERT OR UPDATE OF status ON public.meals_ledger FOR EACH ROW EXECUTE FUNCTION public.deduct_subscription_meal_balance();

CREATE TRIGGER tr_order_ended AFTER UPDATE OF status ON public.orders FOR EACH ROW EXECUTE FUNCTION public._tifbox_order_ended();

CREATE TRIGGER tr_order_needs_name BEFORE INSERT ON public.orders FOR EACH ROW EXECUTE FUNCTION public._tifbox_order_needs_name();

CREATE TRIGGER tr_order_news AFTER UPDATE OF accepted_at ON public.orders FOR EACH ROW EXECUTE FUNCTION public._tifbox_order_news();

CREATE TRIGGER tr_order_on_hold_day BEFORE INSERT ON public.orders FOR EACH ROW EXECUTE FUNCTION public._tifbox_order_on_hold_day();

CREATE TRIGGER tr_prevent_role_update BEFORE UPDATE ON public.profiles FOR EACH ROW EXECUTE FUNCTION public.prevent_role_update();

ALTER TABLE ONLY public.addresses
    ADD CONSTRAINT addresses_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.audit_logs
    ADD CONSTRAINT audit_logs_admin_id_fkey FOREIGN KEY (admin_id) REFERENCES public.profiles(id);

ALTER TABLE ONLY public.cash_collections
    ADD CONSTRAINT cash_collections_delivery_partner_id_fkey FOREIGN KEY (delivery_partner_id) REFERENCES public.profiles(id);

ALTER TABLE ONLY public.cash_collections
    ADD CONSTRAINT cash_collections_meal_id_fkey FOREIGN KEY (meal_id) REFERENCES public.meals_ledger(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.cash_collections
    ADD CONSTRAINT cash_collections_order_id_fkey FOREIGN KEY (order_id) REFERENCES public.orders(id);

ALTER TABLE ONLY public.cash_collections
    ADD CONSTRAINT cash_collections_vendor_id_fkey FOREIGN KEY (vendor_id) REFERENCES public.vendors(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.credit_approvals
    ADD CONSTRAINT credit_approvals_approved_by_fkey FOREIGN KEY (approved_by) REFERENCES public.profiles(id);

ALTER TABLE ONLY public.credit_approvals
    ADD CONSTRAINT credit_approvals_order_id_fkey FOREIGN KEY (order_id) REFERENCES public.orders(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.credit_approvals
    ADD CONSTRAINT credit_approvals_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.credit_transactions
    ADD CONSTRAINT credit_transactions_admin_id_fkey FOREIGN KEY (admin_id) REFERENCES auth.users(id);

ALTER TABLE ONLY public.credit_transactions
    ADD CONSTRAINT credit_transactions_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.duty_sessions
    ADD CONSTRAINT duty_sessions_delivery_partner_id_fkey FOREIGN KEY (delivery_partner_id) REFERENCES public.profiles(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.duty_sessions
    ADD CONSTRAINT duty_sessions_vendor_id_fkey FOREIGN KEY (vendor_id) REFERENCES public.vendors(id) ON DELETE SET NULL;

ALTER TABLE ONLY public.orders
    ADD CONSTRAINT fk_orders_assigned_zone_id FOREIGN KEY (assigned_zone_id) REFERENCES public.zones(id);

ALTER TABLE ONLY public.kitchen_hold_meals
    ADD CONSTRAINT kitchen_hold_meals_hold_id_fkey FOREIGN KEY (hold_id) REFERENCES public.kitchen_holds(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.kitchen_hold_meals
    ADD CONSTRAINT kitchen_hold_meals_meal_id_fkey FOREIGN KEY (meal_id) REFERENCES public.meals_ledger(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.kitchen_hold_meals
    ADD CONSTRAINT kitchen_hold_meals_subscription_id_fkey FOREIGN KEY (subscription_id) REFERENCES public.subscriptions(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.kitchen_hold_meals
    ADD CONSTRAINT kitchen_hold_meals_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.kitchen_holds
    ADD CONSTRAINT kitchen_holds_created_by_fkey FOREIGN KEY (created_by) REFERENCES public.profiles(id) ON DELETE SET NULL;

ALTER TABLE ONLY public.kitchen_holds
    ADD CONSTRAINT kitchen_holds_resumed_by_fkey FOREIGN KEY (resumed_by) REFERENCES public.profiles(id) ON DELETE SET NULL;

ALTER TABLE ONLY public.kitchen_holds
    ADD CONSTRAINT kitchen_holds_vendor_id_fkey FOREIGN KEY (vendor_id) REFERENCES public.vendors(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.meal_history
    ADD CONSTRAINT meal_history_actor_user_id_fkey FOREIGN KEY (actor_user_id) REFERENCES public.profiles(id);

ALTER TABLE ONLY public.meal_history
    ADD CONSTRAINT meal_history_meal_id_fkey FOREIGN KEY (meal_id) REFERENCES public.meals_ledger(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.meal_ratings
    ADD CONSTRAINT meal_ratings_meal_id_fkey FOREIGN KEY (meal_id) REFERENCES public.meals_ledger(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.meal_ratings
    ADD CONSTRAINT meal_ratings_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.meals_ledger
    ADD CONSTRAINT meals_ledger_address_id_fkey FOREIGN KEY (address_id) REFERENCES public.addresses(id);

ALTER TABLE ONLY public.meals_ledger
    ADD CONSTRAINT meals_ledger_delivery_partner_id_fkey FOREIGN KEY (delivery_partner_id) REFERENCES public.profiles(id);

ALTER TABLE ONLY public.meals_ledger
    ADD CONSTRAINT meals_ledger_order_id_fkey FOREIGN KEY (order_id) REFERENCES public.orders(id);

ALTER TABLE ONLY public.meals_ledger
    ADD CONSTRAINT meals_ledger_subscription_id_fkey FOREIGN KEY (subscription_id) REFERENCES public.subscriptions(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.meals_ledger
    ADD CONSTRAINT meals_ledger_updated_by_fkey FOREIGN KEY (updated_by) REFERENCES auth.users(id);

ALTER TABLE ONLY public.meals_ledger
    ADD CONSTRAINT meals_ledger_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id);

ALTER TABLE ONLY public.meals_ledger
    ADD CONSTRAINT meals_ledger_vendor_id_fkey FOREIGN KEY (vendor_id) REFERENCES public.vendors(id);

ALTER TABLE ONLY public.meals_ledger
    ADD CONSTRAINT meals_ledger_vendor_location_id_fkey FOREIGN KEY (vendor_location_id) REFERENCES public.vendor_locations(id) ON DELETE SET NULL;

ALTER TABLE ONLY public.monthly_credits
    ADD CONSTRAINT monthly_credits_plan_id_fkey FOREIGN KEY (plan_id) REFERENCES public.plans(id) ON DELETE SET NULL;

ALTER TABLE ONLY public.monthly_credits
    ADD CONSTRAINT monthly_credits_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.notifications
    ADD CONSTRAINT notifications_order_id_fkey FOREIGN KEY (order_id) REFERENCES public.orders(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.notifications
    ADD CONSTRAINT notifications_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.order_deliveries
    ADD CONSTRAINT order_deliveries_address_id_fkey FOREIGN KEY (address_id) REFERENCES public.addresses(id) ON DELETE SET NULL;

ALTER TABLE ONLY public.order_deliveries
    ADD CONSTRAINT order_deliveries_order_id_fkey FOREIGN KEY (order_id) REFERENCES public.orders(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.order_deliveries
    ADD CONSTRAINT order_deliveries_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.order_deliveries
    ADD CONSTRAINT order_deliveries_vendor_id_fkey FOREIGN KEY (vendor_id) REFERENCES public.vendors(id) ON DELETE SET NULL;

ALTER TABLE ONLY public.order_deliveries
    ADD CONSTRAINT order_deliveries_vendor_location_id_fkey FOREIGN KEY (vendor_location_id) REFERENCES public.vendor_locations(id) ON DELETE SET NULL;

ALTER TABLE ONLY public.order_status_logs
    ADD CONSTRAINT order_status_logs_changed_by_fkey FOREIGN KEY (changed_by) REFERENCES auth.users(id);

ALTER TABLE ONLY public.order_status_logs
    ADD CONSTRAINT order_status_logs_meal_ledger_id_fkey FOREIGN KEY (meal_ledger_id) REFERENCES public.meals_ledger(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.order_status_logs
    ADD CONSTRAINT order_status_logs_order_id_fkey FOREIGN KEY (order_id) REFERENCES public.orders(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.order_vendor_assignments
    ADD CONSTRAINT order_vendor_assignments_assigned_by_fkey FOREIGN KEY (assigned_by) REFERENCES auth.users(id) ON DELETE SET NULL;

ALTER TABLE ONLY public.order_vendor_assignments
    ADD CONSTRAINT order_vendor_assignments_assigned_by_profiles_fkey FOREIGN KEY (assigned_by) REFERENCES public.profiles(id) ON DELETE SET NULL;

ALTER TABLE ONLY public.order_vendor_assignments
    ADD CONSTRAINT order_vendor_assignments_new_rider_id_fkey FOREIGN KEY (new_rider_id) REFERENCES public.profiles(id) ON DELETE SET NULL;

ALTER TABLE ONLY public.order_vendor_assignments
    ADD CONSTRAINT order_vendor_assignments_new_vendor_id_fkey FOREIGN KEY (new_vendor_id) REFERENCES public.vendors(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.order_vendor_assignments
    ADD CONSTRAINT order_vendor_assignments_order_id_fkey FOREIGN KEY (order_id) REFERENCES public.orders(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.order_vendor_assignments
    ADD CONSTRAINT order_vendor_assignments_previous_rider_id_fkey FOREIGN KEY (previous_rider_id) REFERENCES public.profiles(id) ON DELETE SET NULL;

ALTER TABLE ONLY public.order_vendor_assignments
    ADD CONSTRAINT order_vendor_assignments_previous_vendor_id_fkey FOREIGN KEY (previous_vendor_id) REFERENCES public.vendors(id) ON DELETE SET NULL;

ALTER TABLE ONLY public.orders
    ADD CONSTRAINT orders_delivery_partner_id_fkey FOREIGN KEY (delivery_partner_id) REFERENCES public.profiles(id) ON DELETE SET NULL;

ALTER TABLE ONLY public.orders
    ADD CONSTRAINT orders_plan_id_fkey FOREIGN KEY (plan_id) REFERENCES public.plans(id);

ALTER TABLE ONLY public.orders
    ADD CONSTRAINT orders_updated_by_fkey FOREIGN KEY (updated_by) REFERENCES auth.users(id);

ALTER TABLE ONLY public.orders
    ADD CONSTRAINT orders_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id);

ALTER TABLE ONLY public.orders
    ADD CONSTRAINT orders_vendor_id_fkey FOREIGN KEY (vendor_id) REFERENCES public.vendors(id) ON DELETE SET NULL;

ALTER TABLE ONLY public.orders
    ADD CONSTRAINT orders_vendor_location_id_fkey FOREIGN KEY (vendor_location_id) REFERENCES public.vendor_locations(id) ON DELETE SET NULL;

ALTER TABLE ONLY public.payments
    ADD CONSTRAINT payments_order_id_fkey FOREIGN KEY (order_id) REFERENCES public.orders(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.payments
    ADD CONSTRAINT payments_reviewed_by_fkey FOREIGN KEY (reviewed_by) REFERENCES public.profiles(id) ON DELETE SET NULL;

ALTER TABLE ONLY public.payments
    ADD CONSTRAINT payments_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id);

ALTER TABLE ONLY public.payments
    ADD CONSTRAINT payments_vendor_id_fkey FOREIGN KEY (vendor_id) REFERENCES public.vendors(id) ON DELETE SET NULL;

ALTER TABLE ONLY public.plan_prices
    ADD CONSTRAINT plan_prices_plan_id_fkey FOREIGN KEY (plan_id) REFERENCES public.plans(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.plan_prices
    ADD CONSTRAINT plan_prices_zone_id_fkey FOREIGN KEY (zone_id) REFERENCES public.zones(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.profiles
    ADD CONSTRAINT profiles_id_fkey FOREIGN KEY (id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.referrals
    ADD CONSTRAINT referrals_referee_id_fkey FOREIGN KEY (referee_id) REFERENCES public.profiles(id);

ALTER TABLE ONLY public.referrals
    ADD CONSTRAINT referrals_referrer_id_fkey FOREIGN KEY (referrer_id) REFERENCES public.profiles(id);

ALTER TABLE ONLY public.subscriptions
    ADD CONSTRAINT subscriptions_order_id_fkey FOREIGN KEY (order_id) REFERENCES public.orders(id);

ALTER TABLE ONLY public.subscriptions
    ADD CONSTRAINT subscriptions_plan_id_fkey FOREIGN KEY (plan_id) REFERENCES public.plans(id);

ALTER TABLE ONLY public.subscriptions
    ADD CONSTRAINT subscriptions_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.support_tickets
    ADD CONSTRAINT support_tickets_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE SET NULL;

ALTER TABLE ONLY public.system_settings
    ADD CONSTRAINT system_settings_updated_by_fkey FOREIGN KEY (updated_by) REFERENCES public.profiles(id);

ALTER TABLE ONLY public.tiffin_handover_events
    ADD CONSTRAINT tiffin_handover_events_created_by_fkey FOREIGN KEY (created_by) REFERENCES public.profiles(id);

ALTER TABLE ONLY public.tiffin_handover_events
    ADD CONSTRAINT tiffin_handover_events_handover_id_fkey FOREIGN KEY (handover_id) REFERENCES public.tiffin_handovers(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.tiffin_handovers
    ADD CONSTRAINT tiffin_handovers_created_by_fkey FOREIGN KEY (created_by) REFERENCES public.profiles(id);

ALTER TABLE ONLY public.tiffin_handovers
    ADD CONSTRAINT tiffin_handovers_delivery_partner_id_fkey FOREIGN KEY (delivery_partner_id) REFERENCES public.profiles(id);

ALTER TABLE ONLY public.tiffin_handovers
    ADD CONSTRAINT tiffin_handovers_updated_by_fkey FOREIGN KEY (updated_by) REFERENCES public.profiles(id);

ALTER TABLE ONLY public.tiffin_handovers
    ADD CONSTRAINT tiffin_handovers_vendor_id_fkey FOREIGN KEY (vendor_id) REFERENCES public.vendors(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.user_credit_settings
    ADD CONSTRAINT user_credit_settings_enabled_by_fkey FOREIGN KEY (enabled_by) REFERENCES public.profiles(id);

ALTER TABLE ONLY public.user_credit_settings
    ADD CONSTRAINT user_credit_settings_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.user_credits
    ADD CONSTRAINT user_credits_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.user_monthly_pay_later_credits
    ADD CONSTRAINT user_monthly_pay_later_credits_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.vendor_images
    ADD CONSTRAINT vendor_images_vendor_id_fkey FOREIGN KEY (vendor_id) REFERENCES public.vendors(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.vendor_locations
    ADD CONSTRAINT vendor_locations_vendor_id_fkey FOREIGN KEY (vendor_id) REFERENCES public.vendors(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.vendor_locations
    ADD CONSTRAINT vendor_locations_zone_id_fkey FOREIGN KEY (zone_id) REFERENCES public.zones(id);

ALTER TABLE ONLY public.vendor_meals
    ADD CONSTRAINT vendor_meals_vendor_id_fkey FOREIGN KEY (vendor_id) REFERENCES public.vendors(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.vendor_payouts
    ADD CONSTRAINT vendor_payouts_created_by_fkey FOREIGN KEY (created_by) REFERENCES public.profiles(id);

ALTER TABLE ONLY public.vendor_payouts
    ADD CONSTRAINT vendor_payouts_vendor_id_fkey FOREIGN KEY (vendor_id) REFERENCES public.vendors(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.vendor_plans
    ADD CONSTRAINT vendor_plans_plan_id_fkey FOREIGN KEY (plan_id) REFERENCES public.plans(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.vendor_plans
    ADD CONSTRAINT vendor_plans_vendor_id_fkey FOREIGN KEY (vendor_id) REFERENCES public.vendors(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.vendor_prices
    ADD CONSTRAINT vendor_prices_plan_id_fkey FOREIGN KEY (plan_id) REFERENCES public.plans(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.vendor_prices
    ADD CONSTRAINT vendor_prices_vendor_id_fkey FOREIGN KEY (vendor_id) REFERENCES public.vendors(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.vendor_slots
    ADD CONSTRAINT vendor_slots_vendor_id_fkey FOREIGN KEY (vendor_id) REFERENCES public.vendors(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.vendors
    ADD CONSTRAINT vendors_profile_id_fkey FOREIGN KEY (profile_id) REFERENCES public.profiles(id) ON DELETE SET NULL;

ALTER TABLE ONLY public.wallet_transactions
    ADD CONSTRAINT wallet_transactions_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id);

ALTER TABLE ONLY public.zone_areas
    ADD CONSTRAINT zone_areas_zone_id_fkey FOREIGN KEY (zone_id) REFERENCES public.zones(id) ON DELETE CASCADE;

CREATE POLICY "Active meals are public" ON public.vendor_meals FOR SELECT USING (active);

CREATE POLICY "Admin panel" ON public.addresses TO authenticated USING (public.is_admin(auth.uid())) WITH CHECK (public.is_admin(auth.uid()));

CREATE POLICY "Admin panel" ON public.audit_logs FOR SELECT TO authenticated USING (public.is_admin(auth.uid()));

CREATE POLICY "Admin panel" ON public.cash_collections TO authenticated USING (public.is_admin(auth.uid())) WITH CHECK (public.is_admin(auth.uid()));

CREATE POLICY "Admin panel" ON public.coupons TO authenticated USING (public.is_admin(auth.uid())) WITH CHECK (public.is_admin(auth.uid()));

CREATE POLICY "Admin panel" ON public.duty_sessions TO authenticated USING (public.is_admin(auth.uid())) WITH CHECK (public.is_admin(auth.uid()));

CREATE POLICY "Admin panel" ON public.orders TO authenticated USING (public.is_admin(auth.uid())) WITH CHECK (public.is_admin(auth.uid()));

CREATE POLICY "Admin panel" ON public.referrals FOR SELECT TO authenticated USING (public.is_admin(auth.uid()));

CREATE POLICY "Admin panel" ON public.tiffin_handover_events TO authenticated USING (public.is_admin(auth.uid())) WITH CHECK (public.is_admin(auth.uid()));

CREATE POLICY "Admin panel" ON public.tiffin_handovers TO authenticated USING (public.is_admin(auth.uid())) WITH CHECK (public.is_admin(auth.uid()));

CREATE POLICY "Admin panel" ON public.wallet_transactions TO authenticated USING (public.is_admin(auth.uid())) WITH CHECK (public.is_admin(auth.uid()));

CREATE POLICY "Admins and owners manage" ON public.vendor_images TO authenticated USING ((public.is_admin(auth.uid()) OR (vendor_id = public.get_vendor_id(auth.uid())))) WITH CHECK ((public.is_admin(auth.uid()) OR (vendor_id = public.get_vendor_id(auth.uid()))));

CREATE POLICY "Admins and owners manage" ON public.vendor_meals TO authenticated USING ((public.is_admin(auth.uid()) OR (vendor_id = public.get_vendor_id(auth.uid())))) WITH CHECK ((public.is_admin(auth.uid()) OR (vendor_id = public.get_vendor_id(auth.uid()))));

CREATE POLICY "Admins and owners manage" ON public.vendor_slots TO authenticated USING ((public.is_admin(auth.uid()) OR (vendor_id = public.get_vendor_id(auth.uid())))) WITH CHECK ((public.is_admin(auth.uid()) OR (vendor_id = public.get_vendor_id(auth.uid()))));

CREATE POLICY "Admins and owners manage locations" ON public.vendor_locations TO authenticated USING ((public.is_admin(auth.uid()) OR (vendor_id = public.get_vendor_id(auth.uid())))) WITH CHECK ((public.is_admin(auth.uid()) OR (vendor_id = public.get_vendor_id(auth.uid()))));

CREATE POLICY "Admins can view all meal history" ON public.meal_history FOR SELECT USING (public.is_admin(auth.uid()));

CREATE POLICY "Admins can view all ratings" ON public.meal_ratings FOR SELECT USING (public.is_admin(auth.uid()));

CREATE POLICY "Admins can view assignment logs" ON public.order_vendor_assignments FOR SELECT TO authenticated USING (public.is_admin(auth.uid()));

CREATE POLICY "Admins have full access to profiles" ON public.profiles TO authenticated USING (public.is_admin(auth.uid()));

CREATE POLICY "Admins manage credit_approvals" ON public.credit_approvals USING (public.is_admin(auth.uid()));

CREATE POLICY "Admins manage credit_transactions" ON public.credit_transactions USING (public.is_admin(auth.uid()));

CREATE POLICY "Admins manage meal categories" ON public.meal_category_settings TO authenticated USING (public.is_admin(auth.uid()));

CREATE POLICY "Admins manage meals" ON public.meals_ledger TO authenticated USING (public.is_admin(auth.uid()));

CREATE POLICY "Admins manage monthly credits" ON public.monthly_credits TO authenticated USING (public.is_admin(auth.uid()));

CREATE POLICY "Admins manage payouts" ON public.vendor_payouts USING (public.is_admin(auth.uid()));

CREATE POLICY "Admins manage plan_prices" ON public.plan_prices USING (public.is_admin(auth.uid()));

CREATE POLICY "Admins manage plans" ON public.plans TO authenticated USING (public.is_admin(auth.uid()));

CREATE POLICY "Admins manage settings" ON public.system_settings TO authenticated USING (public.is_admin(auth.uid())) WITH CHECK (public.is_admin(auth.uid()));

CREATE POLICY "Admins manage subscriptions" ON public.subscriptions TO authenticated USING (public.is_admin(auth.uid()));

CREATE POLICY "Admins manage tickets" ON public.support_tickets TO authenticated USING (public.is_admin(auth.uid())) WITH CHECK (public.is_admin(auth.uid()));

CREATE POLICY "Admins manage user_credit_settings" ON public.user_credit_settings USING (public.is_admin(auth.uid()));

CREATE POLICY "Admins manage user_credits" ON public.user_credits USING (public.is_admin(auth.uid()));

CREATE POLICY "Admins manage user_monthly_pay_later_credits" ON public.user_monthly_pay_later_credits USING (public.is_admin(auth.uid()));

CREATE POLICY "Admins manage vendor plans" ON public.vendor_plans USING (public.is_admin(auth.uid()));

CREATE POLICY "Admins manage vendor_prices" ON public.vendor_prices USING (public.is_admin(auth.uid()));

CREATE POLICY "Admins manage vendors" ON public.vendors TO authenticated USING (public.is_admin(auth.uid())) WITH CHECK (public.is_admin(auth.uid()));

CREATE POLICY "Admins manage zone_areas" ON public.zone_areas USING (public.is_admin(auth.uid()));

CREATE POLICY "Admins manage zones" ON public.zones USING (public.is_admin(auth.uid()));

CREATE POLICY "Admins view all payments" ON public.payments TO authenticated USING (public.is_admin(auth.uid()));

CREATE POLICY "Admins write audit logs" ON public.audit_logs FOR INSERT TO authenticated WITH CHECK ((public.is_admin(auth.uid()) AND (admin_id = auth.uid())));

CREATE POLICY "Approved photos are public" ON public.vendor_images FOR SELECT USING (approved);

CREATE POLICY "Customers, riders and admins see deliveries" ON public.order_deliveries FOR SELECT TO authenticated USING (((user_id = auth.uid()) OR public.is_admin(auth.uid()) OR public._tifbox_sees_delivery(order_id, slot)));

CREATE POLICY "Delivery partners can view own collections" ON public.cash_collections FOR SELECT USING ((auth.uid() = delivery_partner_id));

CREATE POLICY "Delivery partners manage own sessions" ON public.duty_sessions USING ((delivery_partner_id = auth.uid()));

CREATE POLICY "Delivery partners view assigned meals" ON public.meals_ledger FOR SELECT USING ((auth.uid() = delivery_partner_id));

CREATE POLICY "Kitchens and admins read holds" ON public.kitchen_holds FOR SELECT TO authenticated USING ((public.is_admin(auth.uid()) OR (vendor_id = public.get_vendor_id(auth.uid()))));

CREATE POLICY "Kitchens manage own handovers" ON public.tiffin_handovers TO authenticated USING ((vendor_id = ANY (ARRAY[auth.uid(), public.get_vendor_id(auth.uid())]))) WITH CHECK ((vendor_id = ANY (ARRAY[auth.uid(), public.get_vendor_id(auth.uid())])));

CREATE POLICY "Kitchens see delivery partners" ON public.profiles FOR SELECT TO authenticated USING (((role = 'delivery'::public.user_role) AND public._tifbox_rider_for_me(id, vendor_mapping)));

CREATE POLICY "Kitchens see own deliveries" ON public.order_deliveries FOR SELECT TO authenticated USING ((vendor_id = public.get_vendor_id(auth.uid())));

CREATE POLICY "Kitchens see own meals" ON public.meals_ledger FOR SELECT TO authenticated USING ((vendor_id = public.get_vendor_id(auth.uid())));

CREATE POLICY "Kitchens see own orders" ON public.orders FOR SELECT TO authenticated USING (((vendor_id = public.get_vendor_id(auth.uid())) OR (id IN ( SELECT d.order_id
   FROM public.order_deliveries d
  WHERE (d.vendor_id = public.get_vendor_id(auth.uid()))))));

CREATE POLICY "Kitchens see own payouts" ON public.vendor_payouts FOR SELECT TO authenticated USING ((vendor_id = public.get_vendor_id(auth.uid())));

CREATE POLICY "Kitchens see own subscriptions" ON public.subscriptions FOR SELECT TO authenticated USING (((EXISTS ( SELECT 1
   FROM public.orders o
  WHERE ((o.id = subscriptions.order_id) AND (o.vendor_id = public.get_vendor_id(auth.uid()))))) OR (order_id IN ( SELECT d.order_id
   FROM public.order_deliveries d
  WHERE (d.vendor_id = public.get_vendor_id(auth.uid()))))));

CREATE POLICY "Kitchens see own vendor" ON public.vendors FOR SELECT TO authenticated USING ((profile_id = auth.uid()));

CREATE POLICY "Kitchens see payments for their orders" ON public.payments FOR SELECT TO authenticated USING ((vendor_id = public.get_vendor_id(auth.uid())));

CREATE POLICY "Kitchens update own vendor" ON public.vendors FOR UPDATE TO authenticated USING ((profile_id = auth.uid())) WITH CHECK ((profile_id = auth.uid()));

CREATE POLICY "Partners update own handovers" ON public.tiffin_handovers FOR UPDATE USING ((auth.uid() = delivery_partner_id));

CREATE POLICY "Partners view own handovers" ON public.tiffin_handovers FOR SELECT USING ((auth.uid() = delivery_partner_id));

CREATE POLICY "People mark own notifications read" ON public.notifications FOR UPDATE TO authenticated USING ((user_id = auth.uid())) WITH CHECK ((user_id = auth.uid()));

CREATE POLICY "People read own notifications" ON public.notifications FOR SELECT TO authenticated USING (((user_id = auth.uid()) OR public.is_admin(auth.uid())));

CREATE POLICY "People read their moved meals" ON public.kitchen_hold_meals FOR SELECT TO authenticated USING (((user_id = auth.uid()) OR public.is_admin(auth.uid()) OR (EXISTS ( SELECT 1
   FROM public.kitchen_holds h
  WHERE (h.id = kitchen_hold_meals.hold_id)))));

CREATE POLICY "People see kitchens on their orders" ON public.vendors FOR SELECT TO authenticated USING (public._tifbox_sees_kitchen(id));

CREATE POLICY "People see logs of their orders" ON public.order_status_logs FOR SELECT TO authenticated USING ((public.is_admin(auth.uid()) OR (EXISTS ( SELECT 1
   FROM public.orders o
  WHERE (o.id = order_status_logs.order_id)))));

CREATE POLICY "Plan prices viewable by everyone" ON public.plan_prices FOR SELECT USING (true);

CREATE POLICY "Plans are viewable by everyone" ON public.plans FOR SELECT USING (true);

CREATE POLICY "Public can view vendor plans" ON public.vendor_plans FOR SELECT USING (true);

CREATE POLICY "Public read meal categories" ON public.meal_category_settings FOR SELECT USING (true);

CREATE POLICY "Public read settings" ON public.system_settings FOR SELECT USING (true);

CREATE POLICY "Public view active vendor locations" ON public.vendor_locations FOR SELECT USING ((active = true));

CREATE POLICY "Public view active vendors" ON public.vendors FOR SELECT USING ((is_active = true));

CREATE POLICY "Riders see assigned orders" ON public.orders FOR SELECT TO authenticated USING (((delivery_partner_id = auth.uid()) OR (EXISTS ( SELECT 1
   FROM public.meals_ledger m
  WHERE ((m.order_id = orders.id) AND (m.delivery_partner_id = auth.uid()))))));

CREATE POLICY "Slots are public" ON public.vendor_slots FOR SELECT USING (true);

CREATE POLICY "Staff see delivery addresses" ON public.addresses FOR SELECT TO authenticated USING ((EXISTS ( SELECT 1
   FROM public.meals_ledger m
  WHERE ((m.address_id = addresses.id) AND ((m.delivery_partner_id = auth.uid()) OR (m.vendor_id = public.get_vendor_id(auth.uid())))))));

CREATE POLICY "Staff see the people they serve" ON public.profiles FOR SELECT TO authenticated USING (public._tifbox_serves(id));

CREATE POLICY "Users can view coupons" ON public.coupons FOR SELECT TO authenticated USING (true);

CREATE POLICY "Users can view own meal history" ON public.meal_history FOR SELECT USING ((actor_user_id = auth.uid()));

CREATE POLICY "Users can view own meals" ON public.meals_ledger FOR SELECT USING ((auth.uid() = user_id));

CREATE POLICY "Users manage own addresses" ON public.addresses USING ((auth.uid() = user_id));

CREATE POLICY "Users manage own meal_ratings" ON public.meal_ratings TO authenticated USING ((user_id = auth.uid())) WITH CHECK (((user_id = auth.uid()) AND (EXISTS ( SELECT 1
   FROM public.meals_ledger m
  WHERE ((m.id = meal_ratings.meal_id) AND (m.user_id = auth.uid()) AND ((public._tifbox_rank((m.status)::text) >= 5) AND (public._tifbox_rank((m.status)::text) <= 8)))))));

CREATE POLICY "Users update own profile" ON public.profiles FOR UPDATE USING ((auth.uid() = id));

CREATE POLICY "Users view own credit approvals" ON public.credit_approvals FOR SELECT USING ((auth.uid() = user_id));

CREATE POLICY "Users view own credit settings" ON public.user_credit_settings FOR SELECT USING ((auth.uid() = user_id));

CREATE POLICY "Users view own credits" ON public.user_credits FOR SELECT USING ((user_id = auth.uid()));

CREATE POLICY "Users view own monthly credits" ON public.monthly_credits FOR SELECT USING ((auth.uid() = user_id));

CREATE POLICY "Users view own monthly pay later credits" ON public.user_monthly_pay_later_credits FOR SELECT USING ((auth.uid() = user_id));

CREATE POLICY "Users view own orders" ON public.orders FOR SELECT USING ((auth.uid() = user_id));

CREATE POLICY "Users view own payments" ON public.payments FOR SELECT USING ((auth.uid() = user_id));

CREATE POLICY "Users view own profile" ON public.profiles FOR SELECT USING ((auth.uid() = id));

CREATE POLICY "Users view own referrals" ON public.referrals FOR SELECT USING (((auth.uid() = referrer_id) OR (auth.uid() = referee_id)));

CREATE POLICY "Users view own subscriptions" ON public.subscriptions FOR SELECT USING ((auth.uid() = user_id));

CREATE POLICY "Users view own transactions" ON public.credit_transactions FOR SELECT USING ((user_id = auth.uid()));

CREATE POLICY "Users view own wallet transactions" ON public.wallet_transactions FOR SELECT USING ((auth.uid() = user_id));

CREATE POLICY "Vendors can view ratings for their meals" ON public.meal_ratings FOR SELECT USING ((public.is_admin(auth.uid()) OR (EXISTS ( SELECT 1
   FROM public.meals_ledger ml
  WHERE ((ml.id = meal_ratings.meal_id) AND public.is_location_owner(auth.uid(), ml.vendor_location_id))))));

CREATE POLICY "Vendors view location orders" ON public.orders FOR SELECT USING ((public.is_admin(auth.uid()) OR public.is_location_owner(auth.uid(), vendor_location_id)));

CREATE POLICY "Zone areas viewable by everyone" ON public.zone_areas FOR SELECT USING (true);

CREATE POLICY "Zones viewable by everyone" ON public.zones FOR SELECT USING (true);

ALTER TABLE public.addresses ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.audit_logs ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.cash_collections ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.coupons ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.credit_approvals ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.credit_transactions ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.duty_sessions ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.kitchen_hold_meals ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.kitchen_holds ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.meal_category_settings ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.meal_history ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.meal_ratings ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.meals_ledger ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.monthly_credits ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.order_deliveries ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.order_status_logs ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.order_vendor_assignments ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.orders ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.payments ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.plan_prices ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.plans ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.referrals ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.subscriptions ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.support_tickets ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.system_settings ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.tiffin_handover_events ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.tiffin_handovers ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.user_credit_settings ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.user_credits ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.user_monthly_pay_later_credits ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.vendor_images ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.vendor_locations ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.vendor_meals ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.vendor_payouts ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.vendor_plans ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.vendor_prices ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.vendor_slots ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.vendors ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.wallet_transactions ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.zone_areas ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.zones ENABLE ROW LEVEL SECURITY;


REVOKE ALL ON FUNCTION public._tifbox_address_problem(p_details text, p_landmark text, p_locality text, p_city text, p_pincode text) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_address_problem(p_details text, p_landmark text, p_locality text, p_city text, p_pincode text) TO service_role;
GRANT ALL ON FUNCTION public._tifbox_address_problem(p_details text, p_landmark text, p_locality text, p_city text, p_pincode text) TO authenticated;

GRANT SELECT,MAINTAIN ON TABLE public.addresses TO anon;
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE public.addresses TO authenticated;
GRANT ALL ON TABLE public.addresses TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_address_text(a public.addresses) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_address_text(a public.addresses) TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_assign(p_order_id uuid, p_vendor_id uuid, p_rider uuid, p_note text, p_slot text) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_assign(p_order_id uuid, p_vendor_id uuid, p_rider uuid, p_note text, p_slot text) TO service_role;

GRANT ALL ON FUNCTION public._tifbox_cash_news() TO anon;
GRANT ALL ON FUNCTION public._tifbox_cash_news() TO authenticated;
GRANT ALL ON FUNCTION public._tifbox_cash_news() TO service_role;

GRANT ALL ON FUNCTION public._tifbox_check_address() TO anon;
GRANT ALL ON FUNCTION public._tifbox_check_address() TO authenticated;
GRANT ALL ON FUNCTION public._tifbox_check_address() TO service_role;

GRANT ALL ON FUNCTION public._tifbox_check_profile() TO anon;
GRANT ALL ON FUNCTION public._tifbox_check_profile() TO authenticated;
GRANT ALL ON FUNCTION public._tifbox_check_profile() TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_cost(p_vendor uuid, p_plan uuid, p_meal text, p_price numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_cost(p_vendor uuid, p_plan uuid, p_meal text, p_price numeric) TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_create_person(p_role public.user_role, p_name text, p_phone text, p_email text) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_create_person(p_role public.user_role, p_name text, p_phone text, p_email text) TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_cutoff(p_vendor uuid, p_slot text) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_cutoff(p_vendor uuid, p_slot text) TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_day_problem(p_vendor uuid, p_slot text, p_day date) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_day_problem(p_vendor uuid, p_slot text, p_day date) TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_days(a date, b date) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_days(a date, b date) TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_delivery_problem(p_vendor uuid, p_lat numeric, p_lng numeric, p_slot text, p_meal text, p_plan uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_delivery_problem(p_vendor uuid, p_lat numeric, p_lng numeric, p_slot text, p_meal text, p_plan uuid) TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_discount(p_code text, p_amount numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_discount(p_code text, p_amount numeric) TO service_role;

GRANT ALL ON FUNCTION public._tifbox_email_ok(p text) TO anon;
GRANT ALL ON FUNCTION public._tifbox_email_ok(p text) TO authenticated;
GRANT ALL ON FUNCTION public._tifbox_email_ok(p text) TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_end_unpaid() FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_end_unpaid() TO service_role;

GRANT ALL ON FUNCTION public._tifbox_guard_image() TO anon;
GRANT ALL ON FUNCTION public._tifbox_guard_image() TO authenticated;
GRANT ALL ON FUNCTION public._tifbox_guard_image() TO service_role;

GRANT ALL ON FUNCTION public._tifbox_guard_meal() TO anon;
GRANT ALL ON FUNCTION public._tifbox_guard_meal() TO authenticated;
GRANT ALL ON FUNCTION public._tifbox_guard_meal() TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_guard_order() FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_guard_order() TO service_role;

GRANT ALL ON FUNCTION public._tifbox_guard_rating() TO anon;
GRANT ALL ON FUNCTION public._tifbox_guard_rating() TO authenticated;
GRANT ALL ON FUNCTION public._tifbox_guard_rating() TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_guard_subscription() FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_guard_subscription() TO service_role;

GRANT ALL ON FUNCTION public._tifbox_guard_vendor() TO anon;
GRANT ALL ON FUNCTION public._tifbox_guard_vendor() TO authenticated;
GRANT ALL ON FUNCTION public._tifbox_guard_vendor() TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_hold_days(p_subscription uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_hold_days(p_subscription uuid) TO service_role;

GRANT ALL ON TABLE public.kitchen_holds TO service_role;
GRANT SELECT ON TABLE public.kitchen_holds TO authenticated;

REVOKE ALL ON FUNCTION public._tifbox_hold_end(h public.kitchen_holds) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_hold_end(h public.kitchen_holds) TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_hold_for(p_vendor uuid, p_subscription uuid, p_day date, p_slot text) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_hold_for(p_vendor uuid, p_subscription uuid, p_day date, p_slot text) TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_hold_kitchen(p_vendor uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_hold_kitchen(p_vendor uuid) TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_hold_meal(p_hold uuid, p_meal uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_hold_meal(p_hold uuid, p_meal uuid) TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_hold_sync(p_subscription uuid, p_days_before integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_hold_sync(p_subscription uuid, p_days_before integer) TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_inner_admin_grant_and_schedule_credit(target_user_id uuid, plan_id uuid, meals_qty integer, start_date date, target_slot text, admin_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_inner_admin_grant_and_schedule_credit(target_user_id uuid, plan_id uuid, meals_qty integer, start_date date, target_slot text, admin_note text) TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_inner_admin_settle_credit(target_user_id uuid, settle_amount numeric, payment_mode text, admin_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_inner_admin_settle_credit(target_user_id uuid, settle_amount numeric, payment_mode text, admin_note text) TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_inner_allocate_user_monthly_credits(p_user_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_inner_allocate_user_monthly_credits(p_user_id uuid) TO service_role;

GRANT ALL ON FUNCTION public._tifbox_kitchen_rating() TO anon;
GRANT ALL ON FUNCTION public._tifbox_kitchen_rating() TO authenticated;
GRANT ALL ON FUNCTION public._tifbox_kitchen_rating() TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_log(p_action text, p_entity text, p_id uuid, p_details jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_log(p_action text, p_entity text, p_id uuid, p_details jsonb) TO service_role;

GRANT ALL ON FUNCTION public._tifbox_meal_news() TO anon;
GRANT ALL ON FUNCTION public._tifbox_meal_news() TO authenticated;
GRANT ALL ON FUNCTION public._tifbox_meal_news() TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_meal_on_hold_day() FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_meal_on_hold_day() TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_meal_types(p_vendor uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_meal_types(p_vendor uuid) TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_meal_word(p_slot text) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_meal_word(p_slot text) TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_move_phone(p_id uuid, p_role public.user_role, p_phone10 text) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_move_phone(p_id uuid, p_role public.user_role, p_phone10 text) TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_my_kitchen() FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_my_kitchen() TO service_role;

GRANT ALL ON FUNCTION public._tifbox_name(p text) TO anon;
GRANT ALL ON FUNCTION public._tifbox_name(p text) TO authenticated;
GRANT ALL ON FUNCTION public._tifbox_name(p text) TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_new_kitchen_holidays() FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_new_kitchen_holidays() TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_next_day(p_vendor uuid, p_slot text, p_from date) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_next_day(p_vendor uuid, p_slot text, p_from date) TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_notify(p_user uuid, p_kind text, p_title text, p_body text, p_order uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_notify(p_user uuid, p_kind text, p_title text, p_body text, p_order uuid) TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_one_meal_per_type() FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_one_meal_per_type() TO service_role;

GRANT ALL ON FUNCTION public._tifbox_order_ended() TO anon;
GRANT ALL ON FUNCTION public._tifbox_order_ended() TO authenticated;
GRANT ALL ON FUNCTION public._tifbox_order_ended() TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_order_head(p_order uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_order_head(p_order uuid) TO service_role;

GRANT ALL ON FUNCTION public._tifbox_order_needs_name() TO anon;
GRANT ALL ON FUNCTION public._tifbox_order_needs_name() TO authenticated;
GRANT ALL ON FUNCTION public._tifbox_order_needs_name() TO service_role;

GRANT ALL ON FUNCTION public._tifbox_order_news() TO anon;
GRANT ALL ON FUNCTION public._tifbox_order_news() TO authenticated;
GRANT ALL ON FUNCTION public._tifbox_order_news() TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_order_on_hold_day() FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_order_on_hold_day() TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_outlet(p_vendor_id uuid, p_lat numeric, p_lng numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_outlet(p_vendor_id uuid, p_lat numeric, p_lng numeric) TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_own_rider(p_rider uuid, p_kitchen uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_own_rider(p_rider uuid, p_kitchen uuid) TO service_role;

GRANT SELECT,MAINTAIN ON TABLE public.orders TO anon;
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE public.orders TO authenticated;
GRANT ALL ON TABLE public.orders TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_pay_until(o public.orders) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_pay_until(o public.orders) TO service_role;

GRANT ALL ON FUNCTION public._tifbox_phone(p text) TO anon;
GRANT ALL ON FUNCTION public._tifbox_phone(p text) TO authenticated;
GRANT ALL ON FUNCTION public._tifbox_phone(p text) TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_phone_taken(p_phone10 text) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_phone_taken(p_phone10 text) TO service_role;
GRANT ALL ON FUNCTION public._tifbox_phone_taken(p_phone10 text) TO authenticated;

GRANT ALL ON FUNCTION public._tifbox_rank(p_status text) TO anon;
GRANT ALL ON FUNCTION public._tifbox_rank(p_status text) TO authenticated;
GRANT ALL ON FUNCTION public._tifbox_rank(p_status text) TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_rate_kitchen(p_vendor uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_rate_kitchen(p_vendor uuid) TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_rider_for_me(p_rider uuid, p_mapping jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_rider_for_me(p_rider uuid, p_mapping jsonb) TO service_role;
GRANT ALL ON FUNCTION public._tifbox_rider_for_me(p_rider uuid, p_mapping jsonb) TO authenticated;

REVOKE ALL ON FUNCTION public._tifbox_schedule(p_start date, p_slots text[], p_vendors uuid[], p_meals integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_schedule(p_start date, p_slots text[], p_vendors uuid[], p_meals integer) TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_sees_delivery(p_order uuid, p_slot text) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_sees_delivery(p_order uuid, p_slot text) TO service_role;
GRANT ALL ON FUNCTION public._tifbox_sees_delivery(p_order uuid, p_slot text) TO authenticated;

REVOKE ALL ON FUNCTION public._tifbox_sees_kitchen(p_vendor uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_sees_kitchen(p_vendor uuid) TO authenticated;
GRANT ALL ON FUNCTION public._tifbox_sees_kitchen(p_vendor uuid) TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_serves(p_customer uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_serves(p_customer uuid) TO service_role;
GRANT ALL ON FUNCTION public._tifbox_serves(p_customer uuid) TO authenticated;

REVOKE ALL ON FUNCTION public._tifbox_setting(p_key text, p_default text) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_setting(p_key text, p_default text) TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_sign_in_phone() FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_sign_in_phone() TO service_role;
GRANT ALL ON FUNCTION public._tifbox_sign_in_phone() TO authenticated;

REVOKE ALL ON FUNCTION public._tifbox_slot(p_name text) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_slot(p_name text) TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_split(p_order uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_split(p_order uuid) TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_staff_ok() FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_staff_ok() TO service_role;
GRANT ALL ON FUNCTION public._tifbox_staff_ok() TO authenticated;

REVOKE ALL ON FUNCTION public._tifbox_today() FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_today() TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_upi_on(p_vendor uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_upi_on(p_vendor uuid) TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_vendor_slots(p_vendor_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_vendor_slots(p_vendor_id uuid) TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_weekdays(p_vendor uuid, p_slot text) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_weekdays(p_vendor uuid, p_slot text) TO service_role;

REVOKE ALL ON FUNCTION public._tifbox_zone(p_outlet_id uuid, p_address text) FROM PUBLIC;
GRANT ALL ON FUNCTION public._tifbox_zone(p_outlet_id uuid, p_address text) TO service_role;

REVOKE ALL ON FUNCTION public.admin_add_customer(p_name text, p_phone text, p_email text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_add_customer(p_name text, p_phone text, p_email text) TO service_role;
GRANT ALL ON FUNCTION public.admin_add_customer(p_name text, p_phone text, p_email text) TO authenticated;

REVOKE ALL ON FUNCTION public.admin_add_holiday(p_id uuid, p_start date, p_end date, p_slots text[], p_reason text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_add_holiday(p_id uuid, p_start date, p_end date, p_slots text[], p_reason text) TO service_role;
GRANT ALL ON FUNCTION public.admin_add_holiday(p_id uuid, p_start date, p_end date, p_slots text[], p_reason text) TO authenticated;

REVOKE ALL ON FUNCTION public.admin_adjust_monthly_credits(target_credit_id uuid, adjustment integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_adjust_monthly_credits(target_credit_id uuid, adjustment integer) TO authenticated;
GRANT ALL ON FUNCTION public.admin_adjust_monthly_credits(target_credit_id uuid, adjustment integer) TO service_role;

REVOKE ALL ON FUNCTION public.admin_adjust_wallet(p_user_id uuid, p_amount numeric, p_type text, p_reason text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_adjust_wallet(p_user_id uuid, p_amount numeric, p_type text, p_reason text) TO service_role;
GRANT ALL ON FUNCTION public.admin_adjust_wallet(p_user_id uuid, p_amount numeric, p_type text, p_reason text) TO authenticated;

REVOKE ALL ON FUNCTION public.admin_assign_meal(p_meal_id uuid, p_rider uuid, p_vendor_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_assign_meal(p_meal_id uuid, p_rider uuid, p_vendor_id uuid) TO service_role;
GRANT ALL ON FUNCTION public.admin_assign_meal(p_meal_id uuid, p_rider uuid, p_vendor_id uuid) TO authenticated;

REVOKE ALL ON FUNCTION public.admin_block_user(target_user_id uuid, reason text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_block_user(target_user_id uuid, reason text) TO authenticated;
GRANT ALL ON FUNCTION public.admin_block_user(target_user_id uuid, reason text) TO service_role;

REVOKE ALL ON FUNCTION public.admin_cancel_order(p_order_id uuid, p_reason text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_cancel_order(p_order_id uuid, p_reason text) TO service_role;
GRANT ALL ON FUNCTION public.admin_cancel_order(p_order_id uuid, p_reason text) TO authenticated;

REVOKE ALL ON FUNCTION public.admin_change_address(p_order_id uuid, p_address_id uuid, p_slot text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_change_address(p_order_id uuid, p_address_id uuid, p_slot text) TO service_role;
GRANT ALL ON FUNCTION public.admin_change_address(p_order_id uuid, p_address_id uuid, p_slot text) TO authenticated;

REVOKE ALL ON FUNCTION public.admin_close_account(p_user_id uuid, p_reason text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_close_account(p_user_id uuid, p_reason text) TO service_role;
GRANT ALL ON FUNCTION public.admin_close_account(p_user_id uuid, p_reason text) TO authenticated;

REVOKE ALL ON FUNCTION public.admin_cover_rider(p_day date, p_from uuid, p_to uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_cover_rider(p_day date, p_from uuid, p_to uuid) TO service_role;
GRANT ALL ON FUNCTION public.admin_cover_rider(p_day date, p_from uuid, p_to uuid) TO authenticated;

REVOKE ALL ON FUNCTION public.admin_create_user(new_email text, new_password text, new_name text, new_role text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_create_user(new_email text, new_password text, new_name text, new_role text) TO authenticated;
GRANT ALL ON FUNCTION public.admin_create_user(new_email text, new_password text, new_name text, new_role text) TO service_role;

REVOKE ALL ON FUNCTION public.admin_create_vendor(new_email text, new_password text, new_name text, business_name text, phone text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_create_vendor(new_email text, new_password text, new_name text, business_name text, phone text) TO service_role;
GRANT ALL ON FUNCTION public.admin_create_vendor(new_email text, new_password text, new_name text, business_name text, phone text) TO authenticated;

REVOKE ALL ON FUNCTION public.admin_create_vendor(v_name text, v_contact_name text, v_phone text, v_email text, v_password text, v_business_type text, v_gst_no text, v_negotiated_price numeric, v_details jsonb, v_location_data jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_create_vendor(v_name text, v_contact_name text, v_phone text, v_email text, v_password text, v_business_type text, v_gst_no text, v_negotiated_price numeric, v_details jsonb, v_location_data jsonb) TO service_role;
GRANT ALL ON FUNCTION public.admin_create_vendor(v_name text, v_contact_name text, v_phone text, v_email text, v_password text, v_business_type text, v_gst_no text, v_negotiated_price numeric, v_details jsonb, v_location_data jsonb) TO authenticated;

REVOKE ALL ON FUNCTION public.admin_end_holiday(p_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_end_holiday(p_id uuid) TO service_role;
GRANT ALL ON FUNCTION public.admin_end_holiday(p_id uuid) TO authenticated;

REVOKE ALL ON FUNCTION public.admin_give_meals(p_user_id uuid, p_plan_id uuid, p_count integer, p_from date, p_slot text, p_vendor_id uuid, p_rider uuid, p_reason text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_give_meals(p_user_id uuid, p_plan_id uuid, p_count integer, p_from date, p_slot text, p_vendor_id uuid, p_rider uuid, p_reason text) TO service_role;
GRANT ALL ON FUNCTION public.admin_give_meals(p_user_id uuid, p_plan_id uuid, p_count integer, p_from date, p_slot text, p_vendor_id uuid, p_rider uuid, p_reason text) TO authenticated;

REVOKE ALL ON FUNCTION public.admin_grant_and_schedule_credit(target_user_id uuid, plan_id uuid, meals_qty integer, start_date date, target_slot text, admin_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_grant_and_schedule_credit(target_user_id uuid, plan_id uuid, meals_qty integer, start_date date, target_slot text, admin_note text) TO authenticated;
GRANT ALL ON FUNCTION public.admin_grant_and_schedule_credit(target_user_id uuid, plan_id uuid, meals_qty integer, start_date date, target_slot text, admin_note text) TO service_role;

REVOKE ALL ON FUNCTION public.admin_handle_credit_request(p_order_id uuid, p_status public.credit_request_status, p_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_handle_credit_request(p_order_id uuid, p_status public.credit_request_status, p_note text) TO authenticated;
GRANT ALL ON FUNCTION public.admin_handle_credit_request(p_order_id uuid, p_status public.credit_request_status, p_note text) TO service_role;

REVOKE ALL ON FUNCTION public.admin_hide_review(p_review_id uuid, p_hidden boolean, p_reason text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_hide_review(p_review_id uuid, p_hidden boolean, p_reason text) TO service_role;
GRANT ALL ON FUNCTION public.admin_hide_review(p_review_id uuid, p_hidden boolean, p_reason text) TO authenticated;

REVOKE ALL ON FUNCTION public.admin_holidays() FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_holidays() TO service_role;
GRANT ALL ON FUNCTION public.admin_holidays() TO authenticated;

REVOKE ALL ON FUNCTION public.admin_message_customer(p_user_id uuid, p_title text, p_body text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_message_customer(p_user_id uuid, p_title text, p_body text) TO service_role;
GRANT ALL ON FUNCTION public.admin_message_customer(p_user_id uuid, p_title text, p_body text) TO authenticated;

REVOKE ALL ON FUNCTION public.admin_order_money(p_order_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_order_money(p_order_id uuid) TO service_role;
GRANT ALL ON FUNCTION public.admin_order_money(p_order_id uuid) TO authenticated;

REVOKE ALL ON FUNCTION public.admin_override_order_assignment(p_order_id uuid, p_vendor_id uuid, p_delivery_partner_id uuid, p_note text, p_slot text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_override_order_assignment(p_order_id uuid, p_vendor_id uuid, p_delivery_partner_id uuid, p_note text, p_slot text) TO service_role;
GRANT ALL ON FUNCTION public.admin_override_order_assignment(p_order_id uuid, p_vendor_id uuid, p_delivery_partner_id uuid, p_note text, p_slot text) TO authenticated;

REVOKE ALL ON FUNCTION public.admin_plan_meals(p_subscription_id uuid, p_from date, p_count integer, p_slots text[], p_extra boolean, p_reason text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_plan_meals(p_subscription_id uuid, p_from date, p_count integer, p_slots text[], p_extra boolean, p_reason text) TO service_role;
GRANT ALL ON FUNCTION public.admin_plan_meals(p_subscription_id uuid, p_from date, p_count integer, p_slots text[], p_extra boolean, p_reason text) TO authenticated;

REVOKE ALL ON FUNCTION public.admin_record_refund(p_order_id uuid, p_amount numeric, p_method text, p_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_record_refund(p_order_id uuid, p_amount numeric, p_method text, p_note text) TO service_role;
GRANT ALL ON FUNCTION public.admin_record_refund(p_order_id uuid, p_amount numeric, p_method text, p_note text) TO authenticated;

REVOKE ALL ON FUNCTION public.admin_reset_password(target_user_id uuid, new_password text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_reset_password(target_user_id uuid, new_password text) TO authenticated;
GRANT ALL ON FUNCTION public.admin_reset_password(target_user_id uuid, new_password text) TO service_role;

REVOKE ALL ON FUNCTION public.admin_send_notification(p_title text, p_body text, p_audience text, p_kind text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_send_notification(p_title text, p_body text, p_audience text, p_kind text) TO service_role;
GRANT ALL ON FUNCTION public.admin_send_notification(p_title text, p_body text, p_audience text, p_kind text) TO authenticated;

REVOKE ALL ON FUNCTION public.admin_set_sign_in_phone(p_user_id uuid, p_phone text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_set_sign_in_phone(p_user_id uuid, p_phone text) TO service_role;
GRANT ALL ON FUNCTION public.admin_set_sign_in_phone(p_user_id uuid, p_phone text) TO authenticated;

REVOKE ALL ON FUNCTION public.admin_settle_credit(target_user_id uuid, settle_amount numeric, payment_mode text, admin_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_settle_credit(target_user_id uuid, settle_amount numeric, payment_mode text, admin_note text) TO authenticated;
GRANT ALL ON FUNCTION public.admin_settle_credit(target_user_id uuid, settle_amount numeric, payment_mode text, admin_note text) TO service_role;

REVOKE ALL ON FUNCTION public.admin_settle_pay_later_order(p_order_id uuid, p_paid_amount numeric, p_payment_mode text, p_reference text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_settle_pay_later_order(p_order_id uuid, p_paid_amount numeric, p_payment_mode text, p_reference text) TO authenticated;
GRANT ALL ON FUNCTION public.admin_settle_pay_later_order(p_order_id uuid, p_paid_amount numeric, p_payment_mode text, p_reference text) TO service_role;

REVOKE ALL ON FUNCTION public.admin_unblock_user(target_user_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_unblock_user(target_user_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.admin_unblock_user(target_user_id uuid) TO service_role;

REVOKE ALL ON FUNCTION public.admin_vendor_private() FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_vendor_private() TO authenticated;
GRANT ALL ON FUNCTION public.admin_vendor_private() TO service_role;

REVOKE ALL ON FUNCTION public.allocate_user_monthly_credits(p_user_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.allocate_user_monthly_credits(p_user_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.allocate_user_monthly_credits(p_user_id uuid) TO service_role;

REVOKE ALL ON FUNCTION public.bulk_toggle_meal_hold_idempotent(p_user_id uuid, p_delivery_date date, p_slots text[], p_action_type text, p_action_id uuid, p_actor_id uuid, p_extras jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public.bulk_toggle_meal_hold_idempotent(p_user_id uuid, p_delivery_date date, p_slots text[], p_action_type text, p_action_id uuid, p_actor_id uuid, p_extras jsonb) TO authenticated;
GRANT ALL ON FUNCTION public.bulk_toggle_meal_hold_idempotent(p_user_id uuid, p_delivery_date date, p_slots text[], p_action_type text, p_action_id uuid, p_actor_id uuid, p_extras jsonb) TO service_role;

GRANT ALL ON FUNCTION public.calculate_distance(lat1 numeric, lng1 numeric, lat2 numeric, lng2 numeric) TO anon;
GRANT ALL ON FUNCTION public.calculate_distance(lat1 numeric, lng1 numeric, lat2 numeric, lng2 numeric) TO authenticated;
GRANT ALL ON FUNCTION public.calculate_distance(lat1 numeric, lng1 numeric, lat2 numeric, lng2 numeric) TO service_role;

REVOKE ALL ON FUNCTION public.confirm_handover_receipt(p_handover_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.confirm_handover_receipt(p_handover_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.confirm_handover_receipt(p_handover_id uuid) TO service_role;

REVOKE ALL ON FUNCTION public.confirm_handover_return(p_handover_id uuid, p_return_count integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.confirm_handover_return(p_handover_id uuid, p_return_count integer) TO authenticated;
GRANT ALL ON FUNCTION public.confirm_handover_return(p_handover_id uuid, p_return_count integer) TO service_role;

REVOKE ALL ON FUNCTION public.customer_booking_rules(p_vendor_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.customer_booking_rules(p_vendor_id uuid) TO service_role;
GRANT ALL ON FUNCTION public.customer_booking_rules(p_vendor_id uuid) TO authenticated;

REVOKE ALL ON FUNCTION public.customer_check_coupon(p_code text, p_amount numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.customer_check_coupon(p_code text, p_amount numeric) TO service_role;
GRANT ALL ON FUNCTION public.customer_check_coupon(p_code text, p_amount numeric) TO authenticated;

REVOKE ALL ON FUNCTION public.customer_create_cod_order(p_request_id uuid, p_vendor_id uuid, p_plan_id uuid, p_meal_type text, p_slots text[], p_start_date date, p_address_id uuid, p_expected_total numeric, p_second jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public.customer_create_cod_order(p_request_id uuid, p_vendor_id uuid, p_plan_id uuid, p_meal_type text, p_slots text[], p_start_date date, p_address_id uuid, p_expected_total numeric, p_second jsonb) TO service_role;
GRANT ALL ON FUNCTION public.customer_create_cod_order(p_request_id uuid, p_vendor_id uuid, p_plan_id uuid, p_meal_type text, p_slots text[], p_start_date date, p_address_id uuid, p_expected_total numeric, p_second jsonb) TO authenticated;

REVOKE ALL ON FUNCTION public.customer_delivery_kitchens(p_address_id uuid, p_slot text, p_meal_type text, p_plan_id uuid, p_start_date date) FROM PUBLIC;
GRANT ALL ON FUNCTION public.customer_delivery_kitchens(p_address_id uuid, p_slot text, p_meal_type text, p_plan_id uuid, p_start_date date) TO service_role;
GRANT ALL ON FUNCTION public.customer_delivery_kitchens(p_address_id uuid, p_slot text, p_meal_type text, p_plan_id uuid, p_start_date date) TO authenticated;

REVOKE ALL ON FUNCTION public.customer_kitchen_closed(p_vendor_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.customer_kitchen_closed(p_vendor_id uuid) TO service_role;
GRANT ALL ON FUNCTION public.customer_kitchen_closed(p_vendor_id uuid) TO authenticated;

REVOKE ALL ON FUNCTION public.customer_meal_categories(p_vendor_id uuid, p_lat numeric, p_lng numeric, p_address text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.customer_meal_categories(p_vendor_id uuid, p_lat numeric, p_lng numeric, p_address text) TO authenticated;
GRANT ALL ON FUNCTION public.customer_meal_categories(p_vendor_id uuid, p_lat numeric, p_lng numeric, p_address text) TO service_role;

REVOKE ALL ON FUNCTION public.customer_pay_cash_instead(p_order_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.customer_pay_cash_instead(p_order_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.customer_pay_cash_instead(p_order_id uuid) TO service_role;

REVOKE ALL ON FUNCTION public.customer_payment(p_order_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.customer_payment(p_order_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.customer_payment(p_order_id uuid) TO service_role;

REVOKE ALL ON FUNCTION public.customer_place_order(p_request_id uuid, p_vendor_id uuid, p_plan_id uuid, p_meal_type text, p_slots text[], p_start_date date, p_address_id uuid, p_plan_price numeric, p_expected_total numeric, p_coupon text, p_use_wallet boolean, p_second jsonb, p_pay_by text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.customer_place_order(p_request_id uuid, p_vendor_id uuid, p_plan_id uuid, p_meal_type text, p_slots text[], p_start_date date, p_address_id uuid, p_plan_price numeric, p_expected_total numeric, p_coupon text, p_use_wallet boolean, p_second jsonb, p_pay_by text) TO authenticated;
GRANT ALL ON FUNCTION public.customer_place_order(p_request_id uuid, p_vendor_id uuid, p_plan_id uuid, p_meal_type text, p_slots text[], p_start_date date, p_address_id uuid, p_plan_price numeric, p_expected_total numeric, p_coupon text, p_use_wallet boolean, p_second jsonb, p_pay_by text) TO service_role;

REVOKE ALL ON FUNCTION public.customer_plan_quotes(p_vendor_id uuid, p_meal_type text, p_lat numeric, p_lng numeric, p_address text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.customer_plan_quotes(p_vendor_id uuid, p_meal_type text, p_lat numeric, p_lng numeric, p_address text) TO authenticated;
GRANT ALL ON FUNCTION public.customer_plan_quotes(p_vendor_id uuid, p_meal_type text, p_lat numeric, p_lng numeric, p_address text) TO service_role;

REVOKE ALL ON FUNCTION public.customer_submit_payment(p_order_id uuid, p_reference text, p_proof_path text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.customer_submit_payment(p_order_id uuid, p_reference text, p_proof_path text) TO authenticated;
GRANT ALL ON FUNCTION public.customer_submit_payment(p_order_id uuid, p_reference text, p_proof_path text) TO service_role;

GRANT ALL ON FUNCTION public.deduct_monthly_credit() TO anon;
GRANT ALL ON FUNCTION public.deduct_monthly_credit() TO authenticated;
GRANT ALL ON FUNCTION public.deduct_monthly_credit() TO service_role;

GRANT ALL ON FUNCTION public.deduct_subscription_meal_balance() TO anon;
GRANT ALL ON FUNCTION public.deduct_subscription_meal_balance() TO authenticated;
GRANT ALL ON FUNCTION public.deduct_subscription_meal_balance() TO service_role;

REVOKE ALL ON FUNCTION public.finish_phone_sign_in() FROM PUBLIC;
GRANT ALL ON FUNCTION public.finish_phone_sign_in() TO service_role;
GRANT ALL ON FUNCTION public.finish_phone_sign_in() TO authenticated;

GRANT ALL ON FUNCTION public.get_vendor_id(uid uuid) TO anon;
GRANT ALL ON FUNCTION public.get_vendor_id(uid uuid) TO authenticated;
GRANT ALL ON FUNCTION public.get_vendor_id(uid uuid) TO service_role;

GRANT ALL ON FUNCTION public.handle_new_user() TO anon;
GRANT ALL ON FUNCTION public.handle_new_user() TO authenticated;
GRANT ALL ON FUNCTION public.handle_new_user() TO service_role;

GRANT ALL ON FUNCTION public.is_admin(uid uuid) TO anon;
GRANT ALL ON FUNCTION public.is_admin(uid uuid) TO authenticated;
GRANT ALL ON FUNCTION public.is_admin(uid uuid) TO service_role;

GRANT ALL ON FUNCTION public.is_location_owner(uid uuid, loc_id uuid) TO anon;
GRANT ALL ON FUNCTION public.is_location_owner(uid uuid, loc_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.is_location_owner(uid uuid, loc_id uuid) TO service_role;

REVOKE ALL ON FUNCTION public.kitchen_add_customer(p_name text, p_phone text, p_address jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public.kitchen_add_customer(p_name text, p_phone text, p_address jsonb) TO service_role;
GRANT ALL ON FUNCTION public.kitchen_add_customer(p_name text, p_phone text, p_address jsonb) TO authenticated;

REVOKE ALL ON FUNCTION public.kitchen_customers() FROM PUBLIC;
GRANT ALL ON FUNCTION public.kitchen_customers() TO service_role;
GRANT ALL ON FUNCTION public.kitchen_customers() TO authenticated;

REVOKE ALL ON FUNCTION public.kitchen_hold_list(p_vendor_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.kitchen_hold_list(p_vendor_id uuid) TO service_role;
GRANT ALL ON FUNCTION public.kitchen_hold_list(p_vendor_id uuid) TO authenticated;

REVOKE ALL ON FUNCTION public.kitchen_place_hold(p_id uuid, p_start date, p_end date, p_slots text[], p_subscriptions uuid[], p_reason text, p_vendor_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.kitchen_place_hold(p_id uuid, p_start date, p_end date, p_slots text[], p_subscriptions uuid[], p_reason text, p_vendor_id uuid) TO service_role;
GRANT ALL ON FUNCTION public.kitchen_place_hold(p_id uuid, p_start date, p_end date, p_slots text[], p_subscriptions uuid[], p_reason text, p_vendor_id uuid) TO authenticated;

REVOKE ALL ON FUNCTION public.kitchen_resume_hold(p_id uuid, p_from date) FROM PUBLIC;
GRANT ALL ON FUNCTION public.kitchen_resume_hold(p_id uuid, p_from date) TO service_role;
GRANT ALL ON FUNCTION public.kitchen_resume_hold(p_id uuid, p_from date) TO authenticated;

REVOKE ALL ON FUNCTION public.kitchen_review_payment(p_payment_id uuid, p_received boolean, p_reason text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.kitchen_review_payment(p_payment_id uuid, p_received boolean, p_reason text) TO authenticated;
GRANT ALL ON FUNCTION public.kitchen_review_payment(p_payment_id uuid, p_received boolean, p_reason text) TO service_role;

REVOKE ALL ON FUNCTION public.kitchen_reviews(p_vendor_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.kitchen_reviews(p_vendor_id uuid) TO service_role;
GRANT ALL ON FUNCTION public.kitchen_reviews(p_vendor_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.kitchen_reviews(p_vendor_id uuid) TO anon;

REVOKE ALL ON FUNCTION public.kitchen_save_rider(p_id uuid, p_name text, p_phone text, p_vehicle text, p_licence text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.kitchen_save_rider(p_id uuid, p_name text, p_phone text, p_vehicle text, p_licence text) TO service_role;
GRANT ALL ON FUNCTION public.kitchen_save_rider(p_id uuid, p_name text, p_phone text, p_vehicle text, p_licence text) TO authenticated;

REVOKE ALL ON FUNCTION public.kitchen_save_upi(p_upi_id text, p_upi_name text, p_vendor_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.kitchen_save_upi(p_upi_id text, p_upi_name text, p_vendor_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.kitchen_save_upi(p_upi_id text, p_upi_name text, p_vendor_id uuid) TO service_role;

REVOKE ALL ON FUNCTION public.kitchen_set_rider_active(p_id uuid, p_active boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.kitchen_set_rider_active(p_id uuid, p_active boolean) TO service_role;
GRANT ALL ON FUNCTION public.kitchen_set_rider_active(p_id uuid, p_active boolean) TO authenticated;

REVOKE ALL ON FUNCTION public.kitchen_update_customer(p_id uuid, p_name text, p_phone text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.kitchen_update_customer(p_id uuid, p_name text, p_phone text) TO service_role;
GRANT ALL ON FUNCTION public.kitchen_update_customer(p_id uuid, p_name text, p_phone text) TO authenticated;

REVOKE ALL ON FUNCTION public.kitchen_upi(p_vendor_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.kitchen_upi(p_vendor_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.kitchen_upi(p_vendor_id uuid) TO service_role;

REVOKE ALL ON FUNCTION public.panel_set_meal_status(p_meal_id uuid, p_status text, p_reason text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.panel_set_meal_status(p_meal_id uuid, p_status text, p_reason text) TO service_role;
GRANT ALL ON FUNCTION public.panel_set_meal_status(p_meal_id uuid, p_status text, p_reason text) TO authenticated;

REVOKE ALL ON FUNCTION public.prepare_phone_sign_in(p_phone text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.prepare_phone_sign_in(p_phone text) TO service_role;
GRANT ALL ON FUNCTION public.prepare_phone_sign_in(p_phone text) TO authenticated;
GRANT ALL ON FUNCTION public.prepare_phone_sign_in(p_phone text) TO anon;

GRANT ALL ON FUNCTION public.prevent_role_update() TO anon;
GRANT ALL ON FUNCTION public.prevent_role_update() TO authenticated;
GRANT ALL ON FUNCTION public.prevent_role_update() TO service_role;

REVOKE ALL ON FUNCTION public.submit_cash_collection(p_meal_id uuid, p_collected_amount numeric, p_payment_method text, p_reference_id text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.submit_cash_collection(p_meal_id uuid, p_collected_amount numeric, p_payment_method text, p_reference_id text) TO authenticated;
GRANT ALL ON FUNCTION public.submit_cash_collection(p_meal_id uuid, p_collected_amount numeric, p_payment_method text, p_reference_id text) TO service_role;

REVOKE ALL ON FUNCTION public.submit_support_ticket(p_name text, p_contact text, p_topic text, p_message text, p_source text, p_website text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.submit_support_ticket(p_name text, p_contact text, p_topic text, p_message text, p_source text, p_website text) TO service_role;
GRANT ALL ON FUNCTION public.submit_support_ticket(p_name text, p_contact text, p_topic text, p_message text, p_source text, p_website text) TO authenticated;
GRANT ALL ON FUNCTION public.submit_support_ticket(p_name text, p_contact text, p_topic text, p_message text, p_source text, p_website text) TO anon;

REVOKE ALL ON FUNCTION public.vendor_assign_delivery_partner(p_order_id uuid, p_delivery_partner_id uuid, p_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.vendor_assign_delivery_partner(p_order_id uuid, p_delivery_partner_id uuid, p_note text) TO service_role;
GRANT ALL ON FUNCTION public.vendor_assign_delivery_partner(p_order_id uuid, p_delivery_partner_id uuid, p_note text) TO authenticated;

GRANT SELECT,MAINTAIN ON TABLE public.audit_logs TO anon;
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE public.audit_logs TO authenticated;
GRANT ALL ON TABLE public.audit_logs TO service_role;

GRANT SELECT,MAINTAIN ON TABLE public.cash_collections TO anon;
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE public.cash_collections TO authenticated;
GRANT ALL ON TABLE public.cash_collections TO service_role;

GRANT SELECT,MAINTAIN ON TABLE public.coupons TO anon;
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE public.coupons TO authenticated;
GRANT ALL ON TABLE public.coupons TO service_role;

GRANT SELECT,MAINTAIN ON TABLE public.credit_approvals TO anon;
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE public.credit_approvals TO authenticated;
GRANT ALL ON TABLE public.credit_approvals TO service_role;

GRANT SELECT,MAINTAIN ON TABLE public.credit_transactions TO anon;
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE public.credit_transactions TO authenticated;
GRANT ALL ON TABLE public.credit_transactions TO service_role;

GRANT SELECT,MAINTAIN ON TABLE public.duty_sessions TO anon;
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE public.duty_sessions TO authenticated;
GRANT ALL ON TABLE public.duty_sessions TO service_role;

GRANT ALL ON TABLE public.kitchen_hold_meals TO service_role;
GRANT SELECT ON TABLE public.kitchen_hold_meals TO authenticated;

GRANT ALL ON SEQUENCE public.kitchen_hold_meals_id_seq TO anon;
GRANT ALL ON SEQUENCE public.kitchen_hold_meals_id_seq TO authenticated;
GRANT ALL ON SEQUENCE public.kitchen_hold_meals_id_seq TO service_role;

GRANT SELECT,MAINTAIN ON TABLE public.meal_category_settings TO anon;
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE public.meal_category_settings TO authenticated;
GRANT ALL ON TABLE public.meal_category_settings TO service_role;

GRANT SELECT,MAINTAIN ON TABLE public.meal_history TO anon;
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE public.meal_history TO authenticated;
GRANT ALL ON TABLE public.meal_history TO service_role;

GRANT SELECT,MAINTAIN ON TABLE public.meal_ratings TO anon;
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE public.meal_ratings TO authenticated;
GRANT ALL ON TABLE public.meal_ratings TO service_role;

GRANT SELECT,MAINTAIN ON TABLE public.meals_ledger TO anon;
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE public.meals_ledger TO authenticated;
GRANT ALL ON TABLE public.meals_ledger TO service_role;

GRANT SELECT,MAINTAIN ON TABLE public.monthly_credits TO anon;
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE public.monthly_credits TO authenticated;
GRANT ALL ON TABLE public.monthly_credits TO service_role;

GRANT ALL ON TABLE public.notifications TO service_role;
GRANT SELECT ON TABLE public.notifications TO authenticated;

GRANT UPDATE(read_at) ON TABLE public.notifications TO authenticated;

GRANT ALL ON TABLE public.order_deliveries TO service_role;
GRANT SELECT ON TABLE public.order_deliveries TO authenticated;

GRANT SELECT,MAINTAIN ON TABLE public.order_status_logs TO anon;
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE public.order_status_logs TO authenticated;
GRANT ALL ON TABLE public.order_status_logs TO service_role;

GRANT SELECT,MAINTAIN ON TABLE public.order_vendor_assignments TO anon;
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE public.order_vendor_assignments TO authenticated;
GRANT ALL ON TABLE public.order_vendor_assignments TO service_role;

GRANT SELECT,MAINTAIN ON TABLE public.payments TO anon;
GRANT SELECT,MAINTAIN ON TABLE public.payments TO authenticated;
GRANT ALL ON TABLE public.payments TO service_role;

GRANT SELECT,MAINTAIN ON TABLE public.plan_prices TO anon;
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE public.plan_prices TO authenticated;
GRANT ALL ON TABLE public.plan_prices TO service_role;

GRANT SELECT,MAINTAIN ON TABLE public.plans TO anon;
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE public.plans TO authenticated;
GRANT ALL ON TABLE public.plans TO service_role;

GRANT SELECT,MAINTAIN ON TABLE public.profiles TO anon;
GRANT SELECT,MAINTAIN,UPDATE ON TABLE public.profiles TO authenticated;
GRANT ALL ON TABLE public.profiles TO service_role;

GRANT SELECT,MAINTAIN ON TABLE public.referrals TO anon;
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE public.referrals TO authenticated;
GRANT ALL ON TABLE public.referrals TO service_role;

GRANT SELECT,MAINTAIN ON TABLE public.subscriptions TO anon;
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE public.subscriptions TO authenticated;
GRANT ALL ON TABLE public.subscriptions TO service_role;

GRANT ALL ON TABLE public.support_tickets TO service_role;
GRANT SELECT,UPDATE ON TABLE public.support_tickets TO authenticated;

GRANT SELECT,MAINTAIN ON TABLE public.system_settings TO anon;
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE public.system_settings TO authenticated;
GRANT ALL ON TABLE public.system_settings TO service_role;

GRANT SELECT,MAINTAIN ON TABLE public.tiffin_handover_events TO anon;
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE public.tiffin_handover_events TO authenticated;
GRANT ALL ON TABLE public.tiffin_handover_events TO service_role;

GRANT SELECT,MAINTAIN ON TABLE public.tiffin_handovers TO anon;
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE public.tiffin_handovers TO authenticated;
GRANT ALL ON TABLE public.tiffin_handovers TO service_role;

GRANT SELECT,MAINTAIN ON TABLE public.user_credit_settings TO anon;
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE public.user_credit_settings TO authenticated;
GRANT ALL ON TABLE public.user_credit_settings TO service_role;

GRANT SELECT,MAINTAIN ON TABLE public.user_credits TO anon;
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE public.user_credits TO authenticated;
GRANT ALL ON TABLE public.user_credits TO service_role;

GRANT SELECT,MAINTAIN ON TABLE public.user_monthly_pay_later_credits TO anon;
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE public.user_monthly_pay_later_credits TO authenticated;
GRANT ALL ON TABLE public.user_monthly_pay_later_credits TO service_role;

GRANT SELECT,MAINTAIN ON TABLE public.vendor_images TO anon;
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE public.vendor_images TO authenticated;
GRANT ALL ON TABLE public.vendor_images TO service_role;

GRANT SELECT,MAINTAIN ON TABLE public.vendor_locations TO anon;
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE public.vendor_locations TO authenticated;
GRANT ALL ON TABLE public.vendor_locations TO service_role;

GRANT SELECT,MAINTAIN ON TABLE public.vendor_meals TO anon;
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE public.vendor_meals TO authenticated;
GRANT ALL ON TABLE public.vendor_meals TO service_role;

GRANT SELECT,MAINTAIN ON TABLE public.vendor_payouts TO anon;
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE public.vendor_payouts TO authenticated;
GRANT ALL ON TABLE public.vendor_payouts TO service_role;

GRANT SELECT,MAINTAIN ON TABLE public.vendor_plans TO anon;
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE public.vendor_plans TO authenticated;
GRANT ALL ON TABLE public.vendor_plans TO service_role;

GRANT SELECT,MAINTAIN ON TABLE public.vendor_prices TO anon;
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE public.vendor_prices TO authenticated;
GRANT ALL ON TABLE public.vendor_prices TO service_role;

GRANT SELECT,MAINTAIN ON TABLE public.vendor_slots TO anon;
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE public.vendor_slots TO authenticated;
GRANT ALL ON TABLE public.vendor_slots TO service_role;

GRANT MAINTAIN ON TABLE public.vendors TO anon;
GRANT INSERT,DELETE,MAINTAIN,UPDATE ON TABLE public.vendors TO authenticated;
GRANT ALL ON TABLE public.vendors TO service_role;

GRANT SELECT(id) ON TABLE public.vendors TO anon;
GRANT SELECT(id) ON TABLE public.vendors TO authenticated;

GRANT SELECT(profile_id) ON TABLE public.vendors TO anon;
GRANT SELECT(profile_id) ON TABLE public.vendors TO authenticated;

GRANT SELECT(name) ON TABLE public.vendors TO anon;
GRANT SELECT(name) ON TABLE public.vendors TO authenticated;

GRANT SELECT(contact_name) ON TABLE public.vendors TO anon;
GRANT SELECT(contact_name) ON TABLE public.vendors TO authenticated;

GRANT SELECT(phone) ON TABLE public.vendors TO anon;
GRANT SELECT(phone) ON TABLE public.vendors TO authenticated;

GRANT SELECT(is_active) ON TABLE public.vendors TO anon;
GRANT SELECT(is_active) ON TABLE public.vendors TO authenticated;

GRANT SELECT(deleted_at) ON TABLE public.vendors TO anon;
GRANT SELECT(deleted_at) ON TABLE public.vendors TO authenticated;

GRANT SELECT(created_at) ON TABLE public.vendors TO anon;
GRANT SELECT(created_at) ON TABLE public.vendors TO authenticated;

GRANT SELECT(updated_at) ON TABLE public.vendors TO anon;
GRANT SELECT(updated_at) ON TABLE public.vendors TO authenticated;

GRANT SELECT(business_type) ON TABLE public.vendors TO anon;
GRANT SELECT(business_type) ON TABLE public.vendors TO authenticated;

GRANT SELECT(kitchen_name) ON TABLE public.vendors TO anon;
GRANT SELECT(kitchen_name) ON TABLE public.vendors TO authenticated;

GRANT SELECT(slug) ON TABLE public.vendors TO anon;
GRANT SELECT(slug) ON TABLE public.vendors TO authenticated;

GRANT SELECT(logo_url) ON TABLE public.vendors TO anon;
GRANT SELECT(logo_url) ON TABLE public.vendors TO authenticated;

GRANT SELECT(banner_url) ON TABLE public.vendors TO anon;
GRANT SELECT(banner_url) ON TABLE public.vendors TO authenticated;

GRANT SELECT(description) ON TABLE public.vendors TO anon;
GRANT SELECT(description) ON TABLE public.vendors TO authenticated;

GRANT SELECT(is_approved) ON TABLE public.vendors TO anon;
GRANT SELECT(is_approved) ON TABLE public.vendors TO authenticated;

GRANT SELECT(is_veg) ON TABLE public.vendors TO anon;
GRANT SELECT(is_veg) ON TABLE public.vendors TO authenticated;

GRANT SELECT(is_verified) ON TABLE public.vendors TO anon;
GRANT SELECT(is_verified) ON TABLE public.vendors TO authenticated;

GRANT SELECT(cuisine) ON TABLE public.vendors TO anon;
GRANT SELECT(cuisine) ON TABLE public.vendors TO authenticated;

GRANT SELECT(area) ON TABLE public.vendors TO anon;
GRANT SELECT(area) ON TABLE public.vendors TO authenticated;

GRANT SELECT(rating) ON TABLE public.vendors TO anon;
GRANT SELECT(rating) ON TABLE public.vendors TO authenticated;

GRANT SELECT(eta) ON TABLE public.vendors TO anon;
GRANT SELECT(eta) ON TABLE public.vendors TO authenticated;

GRANT SELECT(starting_price) ON TABLE public.vendors TO anon;
GRANT SELECT(starting_price) ON TABLE public.vendors TO authenticated;

GRANT SELECT(active_slots) ON TABLE public.vendors TO anon;
GRANT SELECT(active_slots) ON TABLE public.vendors TO authenticated;

GRANT SELECT(business_name) ON TABLE public.vendors TO anon;
GRANT SELECT(business_name) ON TABLE public.vendors TO authenticated;

GRANT SELECT(whatsapp) ON TABLE public.vendors TO anon;
GRANT SELECT(whatsapp) ON TABLE public.vendors TO authenticated;

GRANT SELECT(rating_count) ON TABLE public.vendors TO anon;
GRANT SELECT(rating_count) ON TABLE public.vendors TO authenticated;

GRANT SELECT,MAINTAIN ON TABLE public.wallet_transactions TO anon;
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE public.wallet_transactions TO authenticated;
GRANT ALL ON TABLE public.wallet_transactions TO service_role;

GRANT SELECT,MAINTAIN ON TABLE public.zone_areas TO anon;
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE public.zone_areas TO authenticated;
GRANT ALL ON TABLE public.zone_areas TO service_role;

GRANT SELECT,MAINTAIN ON TABLE public.zones TO anon;
GRANT SELECT,INSERT,DELETE,MAINTAIN,UPDATE ON TABLE public.zones TO authenticated;
GRANT ALL ON TABLE public.zones TO service_role;

set search_path = public, extensions;
-- ------------------------------------------------------------ sign-up, pictures, live updates
create trigger on_auth_user_created after insert on auth.users for each row execute function public.handle_new_user();
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values
  ('meal-images', 'meal-images', true, 5242880, array['image/jpeg', 'image/png', 'image/webp']), ('payment-proofs', 'payment-proofs', false, 5242880, array['image/jpeg', 'image/png', 'image/webp']) on conflict (id) do nothing;
create policy "Admins manage all objects" on storage.objects for all to authenticated using (is_admin(auth.uid()));
create policy "Customers upload payment proofs" on storage.objects for insert to authenticated with check (((bucket_id = 'payment-proofs'::text) AND (name ~~ (auth.uid() || '/%'::text)) AND (EXISTS ( SELECT 1
   FROM orders o
  WHERE ((o.user_id = auth.uid()) AND ((o.id)::text = split_part(objects.name, '/'::text, 2)) AND (o.payment_method = 'upi'::text) AND ((o.payment_status)::text = 'PENDING'::text))))));
create policy "Kitchens upload own photos" on storage.objects for insert to authenticated with check (((bucket_id = 'meal-images'::text) AND (name ~~ (('vendors/'::text || (get_vendor_id(auth.uid()))::text) || '/%'::text))));
create policy "Payment proofs are private" on storage.objects for select to authenticated using (((bucket_id = 'payment-proofs'::text) AND ((name ~~ (auth.uid() || '/%'::text)) OR (EXISTS ( SELECT 1
   FROM payments p
  WHERE ((p.proof_path = objects.name) AND (p.vendor_id = get_vendor_id(auth.uid()))))))));
create policy "Public Access Meal Images" on storage.objects for select to public using ((bucket_id = 'meal-images'::text));
do $$ begin if not exists (select 1 from pg_publication where pubname = 'supabase_realtime') then create publication supabase_realtime; end if; end $$;
alter publication supabase_realtime add table public.meals_ledger, public.notifications, public.order_deliveries, public.orders, public.support_tickets, public.vendor_locations, public.vendors;

-- ------------------------------------------------------------ what the apps need to start. Admins change all of it in the panel.
insert into plans (name, type, price, meals_count, validity_days, meal_prices) values
  ('Trial Plan', 'trial', 80, 1, 1, '{"STUDENT": 80, "OFFICE": 90, "HEALTHY": 100}'),
  ('Weekly One-Time', 'weekly', 599, 7, 7, '{"STUDENT": 599, "OFFICE": 609, "HEALTHY": 619}'), ('Weekly Two-Times', 'weekly', 1099, 14, 7, '{"STUDENT": 1099, "OFFICE": 1109, "HEALTHY": 1119}'),
  ('Monthly One-Time', 'monthly', 2199, 30, 35, '{"STUDENT": 2199, "OFFICE": 2209, "HEALTHY": 2219}'), ('Monthly Two-Times', 'monthly', 3999, 60, 35, '{"STUDENT": 3999, "OFFICE": 4009, "HEALTHY": 4019}');
insert into system_settings (key, value) values ('morningCutoff', '"09:00"'), ('eveningCutoff', '"17:00"'), ('holdCutoff', '"08:00"'), ('eveningHoldCutoff', '"16:00"'), ('maxHoldDays', '2'), ('planValidity', '40'), ('codEnabled', 'true'), ('upiEnabled', 'true'), ('maintenanceMode', 'false');

-- Orders with UPI that nobody paid before the cut-off end by themselves, every ten minutes.
do $$ begin
  if exists (select 1 from pg_available_extensions where name = 'pg_cron') then
    create extension if not exists pg_cron; perform cron.schedule('tifbox-end-unpaid', '*/10 * * * *', 'select public._tifbox_end_unpaid()');
  end if;
end $$;
notify pgrst, 'reload schema';
