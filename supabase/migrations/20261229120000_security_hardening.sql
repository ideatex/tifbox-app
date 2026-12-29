-- Security hardening after the audit of 29 December 2026. See SECURITY_AUDIT.md in the project folder for each finding.
-- Changes rules, rights and functions only. No customer, order or money record is changed or removed.
-- Apply once, after 20261229000000_tifbox_backend.sql:  python database_migration/setup.py update
set search_path = public, extensions;
set client_min_messages = warning;

-- ------------------------------------------------------------ who may do what
alter table public.profiles add column if not exists super_admin boolean not null default false;
comment on column public.profiles.super_admin is 'The owner. Only owners can add, change or block admins.';
-- Nobody loses anything: whoever is an admin today stays in full control. Admins added from now on are ordinary admins.
alter table public.profiles disable trigger user;
update public.profiles set super_admin = true where role = 'admin' and not super_admin;
alter table public.profiles enable trigger user;

-- A blocked or closed account has no rights left, whatever its app still shows.
create or replace function public._tifbox_active() returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select exists (select 1 from profiles where id = auth.uid() and coalesce(status, 'active') = 'active' and coalesce(is_active, true))
$$;
-- These three answer only about the person who asks. Otherwise anybody could find out who is an admin or owns a kitchen.
create or replace function public.is_admin(uid uuid) returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select exists (select 1 from profiles where id = uid and uid = auth.uid() and role = 'admin' and coalesce(status, 'active') = 'active' and coalesce(is_active, true))
$$;
create or replace function public.get_vendor_id(uid uuid) returns uuid language sql stable security definer set search_path = public, pg_temp as $$
  select v.id from vendors v join profiles p on p.id = v.profile_id
  where v.profile_id = uid and uid = auth.uid() and p.role = 'vendor' and coalesce(p.status, 'active') = 'active' and coalesce(p.is_active, true)
$$;
create or replace function public.is_location_owner(uid uuid, loc_id uuid) returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select exists (select 1 from vendor_locations where id = loc_id and vendor_id = get_vendor_id(uid))
$$;
create or replace function public._tifbox_owner() returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(auth.role() = 'service_role', false) or exists (select 1 from profiles where id = auth.uid() and super_admin and is_admin(id))
$$;
-- Admin accounts can be changed only by an owner, or by that admin.
create or replace function public._tifbox_may_manage(p_user uuid) returns void language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  if exists (select 1 from profiles where id = p_user and role = 'admin') and p_user is distinct from auth.uid() and not _tifbox_owner() then
    raise exception 'Only the owner can change an admin account.';
  end if;
end $$;
-- Signs a person out everywhere, except in the session that asks for it.
create or replace function public._tifbox_end_sessions(p_user uuid) returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if to_regclass('auth.sessions') is not null then
    execute 'delete from auth.sessions where user_id = $1 and id::text is distinct from $2' using p_user, auth.jwt() ->> 'session_id';
  end if;
end $$;
create or replace function public._tifbox_password_problem(p_password text, p_role text) returns void language plpgsql immutable set search_path = public, pg_temp as $$
begin
  if length(coalesce(p_password, '')) < (case when p_role = 'admin' then 10 else 8 end) then
    raise exception 'The password must have at least % characters.', case when p_role = 'admin' then 10 else 8 end;
  end if;
  -- The sign-in server cuts longer ones off.
  if octet_length(p_password) > 72 then raise exception 'The password is too long.'; end if;
end $$;

create or replace function public.admin_block_user(target_user_id uuid, reason text) returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if not _tifbox_staff_ok() then raise exception 'Access denied'; end if;
  perform _tifbox_may_manage(target_user_id);
  if target_user_id = auth.uid() then raise exception 'You cannot block your own account.'; end if;
  update profiles set status = 'blocked', blocked_reason = left(reason, 300), blocked_at = now() where id = target_user_id and coalesce(status, 'active') <> 'deleted';
  if not found then raise exception 'This account does not exist.'; end if;
  perform _tifbox_end_sessions(target_user_id);
  perform _tifbox_log('USER_BLOCKED', 'user', target_user_id, jsonb_build_object('reason', reason));
end $$;
create or replace function public.admin_unblock_user(target_user_id uuid) returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if not _tifbox_staff_ok() then raise exception 'Access denied'; end if;
  perform _tifbox_may_manage(target_user_id);
  update profiles set status = 'active', blocked_reason = null, blocked_at = null where id = target_user_id and coalesce(status, 'active') <> 'deleted';
  if not found then raise exception 'This account does not exist.'; end if;
  perform _tifbox_log('USER_UNBLOCKED', 'user', target_user_id, null);
end $$;
create or replace function public.admin_reset_password(target_user_id uuid, new_password text) returns boolean language plpgsql security definer set search_path = public, extensions, pg_temp as $$
declare v_role text;
begin
  if not _tifbox_staff_ok() then raise exception 'Access denied: Only administrators can reset passwords.'; end if;
  perform _tifbox_may_manage(target_user_id);
  select role::text into v_role from profiles where id = target_user_id and coalesce(status, 'active') <> 'deleted';
  if v_role is null then raise exception 'This account does not exist.'; end if;
  perform _tifbox_password_problem(new_password, v_role);
  update auth.users set encrypted_password = crypt(new_password, gen_salt('bf', 10)), updated_at = now() where id = target_user_id;
  perform _tifbox_end_sessions(target_user_id);
  perform _tifbox_log('ADMIN_PASSWORD_RESET', 'user', target_user_id, '{}');
  return true;
end $$;
-- Same work as before, with checks first. The older five-value admin_create_vendor had none and is not used.
drop function if exists public.admin_create_vendor(text, text, text, text, text);
create or replace function public.admin_create_user(new_email text, new_password text, new_name text, new_role text default 'customer') returns uuid
  language plpgsql security definer set search_path = public, extensions, pg_temp as $$
declare v_id uuid := gen_random_uuid(); v_email text := lower(trim(coalesce(new_email, ''))); v_name text := trim(coalesce(new_name, ''));
begin
  if not _tifbox_staff_ok() then raise exception 'Access denied: Only administrators can create users.'; end if;
  if new_role is null or new_role not in ('customer', 'delivery', 'vendor', 'admin') then raise exception 'Choose a role.'; end if;
  if new_role = 'admin' and not _tifbox_owner() then raise exception 'Only the owner can add an admin.'; end if;
  if not _tifbox_email_ok(v_email) then raise exception 'Enter a valid email address.'; end if;
  if length(v_name) not between 2 and 80 then raise exception 'Enter the full name.'; end if;
  perform _tifbox_password_problem(new_password, new_role);
  if exists (select 1 from auth.users where lower(email) = v_email) then raise exception 'User with email % already exists', v_email; end if;
  insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
    created_at, updated_at, confirmation_token, email_change, email_change_token_new, recovery_token, is_super_admin)
  values ('00000000-0000-0000-0000-000000000000', v_id, 'authenticated', 'authenticated', v_email, crypt(new_password, gen_salt('bf', 10)), now(),
    jsonb_build_object('provider', 'email', 'providers', jsonb_build_array('email'), 'role', new_role), jsonb_build_object('full_name', v_name), now(), now(), '', '', '', '', false);
  insert into auth.identities (id, user_id, identity_data, provider, provider_id, last_sign_in_at, created_at, updated_at)
  values (gen_random_uuid(), v_id, jsonb_build_object('sub', v_id, 'email', v_email), 'email', v_id::text, now(), now(), now());
  update profiles set full_name = v_name, status = 'active' where id = v_id;
  perform _tifbox_log('ACCOUNT_MADE', 'user', v_id, jsonb_build_object('role', new_role));
  return v_id;
end $$;
CREATE OR REPLACE FUNCTION public.admin_set_sign_in_phone(p_user_id uuid, p_phone text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $_$
declare v text := right(regexp_replace(coalesce(p_phone, ''), '\D', '', 'g'), 10); v_old text;
begin
  if not _tifbox_staff_ok() then raise exception 'NOT_ALLOWED'; end if;
  perform _tifbox_may_manage(p_user_id);
  if v !~ '^[6-9]\d{9}$' then raise exception 'Enter a 10-digit mobile number.'; end if;
  if not exists (select 1 from profiles where id = p_user_id and coalesce(status, 'active') <> 'deleted') then raise exception 'This account does not exist.'; end if;
  if exists (select 1 from auth.users where id <> p_user_id and right(phone, 10) = v)
     or exists (select 1 from profiles where id <> p_user_id and right(regexp_replace(phone, '\D', '', 'g'), 10) = v) then
    raise exception 'This phone number is already used by another account.';
  end if;
  select phone into v_old from auth.users where id = p_user_id;
  update auth.users set phone = '91' || v, phone_confirmed_at = now(), updated_at = now() where id = p_user_id;
  update profiles set phone = v, updated_at = now() where id = p_user_id;
  perform _tifbox_end_sessions(p_user_id);
  perform _tifbox_log('SIGN_IN_PHONE_SET', 'user', p_user_id, jsonb_build_object('from', v_old, 'to', '91' || v));
end $_$;

CREATE OR REPLACE FUNCTION public._tifbox_move_phone(p_id uuid, p_role public.user_role, p_phone10 text) RETURNS void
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
  perform _tifbox_end_sessions(p_id);
end $$;

CREATE OR REPLACE FUNCTION public.kitchen_set_rider_active(p_id uuid, p_active boolean) RETURNS integer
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
    perform _tifbox_end_sessions(p_id);
  end if;
  perform _tifbox_log(case when p_active then 'RIDER_SWITCHED_ON' else 'RIDER_SWITCHED_OFF' end, 'user', p_id, jsonb_build_object('kitchen', v_kitchen, 'meals_without_rider', n));
  return n;
end $$;

-- An email address in a sign-up proves nothing about a phone number or a role.
CREATE OR REPLACE FUNCTION public.handle_new_user() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare v_role public.user_role := 'customer';
  v_phone text := coalesce(nullif(new.phone, ''), case when _tifbox_staff_ok() then nullif(new.raw_user_meta_data ->> 'phone', '') end);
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

-- What people may write in their own profile. Everything else goes through functions.
create or replace function public.prevent_role_update() returns trigger language plpgsql set search_path = public, pg_temp as $$
declare v_free text[];
begin
  if current_user not in ('authenticated', 'anon') then return new; end if;
  -- Money is changed only by functions that also write down why. This holds for admins too.
  if new.wallet_balance is distinct from old.wallet_balance or new.id is distinct from old.id then raise exception 'NOT_ALLOWED'; end if;
  if is_admin(auth.uid()) then
    if (old.role = 'admin' or new.role = 'admin') and not _tifbox_owner()
      and (old.id <> auth.uid() or (new.role, new.status, new.is_active) is distinct from (old.role, old.status, old.is_active)) then raise exception 'NOT_ALLOWED'; end if;
    if new.super_admin is distinct from old.super_admin and (new.role <> 'admin' or not _tifbox_owner()) then raise exception 'NOT_ALLOWED'; end if;
    -- An owner cannot shut themselves out by mistake.
    if old.id = auth.uid() and (new.role, new.super_admin, new.status, new.is_active) is distinct from (old.role, old.super_admin, old.status, old.is_active) then raise exception 'NOT_ALLOWED'; end if;
    return new;
  end if;
  if new.role is distinct from old.role then raise exception 'User role cannot be modified after creation'; end if;
  v_free := case old.role when 'customer' then array['full_name', 'email', 'phone', 'dietary_preferences', 'spice_level', 'allergens', 'updated_at'] when 'delivery' then array['is_on_duty', 'updated_at'] else array['updated_at'] end;
  if (to_jsonb(new) - v_free) is distinct from (to_jsonb(old) - v_free) then raise exception 'NOT_ALLOWED'; end if;
  return new;
end $$;
create or replace function public._tifbox_check_profile() returns trigger language plpgsql set search_path = public, pg_temp as $$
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
  -- The number is what people sign in with. Only the one they proved with a code can be written.
  if new.phone is distinct from old.phone and (_tifbox_sign_in_phone() is null or _tifbox_phone(new.phone) is distinct from _tifbox_sign_in_phone()) then raise exception 'PHONE_LOCKED'; end if;
  return new;
end $$;

-- ------------------------------------------------------------ money and meals
CREATE OR REPLACE FUNCTION public.submit_cash_collection(p_meal_id uuid, p_collected_amount numeric, p_payment_method text DEFAULT 'cash'::text, p_reference_id text DEFAULT NULL::text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare m meals_ledger; o orders; v_due numeric; v_left numeric; v_vendor uuid; v_open boolean;
begin
  select * into m from meals_ledger where id = p_meal_id for update;
  if not found then raise exception 'Meal not found. Please refresh the page.'; end if;
  if (m.delivery_partner_id is distinct from auth.uid() or not _tifbox_active()) and not _tifbox_staff_ok() then
    raise exception 'Only the assigned delivery partner can record this payment.';
  end if;
  if p_collected_amount is null or p_collected_amount < 0 then raise exception 'Enter a valid amount.'; end if;
  if _tifbox_rank(m.status::text) = 9 then raise exception 'This meal was cancelled.'; end if;
  if lower(m.status::text) = 'held' then raise exception 'The customer has put this meal on hold.'; end if;
  if m.delivery_date > _tifbox_today() and not _tifbox_staff_ok() then raise exception 'This meal is planned for a later day.'; end if;
  v_vendor := coalesce(m.vendor_id, (select vendor_id from vendor_locations where id = m.vendor_location_id));
  if m.order_id is not null then
    select * into o from orders where id = m.order_id for update;
    -- "Nothing to collect" is not the same as paid: UPI money is confirmed by the kitchen, never here.
    if lower(coalesce(o.payment_method, '')) <> 'cod' and o.payment_status::text in ('PENDING', 'PARTIAL') then raise exception 'NOT_PAID_YET'; end if;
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

CREATE OR REPLACE FUNCTION public.panel_set_meal_status(p_meal_id uuid, p_status text, p_reason text DEFAULT NULL::text) RETURNS jsonb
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
  v_rider := coalesce(m.delivery_partner_id = auth.uid(), false) and _tifbox_active();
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
  if v_step between 4 and 8 and m.delivery_date > _tifbox_today() and not v_admin then raise exception 'This meal is planned for a later day.'; end if;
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

CREATE OR REPLACE FUNCTION public.customer_create_cod_order(p_request_id uuid, p_vendor_id uuid, p_plan_id uuid, p_meal_type text, p_slots text[], p_start_date date, p_address_id uuid, p_expected_total numeric, p_second jsonb DEFAULT NULL::jsonb) RETURNS jsonb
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
  if coalesce(v_status, 'active') <> 'active' or not _tifbox_active() then raise exception 'ACCOUNT_BLOCKED'; end if;
  -- Customers prove their number with a code. An account without one cannot order.
  if not exists (select 1 from auth.users where id = v_uid and coalesce(phone, '') <> '' and phone_confirmed_at is not null) then raise exception 'PHONE_NEEDED'; end if;
  if (select count(*) from orders where user_id = v_uid and created_at > now() - interval '1 day') >= 10 then raise exception 'TOO_MANY_ORDERS'; end if;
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

-- The place of an address may change while a plan runs, but only to where every kitchen of the plan delivers.
create or replace function public._tifbox_address_in_plan() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if auth.uid() is distinct from old.user_id or is_admin(auth.uid()) or (new.latitude, new.longitude) is not distinct from (old.latitude, old.longitude) then return new; end if;
  if exists (select 1 from (select distinct vendor_id from meals_ledger where address_id = old.id and vendor_id is not null and delivery_date >= _tifbox_today() and _tifbox_rank(status::text) < 5) m
    where _tifbox_outlet(m.vendor_id, new.latitude, new.longitude) is null) then raise exception 'ADDRESS_IN_PLAN'; end if;
  return new;
end $$;
drop trigger if exists tr_address_in_plan on public.addresses;
create trigger tr_address_in_plan before update on public.addresses for each row execute function public._tifbox_address_in_plan();

-- ------------------------------------------------------------ riders: duty and boxes
create or replace function public._tifbox_guard_duty() returns trigger language plpgsql set search_path = public, pg_temp as $$
declare v_from timestamptz; v_got numeric; v_given numeric;
begin
  if current_user <> 'authenticated' or is_admin(auth.uid()) then return new; end if;
  if tg_op = 'INSERT' then
    if new.delivery_partner_id is distinct from auth.uid() or not _tifbox_active() or not exists (select 1 from profiles where id = auth.uid() and role = 'delivery') then raise exception 'NOT_ALLOWED'; end if;
    new.status := 'ON_DUTY'; new.start_time := now(); new.date := _tifbox_today(); new.vendor_id := null;
    new.end_time := null; new.end_odometer_km := null; new.session_km := null; new.system_cash_collected := 0; new.manual_cash_submitted := 0; new.cash_discrepancy_reason := null;
    return new;
  end if;
  if old.status <> 'ON_DUTY' or (new.id, new.delivery_partner_id, new.vendor_id, new.start_time, new.start_odometer_km, new.date, new.created_at)
    is distinct from (old.id, old.delivery_partner_id, old.vendor_id, old.start_time, old.start_odometer_km, old.date, old.created_at) then raise exception 'NOT_ALLOWED'; end if;
  if new.status = 'OFF_DUTY' then
    if coalesce(new.manual_cash_submitted, 0) < 0 then raise exception 'NOT_ALLOWED'; end if;
    new.end_time := now(); new.session_km := new.end_odometer_km - new.start_odometer_km;
    -- What should be handed in comes from the cash records, the same way as the app shows it. Only the newest duty carries it.
    if exists (select 1 from duty_sessions s where s.delivery_partner_id = old.delivery_partner_id and s.start_time > old.start_time) then new.system_cash_collected := 0;
    else
      v_from := least(old.start_time, _tifbox_today()::timestamp at time zone 'Asia/Kolkata');
      select coalesce(sum(amount), 0) into v_got from cash_collections where delivery_partner_id = old.delivery_partner_id and collected_at >= v_from;
      select coalesce(sum(manual_cash_submitted), 0) into v_given from duty_sessions where delivery_partner_id = old.delivery_partner_id and id <> old.id and start_time >= v_from;
      new.system_cash_collected := greatest(v_got - v_given, 0);
    end if;
  end if;
  return new;
end $$;
drop trigger if exists tr_guard_duty on public.duty_sessions;
create trigger tr_guard_duty before insert or update on public.duty_sessions for each row execute function public._tifbox_guard_duty();
drop policy "Delivery partners manage own sessions" on public.duty_sessions;
create policy "Riders see own sessions" on public.duty_sessions for select to authenticated using (delivery_partner_id = auth.uid());
create policy "Riders start own sessions" on public.duty_sessions for insert to authenticated with check (delivery_partner_id = auth.uid());
create policy "Riders end own sessions" on public.duty_sessions for update to authenticated using (delivery_partner_id = auth.uid()) with check (delivery_partner_id = auth.uid());

-- A rider the kitchen works with: one of TIFBOX's, its own, or one who already carries its meals. A box record alone does not count.
create or replace function public._tifbox_works_with(p_rider uuid) returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select k.id is not null and exists (select 1 from profiles p where p.id = p_rider and p.role = 'delivery' and (coalesce(p.vendor_mapping, '[]') in ('[]', 'null') or p.vendor_mapping @> to_jsonb(k.id::text)
    or exists (select 1 from meals_ledger where vendor_id = k.id and delivery_partner_id = p_rider))) from (select get_vendor_id(auth.uid()) as id) k
$$;
create or replace function public._tifbox_guard_boxes() returns trigger language plpgsql set search_path = public, pg_temp as $$
begin
  if current_user <> 'authenticated' or is_admin(auth.uid()) then return new; end if;
  if tg_op = 'INSERT' and not _tifbox_works_with(new.delivery_partner_id)
    or tg_op = 'UPDATE' and (new.vendor_id, new.delivery_partner_id, new.date, new.slot) is distinct from (old.vendor_id, old.delivery_partner_id, old.date, old.slot) then raise exception 'NOT_ALLOWED'; end if;
  -- Another number of boxes has to be confirmed by the rider again.
  if tg_op = 'UPDATE' and new.received_count is distinct from old.received_count and new.status <> 'closed' then new.status := 'open'; new.received_at := null; end if;
  return new;
end $$;
drop trigger if exists tr_guard_boxes on public.tiffin_handovers;
create trigger tr_guard_boxes before insert or update on public.tiffin_handovers for each row execute function public._tifbox_guard_boxes();
drop policy "Partners update own handovers" on public.tiffin_handovers;
drop policy "Kitchens manage own handovers" on public.tiffin_handovers;
create policy "Kitchens see own handovers" on public.tiffin_handovers for select to authenticated using (vendor_id = get_vendor_id(auth.uid()));
create policy "Kitchens add own handovers" on public.tiffin_handovers for insert to authenticated with check (vendor_id = get_vendor_id(auth.uid()));
create policy "Kitchens update own handovers" on public.tiffin_handovers for update to authenticated using (vendor_id = get_vendor_id(auth.uid())) with check (vendor_id = get_vendor_id(auth.uid()));

create or replace function public._tifbox_my_handover(p_id uuid) returns public.tiffin_handovers language plpgsql security definer set search_path = public, pg_temp as $$
declare h tiffin_handovers;
begin
  -- Written so that an empty rider or a visitor never matches.
  if auth.uid() is not null and _tifbox_active() then select * into h from tiffin_handovers where id = p_id and delivery_partner_id = auth.uid() for update; end if;
  return h;
end $$;
create or replace function public.confirm_handover_receipt(p_handover_id uuid) returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare h tiffin_handovers := _tifbox_my_handover(p_handover_id);
begin
  if h.id is null then return jsonb_build_object('success', false, 'error', 'This box record is not yours.'); end if;
  update tiffin_handovers set status = 'received_confirmed', received_at = now(), updated_at = now(), updated_by = auth.uid() where id = h.id;
  insert into tiffin_handover_events (handover_id, event_type, count, created_by) values (h.id, 'RECEIVED', h.received_count, auth.uid());
  return jsonb_build_object('success', true);
end $$;
create or replace function public.confirm_handover_return(p_handover_id uuid, p_return_count integer) returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare h tiffin_handovers := _tifbox_my_handover(p_handover_id);
begin
  if h.id is null then return jsonb_build_object('success', false, 'error', 'This box record is not yours.'); end if;
  if p_return_count is null or p_return_count not between 0 and 1000 then return jsonb_build_object('success', false, 'error', 'Enter the number of boxes.'); end if;
  update tiffin_handovers set returned_count = p_return_count, status = case when p_return_count >= received_count then 'closed' else 'return_pending' end::handover_status,
    returned_at = now(), updated_at = now(), updated_by = auth.uid() where id = h.id;
  insert into tiffin_handover_events (handover_id, event_type, count, created_by) values (h.id, 'RETURNED', p_return_count, auth.uid());
  return jsonb_build_object('success', true);
end $$;

-- ------------------------------------------------------------ kitchens: only what the kitchen app offers
create or replace function public._tifbox_guard_vendor() returns trigger language plpgsql set search_path = public, pg_temp as $$
declare v_free text[] := array['kitchen_name', 'description', 'active_slots', 'cuisine', 'phone', 'contact_name', 'updated_at'];
begin
  if current_user in ('authenticated', 'anon') and not is_admin(auth.uid()) and (to_jsonb(new) - v_free) is distinct from (to_jsonb(old) - v_free) then raise exception 'NOT_ALLOWED'; end if;
  return new;
end $$;
create or replace function public._tifbox_guard_kitchen_meal() returns trigger language plpgsql set search_path = public, pg_temp as $$
declare v_free text[] := array['title', 'description', 'includes', 'is_veg', 'calories', 'active', 'updated_at'];
begin
  if current_user = 'authenticated' and not is_admin(auth.uid()) and (to_jsonb(new) - v_free) is distinct from (to_jsonb(old) - v_free) then raise exception 'NOT_ALLOWED'; end if;
  return new;
end $$;
drop trigger if exists tr_guard_kitchen_meal on public.vendor_meals;
create trigger tr_guard_kitchen_meal before update on public.vendor_meals for each row execute function public._tifbox_guard_kitchen_meal();
create or replace function public._tifbox_guard_slot() returns trigger language plpgsql set search_path = public, pg_temp as $$
begin
  if current_user = 'authenticated' and not is_admin(auth.uid()) and (tg_op = 'INSERT' and (new.order_cutoff is not null or new.days is not null)
    or tg_op = 'UPDATE' and (new.vendor_id, new.slot_name, new.order_cutoff, new.days) is distinct from (old.vendor_id, old.slot_name, old.order_cutoff, old.days)) then raise exception 'NOT_ALLOWED'; end if;
  return new;
end $$;
drop trigger if exists tr_guard_slot on public.vendor_slots;
create trigger tr_guard_slot before insert or update on public.vendor_slots for each row execute function public._tifbox_guard_slot();
-- A picture on another server can be swapped after it was approved, so only the kitchen's own uploads count.
create or replace function public._tifbox_guard_image() returns trigger language plpgsql set search_path = public, pg_temp as $$
declare v_home text := substring(auth.jwt() ->> 'iss' from '^(https://[^/]+)/auth/v1$');
begin
  if current_user = 'authenticated' and not is_admin(auth.uid()) then
    if tg_op = 'UPDATE' then raise exception 'NOT_ALLOWED'; end if;
    if new.image_url is null or new.image_url !~ ('^https?://[^/]+/storage/v1/object/public/meal-images/vendors/' || new.vendor_id || '/[A-Za-z0-9_-]+\.(jpg|jpeg|png|webp)$')
      or v_home is not null and not starts_with(new.image_url, v_home || '/') then raise exception 'NOT_ALLOWED'; end if;
    new.approved := false; new.thumb_url := null;
  end if;
  return new;
end $$;
drop policy "Admins and owners manage" on public.vendor_images;
drop policy "Admins and owners manage" on public.vendor_meals;
drop policy "Admins and owners manage" on public.vendor_slots;
drop policy "Admins and owners manage locations" on public.vendor_locations;
do $$ declare t text; begin
  foreach t in array array['vendor_images', 'vendor_meals', 'vendor_slots', 'vendor_locations'] loop
    execute format('create policy "Admins manage" on public.%I to authenticated using (is_admin(auth.uid())) with check (is_admin(auth.uid()))', t);
    execute format('create policy "Kitchens see own" on public.%I for select to authenticated using (vendor_id = get_vendor_id(auth.uid()))', t);
  end loop;
end $$;
create policy "Kitchens add own photos" on public.vendor_images for insert to authenticated with check (vendor_id = get_vendor_id(auth.uid()));
create policy "Kitchens remove own photos" on public.vendor_images for delete to authenticated using (vendor_id = get_vendor_id(auth.uid()));
create policy "Kitchens edit own meals" on public.vendor_meals for update to authenticated using (vendor_id = get_vendor_id(auth.uid())) with check (vendor_id = get_vendor_id(auth.uid()));
create policy "Kitchens add own hours" on public.vendor_slots for insert to authenticated with check (vendor_id = get_vendor_id(auth.uid()));
create policy "Kitchens edit own hours" on public.vendor_slots for update to authenticated using (vendor_id = get_vendor_id(auth.uid())) with check (vendor_id = get_vendor_id(auth.uid()));
drop policy "Kitchens update own vendor" on public.vendors;
create policy "Kitchens update own vendor" on public.vendors for update to authenticated using (id = get_vendor_id(auth.uid())) with check (id = get_vendor_id(auth.uid()));
CREATE OR REPLACE FUNCTION public.kitchen_customers() RETURNS TABLE(id uuid, name text, phone text, area text, added boolean, signed_in boolean, since timestamp with time zone, plans jsonb)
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
      (select a.locality from addresses a where a.user_id = p.id and not exists (select 1 from auth.users u where u.id = p.id and u.last_sign_in_at is not null) and not exists (select 1 from mine join orders o on o.id = mine.id where o.user_id = p.id) order by a.is_default desc nulls last, a.created_at desc limit 1)),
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


-- ------------------------------------------------------------ who reads what
-- Riders see a customer and their orders from the day they deliver until 30 days later. Kitchens see the customers they cook for.
create or replace function public._tifbox_serves(p_customer uuid) returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select exists (select 1 from orders where user_id = p_customer and vendor_id = get_vendor_id(auth.uid()))
    or exists (select 1 from order_deliveries d join orders o on o.id = d.order_id where o.user_id = p_customer and d.vendor_id = get_vendor_id(auth.uid()))
    or exists (select 1 from meals_ledger where user_id = p_customer and vendor_id = get_vendor_id(auth.uid()))
    or exists (select 1 from meals_ledger where user_id = p_customer and delivery_partner_id = auth.uid() and delivery_date >= _tifbox_today() - 30)
    or exists (select 1 from profiles where id = p_customer and role = 'customer' and created_by_id = auth.uid() and get_vendor_id(auth.uid()) is not null)
$$;
create or replace function public._tifbox_rides_order(p_order uuid) returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select exists (select 1 from meals_ledger where order_id = p_order and delivery_partner_id = auth.uid() and delivery_date >= _tifbox_today() - 30)
$$;
drop policy "Riders see assigned orders" on public.orders;
create policy "Riders see assigned orders" on public.orders for select to authenticated using (_tifbox_rides_order(id));
drop policy "Staff see delivery addresses" on public.addresses;
create policy "Staff see delivery addresses" on public.addresses for select to authenticated using (exists (select 1 from meals_ledger m
  where m.address_id = addresses.id and (m.delivery_partner_id = auth.uid() and m.delivery_date >= _tifbox_today() - 30 or m.vendor_id = get_vendor_id(auth.uid()))));

-- Kitchens and riders used to read whole profiles. This view has only the name and number, and for riders what assigning needs.
drop policy "Staff see the people they serve" on public.profiles;
drop policy "Kitchens see delivery partners" on public.profiles;
create view public.people with (security_barrier = true) as
  select id, full_name, phone, role,
    case when role = 'delivery' then is_on_duty end as is_on_duty, case when role = 'delivery' then is_active end as is_active, case when role = 'delivery' then status end as status,
    case when role = 'delivery' then vendor_mapping end as vendor_mapping, case when role = 'delivery' then created_by_id end as created_by_id,
    case when role = 'delivery' then case when created_by_id = auth.uid() then delivery_details else jsonb_build_object('vehicle_type', delivery_details ->> 'vehicle_type') end end as delivery_details
  from public.profiles
  where _tifbox_active() and (id = auth.uid() or is_admin(auth.uid()) or role = 'delivery' and _tifbox_rider_for_me(id, vendor_mapping) or role = 'customer' and _tifbox_serves(id));
comment on view public.people is 'What kitchens and riders may know about the people they work with. Runs with the rights of its owner on purpose: the condition decides.';

-- What a kitchen is paid is between TIFBOX and that kitchen. Customers and riders no longer read these columns.
create view public.order_shares with (security_barrier = true) as
  select id, user_id, plan_id, created_at, status, payment_status, payment_method, amount, wallet_used, quantity, meal_type, customer_address, accepted_at, vendor_id, vendor_price
  from public.orders where is_admin(auth.uid()) or vendor_id = get_vendor_id(auth.uid());
create view public.delivery_shares with (security_barrier = true) as
  select order_id, slot, vendor_id, address_text, accepted_at, created_at, vendor_price from public.order_deliveries where is_admin(auth.uid()) or vendor_id = get_vendor_id(auth.uid());
comment on view public.order_shares is 'Orders with the kitchen''s share. For admins, and for each kitchen its own.';
comment on view public.delivery_shares is 'Lunch or dinner of an order with the kitchen''s share. For admins, and for each kitchen its own.';
revoke all on public.people, public.order_shares, public.delivery_shares from public, anon, authenticated;
grant select on public.people, public.order_shares, public.delivery_shares to authenticated, service_role;
do $$ declare t text; c text; begin
  foreach t in array array['orders', 'order_deliveries'] loop
    execute format('revoke select on public.%I from authenticated', t);
    select string_agg(quote_ident(attname), ', ' order by attnum) into c from pg_attribute where attrelid = format('public.%I', t)::regclass and attnum > 0 and not attisdropped and attname not in ('vendor_price', 'profit');
    execute format('grant select (%s) on public.%I to authenticated', c, t);
  end loop;
end $$;
-- Codes are checked by customer_check_coupon. Nobody needs the list.
drop policy "Users can view coupons" on public.coupons;

-- ------------------------------------------------------------ rights on tables and functions
do $$ declare t record; begin
  for t in select c.oid::regclass as name, c.relname from pg_class c where relnamespace = 'public'::regnamespace and relkind = 'r' loop
    execute format('revoke all on %s from anon', t.name);
    execute format('revoke maintain, truncate, references, trigger on %s from authenticated', t.name);
    -- Blocked accounts are shut out of everything that is not public.
    if t.relname not in ('profiles', 'plans', 'plan_prices', 'zones', 'zone_areas', 'system_settings', 'meal_category_settings', 'vendors', 'vendor_locations', 'vendor_meals', 'vendor_slots', 'vendor_images', 'vendor_plans') then
      execute format('create policy "Blocked accounts are shut out" on %s as restrictive for all to authenticated using ((select _tifbox_active())) with check ((select _tifbox_active()))', t.name);
    end if;
  end loop;
end $$;
create policy "Blocked accounts change nothing" on public.profiles as restrictive for update to authenticated using ((select _tifbox_active())) with check (true);
-- What visitors see: plans and kitchens, as in a shop window. Not who runs a kitchen or their number.
grant select on public.plans, public.plan_prices, public.zones, public.zone_areas, public.meal_category_settings, public.vendor_locations, public.vendor_meals, public.vendor_slots, public.vendor_images, public.vendor_plans to anon;
grant select (key, value) on public.system_settings to anon;
do $$ declare c text; begin
  for c in select attname from pg_attribute where attrelid = 'public.vendors'::regclass and attnum > 0 and not attisdropped loop execute format('revoke select (%I) on public.vendors from anon', c); end loop;
end $$;
grant select (id, name, business_name, kitchen_name, slug, logo_url, banner_url, description, is_active, is_approved, is_verified, is_veg, cuisine, area, rating, rating_count, eta, starting_price, active_slots, business_type, deleted_at) on public.vendors to anon;
-- Orders, meals and money are written by functions only, also for admins. A stolen admin session cannot rewrite the books.
revoke insert, update, delete on public.orders, public.meals_ledger, public.payments, public.cash_collections, public.wallet_transactions, public.credit_transactions, public.credit_approvals,
  public.user_credits, public.user_monthly_pay_later_credits, public.order_status_logs, public.order_vendor_assignments, public.order_deliveries, public.meal_history, public.tiffin_handover_events, public.referrals from authenticated;
revoke update, delete on public.audit_logs from authenticated;
revoke delete on public.profiles, public.subscriptions, public.duty_sessions, public.tiffin_handovers from authenticated;
revoke all on all sequences in schema public from anon, authenticated;

alter function public._tifbox_inner_allocate_user_monthly_credits(uuid) set search_path = public, pg_temp;
alter function public._tifbox_inner_admin_grant_and_schedule_credit(uuid, uuid, integer, date, text, text) set search_path = public, pg_temp;
alter function public._tifbox_inner_admin_settle_credit(uuid, numeric, text, text) set search_path = public, pg_temp;
alter function public.admin_adjust_monthly_credits(uuid, integer) set search_path = public, pg_temp;
alter function public.admin_handle_credit_request(uuid, credit_request_status, text) set search_path = public, pg_temp;
alter function public.admin_settle_pay_later_order(uuid, numeric, text, text) set search_path = public, pg_temp;

-- ------------------------------------------------------------ files
create or replace function public._tifbox_may_upload(p_bucket text, p_name text) returns boolean language plpgsql stable security definer set search_path = public, pg_temp as $$
declare v_part text[] := string_to_array(p_name, '/'); v_kitchen uuid;
begin
  if auth.uid() is null or not _tifbox_active() or cardinality(v_part) <> 3 or v_part[3] !~ '^[A-Za-z0-9_-]{1,80}\.(jpg|jpeg|png|webp)$' then return false; end if;
  if p_bucket = 'payment-proofs' then
    return v_part[1] = auth.uid()::text
      and exists (select 1 from orders where id::text = v_part[2] and user_id = auth.uid() and payment_method = 'upi' and payment_status::text = 'PENDING' and _tifbox_rank(status::text) <> 9)
      and (select count(*) from storage.objects where bucket_id = p_bucket and starts_with(name, v_part[1] || '/' || v_part[2] || '/')) < 10;
  elsif p_bucket = 'meal-images' then
    v_kitchen := get_vendor_id(auth.uid());
    return v_kitchen is not null and v_part[1] = 'vendors' and v_part[2] = v_kitchen::text and (select count(*) from storage.objects where bucket_id = p_bucket and starts_with(name, 'vendors/' || v_kitchen || '/')) < 200;
  end if;
  return false;
end $$;
drop policy "Customers upload payment proofs" on storage.objects;
drop policy "Kitchens upload own photos" on storage.objects;
drop policy "Public Access Meal Images" on storage.objects;
create policy "Customers upload payment proofs" on storage.objects for insert to authenticated with check (bucket_id = 'payment-proofs' and _tifbox_may_upload(bucket_id, name));
create policy "Kitchens upload own photos" on storage.objects for insert to authenticated with check (bucket_id = 'meal-images' and _tifbox_may_upload(bucket_id, name));
-- Showing a photo by its address needs no rule in a public folder. This one is only about listing the folder.
create policy "Kitchens list own photos" on storage.objects for select to authenticated using (bucket_id = 'meal-images' and starts_with(name, 'vendors/' || get_vendor_id(auth.uid()) || '/'));

-- ------------------------------------------------------------ contact form
alter table public.support_tickets add column if not exists sender text;
comment on column public.support_tickets.sender is 'A scrambled mark of the sending computer that changes every day. Only for limits.';
create index if not exists idx_tickets_created on public.support_tickets (created_at);
create or replace function public.submit_support_ticket(p_name text, p_contact text, p_topic text, p_message text, p_source text default 'website', p_website text default '') returns text
  language plpgsql security definer set search_path = public, pg_temp as $$
declare v uuid; h jsonb := coalesce(nullif(current_setting('request.headers', true), ''), '{}')::jsonb; v_ip text; v_sender text; v_since timestamptz := now() - interval '1 hour';
begin
  if coalesce(p_website, '') <> '' then return 'OK'; end if;
  v_ip := coalesce(h ->> 'cf-connecting-ip', nullif(trim(split_part(h ->> 'x-forwarded-for', ',', 1)), ''));
  v_sender := coalesce(auth.uid()::text, case when v_ip is not null then md5(v_ip || _tifbox_today()) end);
  if (select count(*) from support_tickets where lower(contact) = lower(trim(p_contact)) and created_at > v_since) >= 3
    or v_sender is not null and (select count(*) from support_tickets where sender = v_sender and created_at > v_since) >= 5
    or (select count(*) from support_tickets where created_at > v_since) >= 300 then raise exception 'TOO_MANY'; end if;
  insert into support_tickets (user_id, name, contact, topic, message, source, sender)
  values (auth.uid(), trim(p_name), trim(p_contact), p_topic, trim(p_message), p_source, v_sender) returning id into v;
  return upper(left(v::text, 8));
end $$;

-- ------------------------------------------------------------ who may call which function
create or replace function public._tifbox_version() returns text language sql immutable set search_path = public, pg_temp as $$ select '20261229120000' $$;
do $$ declare f record; begin
  for f in select p.oid::regprocedure as sig, p.proname, p.prorettype = 'trigger'::regtype as is_trigger from pg_proc p
    where pronamespace = 'public'::regnamespace and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e') loop
    execute format('revoke all on function %s from public', f.sig);
    -- Triggers run without this right.
    if f.is_trigger then execute format('revoke all on function %s from anon, authenticated', f.sig); end if;
    -- is_admin, get_vendor_id and is_location_owner are named in the rules of public tables, so visitors must be able to run them.
    if f.proname not in ('is_admin', 'get_vendor_id', 'is_location_owner', 'prepare_phone_sign_in', 'submit_support_ticket') then execute format('revoke all on function %s from anon', f.sig); end if;
  end loop;
end $$;
revoke all on function public._tifbox_end_sessions(uuid), public._tifbox_may_manage(uuid), public._tifbox_password_problem(text, text), public._tifbox_my_handover(uuid), public._tifbox_phone_taken(text), public._tifbox_version() from anon, authenticated;
grant execute on function public.is_admin(uuid), public.get_vendor_id(uuid), public.is_location_owner(uuid, uuid), public.submit_support_ticket(text, text, text, text, text, text) to anon, authenticated;
grant execute on function public._tifbox_active(), public._tifbox_owner(), public._tifbox_works_with(uuid), public._tifbox_rides_order(uuid), public._tifbox_may_upload(text, text), public._tifbox_today() to authenticated;
grant execute on function public._tifbox_name(text), public._tifbox_phone(text), public._tifbox_rank(text), public._tifbox_email_ok(text), public.kitchen_reviews(uuid), public.calculate_distance(numeric, numeric, numeric, numeric) to authenticated;
grant execute on function public.admin_create_user(text, text, text, text), public.admin_reset_password(uuid, text), public.admin_block_user(uuid, text), public.admin_unblock_user(uuid), public.confirm_handover_receipt(uuid), public.confirm_handover_return(uuid, integer) to authenticated;
grant execute on all functions in schema public to service_role;
notify pgrst, 'reload schema';
