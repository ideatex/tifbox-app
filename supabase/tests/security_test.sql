-- Attacks, and what must still work. Everything is rolled back.
\set ON_ERROR_STOP on
begin;
create function pg_temp.fails(q text, who uuid, r text default 'authenticated') returns boolean language plpgsql as $$ begin
  perform set_config('request.jwt.claims', json_build_object('sub', who, 'role', r, 'user_metadata', json_build_object('role', 'admin'))::text, true);
  execute 'set local role ' || r; begin execute q; exception when others then reset role; return true; end; reset role; return false; end $$;
create function pg_temp.sees(q text, who uuid) returns bigint language plpgsql as $$ declare n bigint; begin
  perform set_config('request.jwt.claims', json_build_object('sub', who, 'role', 'authenticated', 'user_metadata', json_build_object('role', 'admin'))::text, true);
  set local role authenticated; execute 'select count(*) from (' || q || ') x' into n; reset role; return n; end $$;
create function pg_temp.t(ok boolean, name text) returns text language sql as $$ select case when ok then 'ok   ' else 'FAIL ' end || name $$;
insert into auth.users (id, instance_id, aud, role, email, raw_app_meta_data, raw_user_meta_data) values ('d1000000-0000-4000-8000-000000000001', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'attacker@dev.local', '{}', '{"full_name":"Eve Attack","role":"admin"}');
select pg_temp.t(role = 'customer', 'signing up "as admin" makes a customer') from profiles where id = 'd1000000-0000-4000-8000-000000000001';
\set me '\'d1000000-0000-4000-8000-000000000001\'::uuid'
select pg_temp.t(pg_temp.fails('delete from profiles where id = auth.uid()', :me), 'nobody deletes their own profile');
select pg_temp.t(pg_temp.fails($$insert into profiles (id, full_name, email, role) values (gen_random_uuid(), 'X', 'x@x.in', 'admin')$$, :me), 'nobody adds a profile');
select pg_temp.t(pg_temp.fails($$update profiles set role = 'admin' where id = auth.uid()$$, :me), 'nobody raises their own role');
select pg_temp.t(pg_temp.sees('select 1 from profiles', :me) = 1, 'a token that says admin shows only the own profile');
select pg_temp.t(pg_temp.sees('select 1 from orders', :me) = 0, 'and no orders');
select pg_temp.t(pg_temp.fails($q$do $x$ begin update vendors set business_name = 'Mine'; if not found then raise 'none'; end if; end $x$$q$, :me), 'and changes no kitchen');
select pg_temp.t(pg_temp.fails($$select internal_handle_admin_auth_insertion(gen_random_uuid(), 'e@e.in', 'pw', '{"role":"admin"}'::jsonb)$$, null, 'anon'), 'a visitor cannot make a login');
select pg_temp.t(pg_temp.fails($$select admin_create_delivery_partner('e@e.in', 'pw', 'E', '9800000999', 'bike', 'x')$$, null, 'anon'), 'a visitor cannot make a rider');
select pg_temp.t(pg_temp.fails($$select admin_create_delivery_partner('e@e.in', 'pw', 'E', '9800000999', 'bike', 'x')$$, :me), 'a customer cannot make a rider');
select pg_temp.t(pg_temp.fails($$select vendor_bulk_update_meal_status(gen_random_uuid(), current_date, 'both', 'DELIVERED', null)$$, :me), 'a customer cannot mark meals delivered');
select pg_temp.t(pg_temp.sees('select 1 from vendor_prices', :me) = 0, 'what kitchens are paid is private');
select o.id as ord, o.user_id as cust, v.profile_id as kit, o.vendor_id as kid from orders o join vendors v on v.id = o.vendor_id where exists (select 1 from meals_ledger where order_id = o.id and vendor_id = v.id) and o.payment_status::text <> 'PAID' limit 1 \gset
select pg_temp.t(pg_temp.sees(format('select 1 from orders where id = %L', :'ord'), :'kit') = 1, 'a kitchen sees its order');
select pg_temp.t(pg_temp.fails(format($q$do $x$ begin update orders set payment_status = 'PAID' where id = %L; if not found then raise 'none'; end if; end $x$$q$, :'ord'), :'kit'), 'but cannot mark it paid');
select pg_temp.t(pg_temp.fails(format($q$do $x$ begin delete from meals_ledger where order_id = %L; if not found then raise 'none'; end if; end $x$$q$, :'ord'), :'kit'), 'nor delete its meals');
select pg_temp.t(pg_temp.fails(format($$insert into orders (user_id, vendor_id, amount) values (%L, %L, 1)$$, :me, :'kid'), :'kit'), 'nor place an order for a stranger');
select pg_temp.t(pg_temp.sees(format('select 1 from vendors where id = %L', :'kid'), :'cust') = 1, 'a customer sees the kitchen of the order');
select pg_temp.t(pg_temp.sees('select 1 from vendor_locations l join vendors v on v.id = l.vendor_id where l.active and v.is_active', :'cust') > 0, 'and the kitchens around');
select pg_temp.t(pg_temp.sees('select 1 from vendor_images where not approved', :'cust') = 0, 'but no photo that is not approved');
select pg_temp.t(pg_temp.fails($q$do $x$ begin delete from cash_collections; if not found then raise 'none'; end if; end $x$$q$, (select delivery_partner_id from cash_collections limit 1)), 'a rider cannot remove a cash record');
-- Another main address does not move meals that have their own address.
select count(*) as n from meals_ledger where order_id = :'ord' and address_id is not null \gset
insert into addresses (user_id, type, details, locality, city, pincode, latitude, longitude, is_default) values (:'cust', 'Work', 'New main address', 'C Scheme', 'Jaipur', '302001', 26.9, 75.8, false) returning id as adr \gset
update addresses set is_default = (id = :'adr') where user_id = :'cust';
select pg_temp.t(not exists (select 1 from meals_ledger where order_id = :'ord' and address_id = :'adr') or :n = 0, 'a new main address does not move ordered meals');
-- Messages: both ways of writing them.
do $$ begin if exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'notifications' and column_name = 'is_read') then
  insert into notifications (user_id, title, message, type) values ('d1000000-0000-4000-8000-000000000001', 'Old way', 'Hello', 'subscription_hold');
  insert into notifications (user_id, kind, title, body) values ('d1000000-0000-4000-8000-000000000001', 'offer', 'New way', 'Hi');
  if (select count(*) from notifications where user_id = 'd1000000-0000-4000-8000-000000000001' and body = message and not is_read and read_at is null and kind in ('general', 'offer')) <> 2 then raise exception 'messages differ'; end if;
  update notifications set is_read = true where title = 'Old way'; update notifications set read_at = now() where title = 'New way';
  if (select count(*) from notifications where user_id = 'd1000000-0000-4000-8000-000000000001' and is_read and read_at is not null) <> 2 then raise exception 'read marks differ'; end if;
end if; end $$;
select 'ok   old and new messages are the same';
rollback;
