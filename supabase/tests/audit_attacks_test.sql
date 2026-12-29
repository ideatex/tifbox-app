-- Security audit: each line is an attack or a right that must stay. Run on a LOCAL database with freshly loaded sample data.
-- "ok" means the attack was stopped, or the allowed thing still works. Everything is rolled back.
begin;
create function pg_temp.ok(p boolean, what text) returns text language sql as $$ select case when coalesce(p, false) then 'ok   ' else 'FAIL ' end || what $$;
create function pg_temp.a(n int) returns uuid language sql as $$ select ('a0000000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
create function pg_temp.v(n int) returns uuid language sql as $$ select ('b0000000-0000-4000-8000-00000000000' || n)::uuid $$;
create function pg_temp.o(n int) returns uuid language sql as $$ select ('e1000000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
create function pg_temp.d(n int) returns uuid language sql as $$ select ('d1000000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
create function pg_temp.today() returns date language sql as $$ select (now() at time zone 'Asia/Kolkata')::date $$;
-- Runs one statement as that person (null: a visitor) through the same roles as the API. Gives the first value, "done N" for changed rows, or the refusal.
create function pg_temp.as_who(who uuid, q text) returns text language plpgsql as $$
declare r text; n int;
begin
  perform set_config('request.jwt.claims', case when who is null then '{"role":"anon"}' else jsonb_build_object('sub', who, 'role', 'authenticated', 'iss', 'https://x.supabase.co/auth/v1')::text end, true);
  if who is null then set local role anon; else set local role authenticated; end if;
  begin if q ~* '^\s*(select|with)' then execute q into r; else execute q; get diagnostics n = row_count; r := 'done ' || n; end if;
  exception when others then r := 'refused: ' || sqlerrm; end;
  reset role; perform set_config('request.jwt.claims', '', true); return coalesce(r, 'null');
end $$;
-- True when the statement was refused or changed nothing.
create function pg_temp.stopped(who uuid, q text) returns boolean language sql as $$ select pg_temp.as_who(who, q) ~ '^(refused|done 0)' $$;
create function pg_temp.place(n int, by_ text, price numeric, plan text default 'weekly', meals int default 7, start int default 1, who int default 31, wallet boolean default false, pay numeric default null) returns text language sql as $$
  select pg_temp.as_who(pg_temp.a(who), format('select customer_place_order(%L, %L, %L, ''STUDENT'', %L, %L, %L, %s, %s, null, %L, null, %L)', pg_temp.o(n), pg_temp.v(1), (select id from plans where type::text = plan and meals_count = meals),
    case when meals in (14, 60) then '{lunch,dinner}' else '{lunch}' end, pg_temp.today() + start, pg_temp.d(1), price, coalesce(pay, price), wallet, by_)) $$;
create function pg_temp.meal(n int) returns uuid language sql as $$ select id from meals_ledger where order_id = pg_temp.o(n) order by delivery_date, id limit 1 $$;
create function pg_temp.pay(n int) returns text language sql as $$ select payment_status::text from orders where id = pg_temp.o(n) $$;

update auth.users set phone = '91' || (select phone from profiles where id = auth.users.id), phone_confirmed_at = now() where id = pg_temp.a(31);
insert into addresses (id, user_id, type, details, locality, city, pincode, latitude, longitude) select pg_temp.d(1), pg_temp.a(31), 'Home', '1 Test Road', 'Malviya Nagar', 'Jaipur', '302017', l.geo_lat, l.geo_lng from vendor_locations l where l.vendor_id = pg_temp.v(1) limit 1;
update vendors set upi_id = 'k1@upi', upi_name = 'K One' where id = pg_temp.v(1);
select price as wk from customer_plan_quotes(pg_temp.v(1), 'STUDENT', (select latitude from addresses where id = pg_temp.d(1)), (select longitude from addresses where id = pg_temp.d(1)), 'Malviya Nagar, Jaipur, 302017') where plan_type::text = 'weekly' and meals_per_day = 1 \gset

select '--- money';
select pg_temp.ok(pg_temp.place(1, 'upi', :wk) like '%order_id%', 'a UPI order can be placed');
update meals_ledger set delivery_partner_id = pg_temp.a(11) where order_id = pg_temp.o(1); update orders set delivery_partner_id = pg_temp.a(11) where id = pg_temp.o(1);
select pg_temp.as_who(pg_temp.a(11), format('select submit_cash_collection(%L, 0)', pg_temp.meal(1))) as x \gset
select pg_temp.ok(pg_temp.pay(1) = 'PENDING', 'a rider cannot turn an unpaid UPI order into a paid one with a ₹0 collection');
select pg_temp.ok((select status::text from meals_ledger where id = pg_temp.meal(1)) <> 'DELIVERED', 'nor mark its meal delivered that way');
select pg_temp.ok(pg_temp.place(2, 'cod', :wk) like '%order_id%', 'a cash order can be placed');
update meals_ledger set delivery_partner_id = pg_temp.a(11) where order_id = pg_temp.o(2);
select pg_temp.ok(pg_temp.stopped(pg_temp.a(11), format('select panel_set_meal_status(%L, ''DELIVERED'')', pg_temp.meal(2))), 'a rider cannot mark tomorrow''s meal delivered today');
select pg_temp.ok(pg_temp.stopped(pg_temp.a(21), format('select panel_set_meal_status(%L, ''DELIVERED'')', pg_temp.meal(2))), 'nor can the kitchen');
update meals_ledger set delivery_date = pg_temp.today() where id = pg_temp.meal(2);
select pg_temp.meal(2) as m2 \gset
savepoint a;
update meals_ledger set status = 'CANCELLED' where id = :'m2'; update orders set payment_status = 'PAID' where id = pg_temp.o(2);
select pg_temp.as_who(pg_temp.a(11), format('select submit_cash_collection(%L, 0)', :'m2')) as x \gset
select pg_temp.ok((select status::text from meals_ledger where id = :'m2') = 'CANCELLED', 'a cancelled meal cannot be turned into a delivered one');
rollback to a;
select pg_temp.ok(pg_temp.stopped(pg_temp.a(12), format('select submit_cash_collection(%L, 1)', :'m2')), 'another rider cannot record cash');
select pg_temp.ok(pg_temp.stopped(pg_temp.a(11), format('select submit_cash_collection(%L, -5)', :'m2')) and pg_temp.stopped(pg_temp.a(11), format('select submit_cash_collection(%L, 99999)', :'m2')), 'negative and too large amounts are refused');
select pg_temp.ok(not pg_temp.stopped(pg_temp.a(11), format('select submit_cash_collection(%L, %s)', :'m2', :wk)) and pg_temp.pay(2) = 'PAID', 'the rider of the meal can record the cash, and the order is paid');
select pg_temp.ok(pg_temp.stopped(pg_temp.a(1), format('update profiles set wallet_balance = 5000 where id = %L', pg_temp.a(31))), 'even an admin cannot set a wallet balance without a record of it');
select pg_temp.ok(pg_temp.stopped(pg_temp.a(1), 'delete from cash_collections') and pg_temp.stopped(pg_temp.a(1), 'delete from wallet_transactions') and pg_temp.stopped(pg_temp.a(1), 'update orders set payment_status = ''PAID'''), 'nor erase or change money records directly');
select pg_temp.ok(not pg_temp.stopped(pg_temp.a(1), format('select admin_adjust_wallet(%L, 10, ''credit'', ''Test'')', pg_temp.a(31))), 'an admin can change the wallet through the recorded function');
select pg_temp.ok(pg_temp.stopped(pg_temp.a(31), format('update orders set amount = 1 where id = %L', pg_temp.o(1))) and pg_temp.stopped(pg_temp.a(31), format('update subscriptions set remaining_meals = 99 where order_id = %L', pg_temp.o(1)))
  and pg_temp.stopped(pg_temp.a(31), format('update meals_ledger set vendor_id = %L where order_id = %L', pg_temp.v(2), pg_temp.o(1))), 'a customer cannot change amount, meals left or kitchen of an order');
select pg_temp.ok(pg_temp.place(3, 'cod', 1) like 'refused%', 'an order with another price is refused');
select pg_temp.ok((select count(*) from generate_series(10, 25) i where pg_temp.place(i, 'cod', :wk) like '%order_id%') < 12, 'one customer cannot flood kitchens with orders');

select '--- identity';
select pg_temp.ok(pg_temp.as_who(null, format('select is_admin(%L)', pg_temp.a(1))) <> 'true', 'a visitor cannot find out who is an admin');
select pg_temp.ok(pg_temp.as_who(null, format('select get_vendor_id(%L)', pg_temp.a(21))) !~ '^b', 'nor who owns a kitchen');
select pg_temp.ok(pg_temp.stopped(pg_temp.a(31), $$select _tifbox_phone_taken('9800000032')$$), 'a customer cannot ask which numbers have an account');
insert into auth.users (instance_id, id, aud, role, email, raw_app_meta_data, raw_user_meta_data) values ('00000000-0000-0000-0000-000000000000', pg_temp.a(90), 'authenticated', 'authenticated', 'squatter@x.in', '{"provider":"email"}', '{"full_name":"Squat Ter","phone":"9811111111","role":"admin"}');
select pg_temp.ok((select role::text = 'customer' and phone is null from profiles where id = pg_temp.a(90)), 'signing up by email cannot claim an unproven phone number or a role');
select pg_temp.ok(pg_temp.stopped(pg_temp.a(90), $$update profiles set phone = '9811111111' where id = auth.uid()$$), 'nor add one afterwards');
insert into addresses (id, user_id, type, details, city, pincode, latitude, longitude) select pg_temp.d(90), pg_temp.a(90), 'Home', '9 Test Road', 'Jaipur', '302017', latitude, longitude from addresses where id = pg_temp.d(1);
select pg_temp.ok(pg_temp.as_who(pg_temp.a(90), format('select customer_place_order(%L, %L, %L, ''STUDENT'', ''{lunch}'', %L, %L, %s, %s)', pg_temp.o(90), pg_temp.v(1), (select id from plans where type = 'weekly' and meals_count = 7), pg_temp.today() + 2, pg_temp.d(90), :wk, :wk)) like 'refused: PHONE%', 'an account without a verified number cannot order');

select '--- blocked accounts';
savepoint b;
update profiles set status = 'blocked' where id = pg_temp.a(21);
select pg_temp.ok(pg_temp.as_who(pg_temp.a(21), 'select count(*) from orders') = '0' and pg_temp.as_who(pg_temp.a(21), 'select count(*) from meals_ledger') = '0', 'a blocked kitchen reads no orders');
select pg_temp.ok(pg_temp.stopped(pg_temp.a(21), $$select kitchen_save_upi('evil@upi', 'Evil')$$), 'and cannot change where money goes');
select pg_temp.ok(pg_temp.stopped(pg_temp.a(21), $$update vendors set description = 'x' where profile_id = auth.uid()$$), 'nor its kitchen page');
rollback to b;
update profiles set status = 'blocked' where id = pg_temp.a(11);
select pg_temp.ok(pg_temp.as_who(pg_temp.a(11), 'select count(*) from meals_ledger') = '0' and pg_temp.as_who(pg_temp.a(11), format('select count(*) from addresses where user_id <> %L', pg_temp.a(11))) = '0', 'a blocked rider reads no meals or addresses');
select pg_temp.ok(pg_temp.stopped(pg_temp.a(11), format('select panel_set_meal_status(%L, ''OUT_FOR_DELIVERY'')', :'m2')) and pg_temp.stopped(pg_temp.a(11), format('select submit_cash_collection(%L, 1)', :'m2')), 'and cannot act on meals');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(11), 'select status from profiles where id = auth.uid()') = 'blocked', 'but still learns that it is blocked');
rollback to b;
insert into auth.users (instance_id, id, aud, role, email, raw_app_meta_data, raw_user_meta_data) values ('00000000-0000-0000-0000-000000000000', pg_temp.a(2), 'authenticated', 'authenticated', 'admin2@dev.local', '{"role":"admin"}', '{"full_name":"Second Admin"}');
update profiles set status = 'blocked' where id = pg_temp.a(2);
select pg_temp.ok(pg_temp.as_who(pg_temp.a(2), 'select count(*) from orders') = '0' and pg_temp.stopped(pg_temp.a(2), format('select admin_adjust_wallet(%L, 500, ''credit'', ''x'')', pg_temp.a(31))), 'a blocked admin has no rights left');
update profiles set status = 'active' where id = pg_temp.a(2);
-- On a database without the owner role this column does not exist.
do $$ begin update profiles set super_admin = (id = pg_temp.a(1)) where role = 'admin'; exception when undefined_column then null; end $$;

select '--- admins and the owner';
savepoint owner;
select pg_temp.ok(not pg_temp.stopped(pg_temp.a(2), format('select admin_adjust_wallet(%L, 5, ''credit'', ''Test'')', pg_temp.a(31))), 'a second admin can do the daily work');
select pg_temp.ok(pg_temp.stopped(pg_temp.a(2), format('select admin_reset_password(%L, ''Another-pass-1'')', pg_temp.a(1))), 'but cannot take over the owner''s account with a new password');
select pg_temp.ok(pg_temp.stopped(pg_temp.a(2), format('select admin_set_sign_in_phone(%L, ''9822222222'')', pg_temp.a(1))), 'or a new sign-in number');
select pg_temp.ok(pg_temp.stopped(pg_temp.a(2), format('select admin_block_user(%L, ''x'')', pg_temp.a(1))) and pg_temp.stopped(pg_temp.a(2), format('update profiles set role = ''customer'' where id = %L', pg_temp.a(1))) and pg_temp.stopped(pg_temp.a(2), format('update profiles set status = ''blocked'' where id = %L', pg_temp.a(1))), 'or lock the owner out');
select pg_temp.ok(pg_temp.stopped(pg_temp.a(2), $$select admin_create_user('x9@dev.local', 'Long-pass-123', 'New Admin', 'admin')$$) and pg_temp.stopped(pg_temp.a(2), format('update profiles set role = ''admin'' where id = %L', pg_temp.a(31))), 'or make more admins');
rollback to owner;
select pg_temp.as_who(pg_temp.a(1), $$select admin_create_user('x8@dev.local', 'Long-pass-123', 'New Admin', 'admin')$$) as x \gset
select pg_temp.ok((select role::text from profiles where email = 'x8@dev.local') = 'admin', 'the owner can add an admin');
select pg_temp.ok(pg_temp.stopped(pg_temp.a(1), $$select admin_create_user('x7@dev.local', '1', 'Weak Pass', 'delivery')$$) and pg_temp.stopped(pg_temp.a(1), format('select admin_reset_password(%L, ''1'')', pg_temp.a(12))), 'one-letter passwords are refused by the server');
delete from audit_logs where action = 'ADMIN_PASSWORD_RESET';
select pg_temp.as_who(pg_temp.a(1), format('select admin_reset_password(%L, ''New-pass-12345'')', pg_temp.a(12))) as x \gset
select pg_temp.ok(exists (select 1 from audit_logs where action = 'ADMIN_PASSWORD_RESET' and entity_id = pg_temp.a(12)), 'a password reset is in the activity log');
do $$ begin if to_regclass('auth.sessions') is null then create table auth.sessions (id uuid primary key default gen_random_uuid(), user_id uuid); end if; end $$;
insert into auth.sessions (id, user_id) select gen_random_uuid(), pg_temp.a(n) from generate_series(11, 13) n;
select pg_temp.as_who(pg_temp.a(1), format('select admin_reset_password(%L, ''New-pass-12345'')', pg_temp.a(12))), pg_temp.as_who(pg_temp.a(1), format('select admin_block_user(%L, ''Lost phone'')', pg_temp.a(13))) \gset x_
select pg_temp.ok(not exists (select 1 from auth.sessions where user_id in (pg_temp.a(12), pg_temp.a(13))) and exists (select 1 from auth.sessions where user_id = pg_temp.a(11)), 'a new password or a block ends the open sessions of that person only');

select '--- what each role can read';
select pg_temp.ok(pg_temp.as_who(pg_temp.a(11), format('select wallet_balance from profiles where id = %L', pg_temp.a(31))) = 'null' and pg_temp.as_who(pg_temp.a(21), format('select email from profiles where id = %L', pg_temp.a(31))) = 'null', 'riders and kitchens cannot read a customer''s wallet or email');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(11), format('select full_name || phone from people where id = %L', pg_temp.a(31))) not in ('null') and pg_temp.as_who(pg_temp.a(11), format('select full_name || phone from people where id = %L', pg_temp.a(31))) not like 'refused%', 'but the name and number for the delivery');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(32), format('select count(*) from people where id = %L', pg_temp.a(31))) = '0' and pg_temp.as_who(null, 'select count(*) from people') !~ '^[1-9]', 'other customers and visitors get neither');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(31), 'select count(*) from coupons') !~ '^[1-9]', 'customers cannot list all coupon codes');
select pg_temp.ok(pg_temp.as_who(null, 'select phone from vendors limit 1') like 'refused%' and pg_temp.as_who(null, 'select contact_name from vendors limit 1') like 'refused%', 'visitors cannot collect the kitchens'' private phone numbers');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(31), 'select vendor_price from orders limit 1') like 'refused%' and pg_temp.as_who(pg_temp.a(31), 'select profit from orders limit 1') like 'refused%', 'customers cannot read TIFBOX''s margin on their order');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(31), 'select count(*) from order_shares') = '0' and pg_temp.as_who(pg_temp.a(21), 'select count(*) from order_shares') ~ '^[1-9]' and pg_temp.as_who(pg_temp.a(21), format('select count(*) from order_shares where vendor_id <> %L', pg_temp.v(1))) = '0', 'a kitchen still sees its own share, and nobody else''s');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(32), format('select count(*) from orders where id = %L', pg_temp.o(1))) = '0' and pg_temp.as_who(pg_temp.a(32), format('select count(*) from meals_ledger where order_id = %L', pg_temp.o(1))) = '0' and pg_temp.as_who(pg_temp.a(32), format('select count(*) from addresses where id = %L', pg_temp.d(1))) = '0', 'changing an id shows nobody else''s order, meals or address');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(32), format('select customer_payment(%L)', pg_temp.o(1))) like 'refused%' and pg_temp.as_who(pg_temp.a(22), format('select count(*) from orders where id = %L', pg_temp.o(1))) = '0', 'nor in the functions, nor for another kitchen');

select '--- riders: duty and boxes';
select pg_temp.ok(pg_temp.stopped(pg_temp.a(31), 'insert into duty_sessions (delivery_partner_id) values (auth.uid())'), 'a customer cannot open a duty session');
update duty_sessions set status = 'OFF_DUTY', end_time = coalesce(end_time, now()) where delivery_partner_id = pg_temp.a(11);
delete from cash_collections where delivery_partner_id = pg_temp.a(11);
select pg_temp.ok(not pg_temp.stopped(pg_temp.a(11), 'insert into duty_sessions (delivery_partner_id, status, start_odometer_km) values (auth.uid(), ''ON_DUTY'', 10)'), 'a rider can start duty');
insert into cash_collections (delivery_partner_id, amount, collected_at) values (pg_temp.a(11), 700, now());
select pg_temp.ok(not pg_temp.stopped(pg_temp.a(11), 'update duty_sessions set status = ''OFF_DUTY'', end_time = now(), end_odometer_km = 20, session_km = 10, system_cash_collected = 100, manual_cash_submitted = 100 where delivery_partner_id = auth.uid() and status = ''ON_DUTY'''), 'and end it');
select pg_temp.ok((select system_cash_collected from duty_sessions where delivery_partner_id = pg_temp.a(11) order by start_time desc limit 1) = 700, 'the cash that should be handed in comes from the records, not from the rider');
select pg_temp.ok(pg_temp.stopped(pg_temp.a(11), 'update duty_sessions set manual_cash_submitted = 0 where delivery_partner_id = auth.uid()') and pg_temp.stopped(pg_temp.a(11), 'delete from duty_sessions where delivery_partner_id = auth.uid()'), 'a finished duty cannot be rewritten or removed');
insert into tiffin_handovers (id, vendor_id, delivery_partner_id, date, slot, received_count) values (pg_temp.d(50), pg_temp.v(1), pg_temp.a(11), pg_temp.today() - 40, 'morning', 10), (pg_temp.d(51), pg_temp.v(1), null, pg_temp.today() - 41, 'morning', 10);
select pg_temp.ok(pg_temp.stopped(pg_temp.a(11), format('update tiffin_handovers set received_count = 2 where id = %L', pg_temp.d(50))), 'a rider cannot lower the number of boxes they took');
select pg_temp.as_who(null, format('select confirm_handover_receipt(%L)', pg_temp.d(51))), pg_temp.as_who(pg_temp.a(31), format('select confirm_handover_return(%L, 10)', pg_temp.d(51))) \gset x_
select pg_temp.ok((select status::text from tiffin_handovers where id = pg_temp.d(51)) = 'open', 'strangers cannot confirm boxes that have no rider yet');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(11), format('select confirm_handover_return(%L, 10)', pg_temp.d(50))) like '%true%', 'the rider can confirm their own');
update profiles set vendor_mapping = jsonb_build_array(pg_temp.v(2)) where id = pg_temp.a(13);
delete from tiffin_handovers where delivery_partner_id = pg_temp.a(13); update meals_ledger set delivery_partner_id = null where delivery_partner_id = pg_temp.a(13);
select pg_temp.ok(pg_temp.stopped(pg_temp.a(21), format('insert into tiffin_handovers (vendor_id, delivery_partner_id, date, slot) values (%L, %L, current_date, ''morning'')', pg_temp.v(1), pg_temp.a(13))), 'a kitchen cannot open another kitchen''s rider by writing a box record');

select '--- kitchens';
select pg_temp.ok(pg_temp.stopped(pg_temp.a(21), format('update vendor_locations set serviceable_radius = 10000, geo_lat = 26.9 where vendor_id = %L', pg_temp.v(1))), 'a kitchen cannot move itself or widen its delivery area');
select pg_temp.ok(pg_temp.stopped(pg_temp.a(21), format('update vendor_meals set price = 1 where vendor_id = %L', pg_temp.v(1))) and pg_temp.stopped(pg_temp.a(21), format('insert into vendor_meals (vendor_id, meal_type, title, price) values (%L, ''X'', ''Y'', 1)', pg_temp.v(1))), 'nor set prices or add meal types');
select pg_temp.ok(not pg_temp.stopped(pg_temp.a(21), format('update vendor_meals set title = ''New name'', active = true where vendor_id = %L and meal_type = ''STUDENT''', pg_temp.v(1))), 'it can edit the text of its meals');
select pg_temp.ok(pg_temp.stopped(pg_temp.a(21), $$update vendors set banner_url = 'https://evil.example/x.jpg' where profile_id = auth.uid()$$) and pg_temp.stopped(pg_temp.a(21), format('insert into vendor_images (vendor_id, image_url) values (%L, ''https://evil.example/x.jpg'')', pg_temp.v(1))), 'pictures from other servers are refused');
select pg_temp.ok(not pg_temp.stopped(pg_temp.a(21), format('insert into vendor_images (vendor_id, image_url) values (%L, ''https://x.supabase.co/storage/v1/object/public/meal-images/vendors/%s/a.jpg'')', pg_temp.v(1), pg_temp.v(1))), 'its own uploaded picture is accepted');
select pg_temp.ok(not pg_temp.stopped(pg_temp.a(21), $$update vendors set description = 'Fresh food', phone = '9800000021' where profile_id = auth.uid()$$), 'it can edit its page');

select '--- addresses, files and forms';
select pg_temp.ok(pg_temp.stopped(pg_temp.a(31), format('update addresses set latitude = 28.6, longitude = 77.2 where id = %L', pg_temp.d(1))), 'an address of a running plan cannot be moved to where the kitchen does not deliver');
select pg_temp.ok(not pg_temp.stopped(pg_temp.a(31), format('update addresses set details = ''1 B Test Road'' where id = %L', pg_temp.d(1))), 'its text can be corrected');
select pg_temp.ok((select count(*) from generate_series(1, 30) i where not pg_temp.stopped(pg_temp.a(31), format('insert into storage.objects (bucket_id, name) values (''payment-proofs'', ''%s/%s/%s.jpg'')', pg_temp.a(31), pg_temp.o(1), i))) between 1 and 10, 'screenshots per order are limited');
select pg_temp.ok(pg_temp.stopped(pg_temp.a(31), format('insert into storage.objects (bucket_id, name) values (''payment-proofs'', ''%s/%s/x.html'')', pg_temp.a(31), pg_temp.o(1))) and pg_temp.stopped(pg_temp.a(21), format('insert into storage.objects (bucket_id, name) values (''meal-images'', ''vendors/%s/x.html'')', pg_temp.v(1))), 'only picture files can be uploaded');
select pg_temp.ok(pg_temp.stopped(pg_temp.a(32), format('insert into storage.objects (bucket_id, name) values (''payment-proofs'', ''%s/%s/z.jpg'')', pg_temp.a(31), pg_temp.o(1))) and pg_temp.as_who(pg_temp.a(32), 'select count(*) from storage.objects where bucket_id = ''payment-proofs''') = '0', 'nobody uploads into or lists another customer''s folder');
insert into storage.objects (bucket_id, name) values ('meal-images', 'vendors/' || pg_temp.v(2) || '/waiting.jpg');
select pg_temp.ok(pg_temp.as_who(null, 'select count(*) from storage.objects where bucket_id = ''meal-images''') !~ '^[1-9]', 'visitors cannot list photos that are not approved yet');
savepoint c;
select set_config('request.headers', '{"cf-connecting-ip":"203.0.113.7"}', true) as x \gset
select pg_temp.ok((select count(*) from generate_series(1, 20) i where pg_temp.as_who(null, format('select submit_support_ticket(''Spam Bot'', ''s%s@x.in'', ''general'', ''Hello hello'')', i)) !~ '^refused') <= 5, 'one visitor cannot fill up the contact form for everybody');
select set_config('request.headers', '{"cf-connecting-ip":"203.0.113.8"}', true) as x \gset
select pg_temp.ok(pg_temp.as_who(null, 'select submit_support_ticket(''Real Person'', ''real@x.in'', ''general'', ''Hello hello'')') !~ '^refused', 'the next person can still write');
rollback to c;

select '--- standing rules';
select pg_temp.ok(not exists (select 1 from pg_class where relnamespace = 'public'::regnamespace and relkind = 'r' and not relrowsecurity), 'every table has access rules switched on');
select pg_temp.ok(not exists (select 1 from pg_proc where pronamespace = 'public'::regnamespace and prosecdef and coalesce(proconfig::text, '') !~ 'search_path'), 'every privileged function has a fixed search path');
select pg_temp.ok(not exists (select 1 from information_schema.role_table_grants where table_schema = 'public' and grantee = 'anon' and privilege_type <> 'SELECT') and not exists (select 1 from information_schema.role_table_grants where table_schema = 'public' and grantee = 'anon' and table_name in ('profiles', 'orders', 'addresses', 'payments', 'meals_ledger', 'subscriptions', 'cash_collections', 'wallet_transactions', 'audit_logs', 'duty_sessions', 'vendor_payouts', 'vendor_prices', 'coupons')), 'visitors have no rights at all on private tables');
select pg_temp.ok((select string_agg(proname, ',' order by proname) from pg_proc p where pronamespace = 'public'::regnamespace and prosecdef and has_function_privilege('anon', p.oid, 'execute')) = 'get_vendor_id,is_admin,is_location_owner,prepare_phone_sign_in,submit_support_ticket', 'visitors can call only the functions made for them');
rollback;
