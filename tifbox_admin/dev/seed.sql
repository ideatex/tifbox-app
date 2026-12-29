-- DEVELOPMENT ONLY. Invented people and kitchens. Never run this on the live project.
do $$ begin if inet_server_addr() is not null and host(inet_server_addr()) not in ('127.0.0.1', '::1') then raise exception 'Local database only'; end if; end $$;
set search_path = public, extensions; set client_min_messages = warning;
truncate system_settings, credit_transactions, credit_approvals, user_credits, user_credit_settings, user_monthly_pay_later_credits, monthly_credits, support_tickets, notifications, audit_logs, wallet_transactions, meal_ratings, cash_collections, payments, order_vendor_assignments, order_status_logs, tiffin_handover_events, tiffin_handovers, duty_sessions, meals_ledger, subscriptions, orders, coupons, vendor_payouts, vendor_images, vendor_slots, vendor_meals, vendor_prices, referrals, addresses, plan_prices, zone_areas, zones cascade;
delete from vendors; delete from auth.identities; delete from auth.users; delete from profiles;
delete from plans a using plans b where a.type = b.type and a.name in ('Weekly Basic', 'Monthly Premium') ;
delete from plans where type = 'trial' and price = 99 or name = 'Festival';
update plans set meal_prices = '{"STUDENT": 599, "OFFICE": 609, "HEALTHY": 619}' where name = 'Weekly One-Time';

create function pg_temp.person(n int, mail text, nm text, r text, ph text) returns uuid language plpgsql as $$
declare i uuid := ('a0000000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid;
begin
  insert into auth.users (instance_id, id, aud, role, email, phone, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at)
  values ('00000000-0000-0000-0000-000000000000', i, 'authenticated', 'authenticated', mail, null, crypt('Tifbox-dev-1', gen_salt('bf', 4)), now(), jsonb_build_object('role', r), jsonb_build_object('full_name', nm), now() - (n || ' days')::interval);
  update profiles set phone = ph, status = 'active', created_at = now() - (n || ' days')::interval where id = i;
  -- Customers order only with a number they proved with a code.
  if r = 'customer' then update auth.users set phone = '91' || ph, phone_confirmed_at = now() where id = i; end if;
  return i;
end $$;
select pg_temp.person(1, 'admin@dev.local', 'Meera Rathore', 'admin', '9800000001');
update profiles set super_admin = true where email = 'admin@dev.local';
select pg_temp.person(10 + n, 'rider' || n || '@dev.local', (array['Ramesh Kumar', 'Imran Khan', 'Suresh Meena'])[n], 'delivery', '980000001' || n) from generate_series(1, 3) n;
select pg_temp.person(20 + n, 'kitchen' || n || '@dev.local', (array['Annapurna Rasoi', 'Maa Ki Rasoi', 'Pink City Tiffins', 'Healthy Handi', 'Shree Bhojanalaya'])[n], 'vendor', '980000002' || n) from generate_series(1, 5) n;
select pg_temp.person(30 + n, 'customer' || n || '@dev.local', (array['Aarav Sharma','Diya Agarwal','Kabir Singh','Ananya Joshi','Rohan Mehta','Isha Gupta','Vihaan Jain','Sara Khan','Arjun Verma','Priya Nair','Dev Choudhary','Neha Bansal','Yash Soni','Riya Kapoor','Manav Goyal','Tara Saxena'])[n], 'customer', '98000001' || lpad(n::text, 2, '0')) from generate_series(1, 16) n;
update profiles set is_on_duty = true, max_active_orders = 5 where role = 'delivery' and email <> 'rider3@dev.local';

insert into zones (id, name) values ('10000000-0000-4000-8000-000000000001', 'South Jaipur'), ('10000000-0000-4000-8000-000000000002', 'West Jaipur');
insert into zone_areas (zone_id, area_name, pincode) values ('10000000-0000-4000-8000-000000000001', 'Malviya Nagar', '302017'), ('10000000-0000-4000-8000-000000000001', 'Jagatpura', '302017'), ('10000000-0000-4000-8000-000000000002', 'Vaishali Nagar', '302021'), ('10000000-0000-4000-8000-000000000002', 'C-Scheme', '302001');
delete from vendors;
insert into vendors (id, profile_id, name, business_name, kitchen_name, contact_name, phone, email, is_active, is_approved, is_verified, is_veg, cuisine, area, description, slug, active_slots, business_type)
select ('b0000000-0000-4000-8000-00000000000' || n)::uuid, ('a0000000-0000-4000-8000-00000000002' || n)::uuid, k, k, k, (array['Sunita Devi', 'Kamla Sharma', 'Mohit Saini', 'Dr. Pallavi Rao', 'Gopal Lal'])[n], '980000002' || n, 'kitchen' || n || '@dev.local', n < 5, n < 5, n < 3, n <> 3, (array['Rajasthani', 'North Indian', 'North Indian', 'Healthy', 'Rajasthani'])[n], (array['Malviya Nagar', 'Vaishali Nagar', 'Jagatpura', 'C-Scheme', 'Malviya Nagar'])[n], 'Daily tiffin cooked at home.', 'dev-kitchen-' || n, array['Lunch', 'Dinner'], 'kitchen'
from unnest(array['Annapurna Rasoi', 'Maa Ki Rasoi', 'Pink City Tiffins', 'Healthy Handi', 'Shree Bhojanalaya']) with ordinality x(k, n);
delete from vendor_locations;
insert into vendor_locations (id, vendor_id, name, address_line1, city, pincode, locality, geo_lat, geo_lng, active, is_default, serviceable_radius, zone_id)
select ('c0000000-0000-4000-8000-00000000000' || n)::uuid, ('b0000000-0000-4000-8000-00000000000' || n)::uuid, 'Main Kitchen', n || ' Gaurav Path', 'Jaipur', '302017', 'Malviya Nagar', 26.8530 + n * .004, 75.8050 + n * .003, n < 5, true, 9000, '10000000-0000-4000-8000-000000000001' from generate_series(1, 5) n;
insert into vendor_slots (vendor_id, slot_name, start_time, end_time, active) select id, s, case s when 'Lunch' then '12:30'::time else '19:30' end, case s when 'Lunch' then '13:30'::time else '20:30' end, true from vendors, unnest(array['Lunch', 'Dinner']) s;
insert into vendor_meals (vendor_id, meal_type, title, description, price, is_veg, calories, active) select v.id, m, initcap(m) || ' Thali', (array['3 phulka, dal, sabzi, rice', '4 ghee phulka, paneer, dal fry, jeera rice, curd', 'Millet roti, sprouts, grilled sabzi'])[o], (array[80, 90, 100])[o], v.is_veg, (array[620, 780, 480])[o], true from vendors v, unnest(array['STUDENT', 'OFFICE', 'HEALTHY']) with ordinality x(m, o);
insert into vendor_images (vendor_id, type, image_url, approved) select id, 'gallery', 'http://127.0.0.1:5191/icon-180.png', false from vendors where is_active limit 2;
insert into addresses (id, user_id, type, details, locality, city, pincode, latitude, longitude, is_default)
select ('d0000000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid, ('a0000000-0000-4000-8000-0000000000' || (30 + n))::uuid, 'Home', (40 + n) || ' Gaurav Path, Sector ' || (n % 9 + 1), 'Malviya Nagar', 'Jaipur', '302017', 26.8540 + n * .0007, 75.8060 + n * .0005, true from generate_series(1, 16) n;
insert into coupons (code, discount_type, value, min_amount, max_discount, usage_limit, used_count, expiry_date) values ('WELCOME50', 'flat', 50, 300, null, 100, 0, now() + interval '30 days'), ('FEST10', 'percentage', 10, 500, 150, null, 0, now() + interval '5 days'), ('OLD25', 'flat', 25, 0, null, 10, 3, now() - interval '3 days');

-- Orders go through the same function as the app.
create function pg_temp.as_(u uuid) returns void language sql as $$ select set_config('request.jwt.claims', jsonb_build_object('sub', u, 'role', 'authenticated')::text, false) $$;
do $$
declare n int; q record; kitchen uuid; cust uuid; oid uuid; days int; kinds text[] := array['weekly', 'monthly', 'trial', 'weekly']; per int; back int; m record; admin uuid := 'a0000000-0000-4000-8000-000000000001'; total numeric;
begin
  perform set_config('request.jwt.claims', '', false);
  for n in 1..14 loop
    cust := ('a0000000-0000-4000-8000-0000000000' || (30 + n))::uuid; kitchen := ('b0000000-0000-4000-8000-00000000000' || (n % 4 + 1))::uuid; oid := ('e0000000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid;
    oid := (lpad(to_hex(n * 268435 + 305419896), 8, '0') || substr(oid::text, 9))::uuid;
    per := case when n % 3 = 0 then 2 else 1 end;
    select * into q from customer_plan_quotes(kitchen, 'OFFICE', 26.855, 75.807, 'Malviya Nagar, Jaipur, 302017') where plan_type::text = kinds[n % 4 + 1] order by (meals_per_day = per) desc limit 1;
    perform set_config('request.jwt.claims', jsonb_build_object('sub', cust, 'role', 'authenticated')::text, false);
    perform customer_place_order(oid, kitchen, q.plan_id, 'OFFICE', case q.meals_per_day when 2 then '{lunch,dinner}'::text[] else '{lunch}'::text[] end, (now() at time zone 'Asia/Kolkata')::date + 1, ('d0000000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid, q.price, q.price);
    perform set_config('request.jwt.claims', jsonb_build_object('sub', admin, 'role', 'authenticated')::text, false);
    back := case when n <= 11 then 1 + n % 5 else 0 end;
    if back > 0 then
      -- Move older orders into the past, then deliver what is due.
      update meals_ledger set delivery_date = delivery_date - back where order_id = oid;
      update orders set start_date = start_date - back, created_at = created_at - make_interval(days => back + 1) where id = oid;
      update subscriptions set start_date = start_date - make_interval(days => back), expiry_date = expiry_date - make_interval(days => back) where order_id = oid;
      if n not in (4, 9) then perform admin_override_order_assignment(oid, kitchen, ('a0000000-0000-4000-8000-00000000001' || (n % 2 + 1))::uuid, null); end if;
      for m in select id, delivery_date, slot from meals_ledger where order_id = oid and delivery_date <= (now() at time zone 'Asia/Kolkata')::date order by delivery_date, slot loop
        perform panel_set_meal_status(m.id, 'ACCEPTED');
        if m.delivery_date < (now() at time zone 'Asia/Kolkata')::date then
          perform panel_set_meal_status(m.id, 'OUT_FOR_DELIVERY'); perform panel_set_meal_status(m.id, 'DELIVERED');
          select due into total from admin_order_money(oid);
          if total > 0 and n % 5 <> 0 then
            perform set_config('request.jwt.claims', jsonb_build_object('sub', (select coalesce(delivery_partner_id, admin) from meals_ledger where id = m.id), 'role', 'authenticated')::text, false);
            begin perform submit_cash_collection(m.id, total); exception when others then null; end;
            update cash_collections set collected_at = m.delivery_date + time '08:00', created_at = m.delivery_date + time '08:00' where meal_id = m.id;
            perform set_config('request.jwt.claims', jsonb_build_object('sub', admin, 'role', 'authenticated')::text, false);
          end if;
        elsif n % 2 = 0 then perform panel_set_meal_status(m.id, 'PREPARING'); end if;
      end loop;
    end if;
  end loop;
  insert into meal_ratings (meal_id, user_id, rating, feedback) select distinct on (user_id) id, user_id, 3 + (extract(day from delivery_date)::int % 3), 'Dal was good, rotis arrived a little cold.' from meals_ledger where upper(status::text) = 'DELIVERED' limit 6;
end $$;
insert into duty_sessions (delivery_partner_id, vendor_id, date, start_time, status, start_odometer_km) values ('a0000000-0000-4000-8000-000000000011', 'b0000000-0000-4000-8000-000000000001', current_date, now() - interval '3 hours', 'ON_DUTY', 12040);
insert into tiffin_handovers (vendor_id, delivery_partner_id, date, slot, received_count, returned_count, status) values ('b0000000-0000-4000-8000-000000000001', 'a0000000-0000-4000-8000-000000000011', current_date, 'morning', 14, 9, 'return_pending');
insert into support_tickets (user_id, name, contact, topic, message, source) values ('a0000000-0000-4000-8000-000000000031', 'Aarav Sharma', '9800000101', 'delivery', 'My lunch came 40 minutes late today. Please check.', 'app'), (null, 'Kavita Mathur', 'kavita@example.com', 'bulk', 'We need lunch for 40 people on 5 January.', 'website');
insert into vendor_payouts (vendor_id, amount, payment_date, reference_id, notes) values ('b0000000-0000-4000-8000-000000000002', 2400, current_date - 3, 'UTR-DEV-1', 'Week 51');
insert into referrals (referrer_id, referee_id, reward_amount, status) values ('a0000000-0000-4000-8000-000000000031', 'a0000000-0000-4000-8000-000000000034', 99, 'pending');
insert into user_credit_settings (user_id, is_enabled, monthly_limit) values ('a0000000-0000-4000-8000-000000000045', true, 10);
insert into user_monthly_pay_later_credits (user_id, month, year, credit_limit, used_credits, available_credits) values ('a0000000-0000-4000-8000-000000000045', extract(month from now()), extract(year from now()), 10, 0, 10) on conflict do nothing;
insert into orders (user_id, plan_id, vendor_id, amount, status, order_type, payment_status, credit_request_status, payment_method) select 'a0000000-0000-4000-8000-000000000045', id, 'b0000000-0000-4000-8000-000000000001', 80, 'pending', 'CREDIT', 'PENDING', 'PENDING', 'credit' from plans where type = 'trial' limit 1;
insert into system_settings (key, value) values ('morningCutoff', '"09:00"'), ('eveningCutoff', '"17:00"'), ('holdCutoff', '"08:00"'), ('eveningHoldCutoff', '"16:00"'), ('maxHoldDays', '2'), ('planValidity', '40'), ('codEnabled', 'true'), ('upiEnabled', 'true'), ('maintenanceMode', 'false') on conflict (key) do update set value = excluded.value;
select set_config('request.jwt.claims', '', false) is null as done;
update vendors set upi_id = 'annapurna@okaxis', upi_name = 'Annapurna Rasoi' where id = 'b0000000-0000-4000-8000-000000000001';
