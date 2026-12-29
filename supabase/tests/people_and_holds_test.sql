-- Run on a LOCAL database that has every migration and freshly loaded sample data (tifbox_admin/dev/seed.sql).
-- Everything is rolled back.
--   psql -d tdev -f supabase/tests/people_and_holds_test.sql
begin;
create or replace function pg_temp.ok(p boolean, what text) returns text language sql as $$ select case when p then 'ok   ' else 'FAIL ' end || what $$;
create or replace function pg_temp.tryit(q text) returns text language plpgsql as $$ begin execute q; return 'done'; exception when others then return sqlerrm; end $$;
create or replace function pg_temp.a(n int) returns uuid language sql as $$ select ('a0000000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
create or replace function pg_temp.h(n int) returns uuid language sql as $$ select ('c0000000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
-- Does something as a person signed in through the app, then goes back.
create or replace function pg_temp.as_who(who uuid, q text, extra jsonb default '{}') returns text language plpgsql as $$
declare r text;
begin
  perform set_config('request.jwt.claims', (jsonb_build_object('sub', who, 'role', 'authenticated') || extra)::text, true);
  set local role authenticated;
  begin if q ~* '^select' then execute q into r; else execute q; end if; exception when others then r := sqlerrm; end;
  reset role; perform set_config('request.jwt.claims', '', true); return coalesce(r, 'done');
end $$;
create or replace function pg_temp.today() returns date language sql as $$ select (now() at time zone 'Asia/Kolkata')::date $$;
create or replace function pg_temp.plan(who int) returns uuid language sql as $$ select id from subscriptions where user_id = pg_temp.a(who) order by created_at limit 1 $$;
create or replace function pg_temp.ends(who int) returns date language sql as $$ select (expiry_date at time zone 'Asia/Kolkata')::date from subscriptions where id = pg_temp.plan(who) $$;
create or replace function pg_temp.left_(who int) returns int language sql as $$ select remaining_meals from subscriptions where id = pg_temp.plan(who) $$;
create or replace function pg_temp.meals(who int, a date default '2000-1-1', b date default '2100-1-1') returns int language sql as $$ select count(*)::int from meals_ledger where subscription_id = pg_temp.plan(who) and delivery_date between a and b and status::text <> 'CANCELLED' $$;
create or replace function pg_temp.hold(who int, id int, d1 int, d2 int, slots text, people text, reason text default 'Family wedding') returns text language sql as $$
  select pg_temp.as_who(pg_temp.a(who), format('select kitchen_place_hold(%L, %L, %L, %L, %s, %L)', pg_temp.h(id), pg_temp.today() + d1, pg_temp.today() + d2, slots, people, reason)) $$;
create or replace function pg_temp.only(who int) returns text language sql as $$ select format('array[%L]::uuid[]', pg_temp.plan(who)) $$;

\echo --- names and numbers
select pg_temp.ok(_tifbox_phone('+91 98765-43210') = '9876543210' and _tifbox_phone('09876543210') = '9876543210' and _tifbox_phone('919876543210') = '9876543210', 'one number, however it is written');
select pg_temp.ok(coalesce(_tifbox_phone('5876543210'), _tifbox_phone('98765'), _tifbox_phone('98765432101'), _tifbox_phone(''), _tifbox_phone(null), _tifbox_phone('9876543210x')) is null, 'wrong numbers are refused');
select pg_temp.ok(_tifbox_name('  Aarav   Sharma ') = 'Aarav Sharma' and _tifbox_name('आरव शर्मा') is not null and _tifbox_name('D''Souza') is not null and _tifbox_name('A. K. Rao') is not null, 'real names are accepted');
select pg_temp.ok(coalesce(_tifbox_name('A'), _tifbox_name('1234'), _tifbox_name('<b>x</b>'), _tifbox_name('New User'), _tifbox_name('. .'), _tifbox_name('😀😀'), _tifbox_name(repeat('a', 61)), _tifbox_name(null)) is null, 'empty, short, long and symbol names are not');

\echo --- a new customer signs in with a code
insert into auth.users (id, aud, role, phone, phone_confirmed_at, raw_app_meta_data, raw_user_meta_data) values (pg_temp.a(90), 'authenticated', 'authenticated', '919811111111', now(), '{}', '{}');
select pg_temp.ok((select (full_name, role::text) = ('New User', 'customer') from profiles where id = pg_temp.a(90)), 'an account without a name is made');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(90), format('insert into orders (user_id, vendor_id) values (%L, %L)', pg_temp.a(90), 'b0000000-0000-4000-8000-000000000001')) <> 'done', 'it cannot order');
select set_config('request.jwt.claims', format('{"sub":"%s","role":"authenticated"}', pg_temp.a(90)), true);
select pg_temp.ok(pg_temp.tryit(format('insert into orders (user_id, vendor_id) values (%L, %L)', pg_temp.a(90), 'b0000000-0000-4000-8000-000000000001')) = 'NAME_NEEDED', 'because the name is missing');
select set_config('request.jwt.claims', '', true);
select pg_temp.ok(pg_temp.as_who(pg_temp.a(90), format('update profiles set full_name = %L where id = %L', 'R2D2', pg_temp.a(90))) = 'BAD_NAME', 'a wrong name is refused by the database');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(90), format('update profiles set full_name = %L where id = %L', '  Asha   Rao ', pg_temp.a(90))) = 'done', 'a real one is saved');
select pg_temp.ok((select full_name from profiles where id = pg_temp.a(90)) = 'Asha Rao', 'and tidy');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(90), format('update profiles set email = %L where id = %L', 'asha@', pg_temp.a(90))) = 'BAD_EMAIL', 'a wrong email is refused');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(90), format('update profiles set phone = %L where id = %L', '9800000101', pg_temp.a(90))) = 'PHONE_LOCKED', 'the number cannot be changed to someone else''s');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(90), format('insert into addresses (user_id, type, details, pincode, latitude, longitude) values (%L, %L, %L, %L, 26.9, 75.8)', pg_temp.a(90), 'Home', '12, MG Road', '01234')) = 'BAD_PINCODE', 'a wrong pincode is refused');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(90), format('insert into addresses (user_id, type, details, pincode, latitude, longitude) values (%L, %L, %L, %L, 26.9, 75.8)', pg_temp.a(90), 'Home', ' 12 ', '302001')) = 'BAD_ADDRESS', 'so is an empty address');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(90), format('insert into addresses (user_id, type, details, pincode, latitude, longitude) values (%L, %L, %L, %L, 46.9, 75.8)', pg_temp.a(90), 'Home', '12, MG Road', '302001')) = 'BAD_PLACE', 'and a place outside India');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(90), format('insert into addresses (user_id, type, details, pincode, latitude, longitude) values (%L, %L, %L, %L, 26.9, 75.8)', pg_temp.a(90), 'Home', '12, MG Road', '302001')) = 'done', 'a good address is saved');

\echo --- one number, one account
-- An account from the website has no number that was proved with a code.
update auth.users set phone = null, phone_confirmed_at = null where id = pg_temp.a(31);
select pg_temp.ok(bool_and(pg_temp.as_who(pg_temp.a(31), format('update profiles set phone = %L where id = %L', n, pg_temp.a(31))) = 'PHONE_LOCKED'), 'an account without a proved number cannot write one, whoever it belongs to') from unnest(array['9811111111', '12345', '+91 98111 11112']) n;
update auth.users set phone = '919811111112', phone_confirmed_at = now() where id = pg_temp.a(31);
select pg_temp.ok(pg_temp.as_who(pg_temp.a(31), format('update profiles set phone = %L where id = %L', '+91 98111 11112', pg_temp.a(31))) = 'done', 'but can write the one it proved');
update profiles set phone = '9800000101' where id = pg_temp.a(31);
select pg_temp.ok(pg_temp.tryit('insert into auth.users (id, phone, raw_app_meta_data, raw_user_meta_data) values (gen_random_uuid(), ''919811111111'', ''{}'', ''{}'')') <> 'done', 'the same number cannot sign up twice');
insert into auth.users (id, email, encrypted_password, raw_app_meta_data, raw_user_meta_data) values (pg_temp.a(91), 'old@web.test', 'secret', '{}', '{"full_name":"Web Customer","phone":"+91 98222 22222"}');
select pg_temp.ok((select phone is null from profiles where id = pg_temp.a(91)), 'a number typed at an email sign-up is not believed');
update profiles set phone = '+91 98222 22222' where id = pg_temp.a(91);
insert into auth.identities (id, user_id, identity_data, provider, provider_id) values (gen_random_uuid(), pg_temp.a(91), '{}', 'email', 'old@web.test');
select pg_temp.ok(pg_temp.tryit('insert into auth.users (id, phone, raw_app_meta_data, raw_user_meta_data) values (gen_random_uuid(), ''919822222222'', ''{}'', ''{}'')') = 'PHONE_IN_USE', 'a website customer does not get a second account');
set local role anon; select prepare_phone_sign_in('98222 22222'); select prepare_phone_sign_in('9999999999'); select prepare_phone_sign_in('junk'); reset role;
select pg_temp.ok((select phone from auth.users where id = pg_temp.a(91)) = '919822222222', 'their number now opens the old account');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(91), 'select finish_phone_sign_in()::text', '{"amr":[{"method":"password"}]}') is not null and (select encrypted_password from auth.users where id = pg_temp.a(91)) = 'secret', 'a password session cannot end the password');
select pg_temp.as_who(pg_temp.a(91), 'select finish_phone_sign_in()::text', '{"amr":[{"method":"otp","timestamp":1}]}');
select pg_temp.ok((select encrypted_password = '' and email is null from auth.users where id = pg_temp.a(91)) and not exists (select 1 from auth.identities where user_id = pg_temp.a(91) and provider = 'email') and (select email from profiles where id = pg_temp.a(91)) = 'old@web.test', 'after the code, the old password is gone and the email is kept');
insert into auth.users (id, email, raw_app_meta_data, raw_user_meta_data) values (pg_temp.a(92), 'x1@web.test', '{}', '{"full_name":"Twin One"}'), (pg_temp.a(93), 'x2@web.test', '{}', '{"full_name":"Twin Two"}');
update profiles set phone = '9833333333' where id in (pg_temp.a(92), pg_temp.a(93));
select prepare_phone_sign_in('9833333333');
select pg_temp.ok((select count(*) from auth.users where phone = '919833333333') = 0, 'two old accounts with one number: neither is guessed');

\echo --- a kitchen adds people
select pg_temp.ok(pg_temp.as_who(pg_temp.a(21), 'select kitchen_add_customer(''Gita Devi'', ''98444 44444'', ''{"details":"Flat 4, Rose Tower","pincode":"302001"}'')') ~ '^[0-9a-f-]{36}$', 'a kitchen adds a customer');
create temp table gita as select id from profiles where phone = '9844444444';
grant select on gita to authenticated;
select pg_temp.ok((select (p.full_name, p.role::text, p.created_by_id, u.phone) = ('Gita Devi', 'customer', pg_temp.a(21), '919844444444') from profiles p join auth.users u on u.id = p.id where p.id = (select id from gita)), 'with an account that a code opens');
select pg_temp.ok((select details from addresses where user_id = (select id from gita)) = 'Flat 4, Rose Tower', 'and an address');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(21), 'select kitchen_add_customer(''Gita Two'', ''+91 9844444444'')') like '%already has a TIFBOX account%', 'the same number again is refused');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(21), 'select kitchen_add_customer(''Aarav Again'', ''9800000101'')') like '%already has a TIFBOX account%', 'so is a number of a customer who joined by email');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(21), 'select kitchen_add_customer(''7'', ''9855555555'')') like '%full name%' and pg_temp.as_who(pg_temp.a(21), 'select kitchen_add_customer(''Good Name'', ''12345'')') like '%10-digit%', 'a wrong name or number is refused');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(21), 'select kitchen_add_customer(''Good Name'', ''9855555555'', ''{"details":"Flat 4 Rose","pincode":"12"}'')') like '%pincode%' and not exists (select 1 from profiles where phone = '9855555555'), 'a wrong pincode saves nothing');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(w), 'select kitchen_add_customer(''Good Name'', ''9855555555'')') = 'NOT_ALLOWED', who || ' cannot') from (values (31, 'a customer'), (11, 'a rider'), (1, 'an admin without a kitchen')) x(w, who);
select pg_temp.ok(pg_temp.as_who(pg_temp.a(21), format('select full_name from people where id = %L', (select id from gita))) = 'Gita Devi' and pg_temp.as_who(pg_temp.a(22), format('select full_name from people where id = %L', (select id from gita))) = 'done', 'only this kitchen can read the new customer');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(22), format('select kitchen_update_customer(%L, ''Stolen Name'', ''9844444444'')', (select id from gita))) = 'NOT_ALLOWED', 'another kitchen cannot change them');
select pg_temp.as_who(pg_temp.a(21), format('select kitchen_update_customer(%L, ''Geeta Devi'', ''9844444445'')::text', (select id from gita)));
select pg_temp.ok((select (p.full_name, p.phone, u.phone) = ('Geeta Devi', '9844444445', '919844444445') from profiles p join auth.users u on u.id = p.id where p.id = (select id from gita)), 'a typing mistake can be corrected');
update auth.users set last_sign_in_at = now() where id = (select id from gita);
select pg_temp.ok(pg_temp.as_who(pg_temp.a(21), format('select kitchen_update_customer(%L, ''Other Name'', ''9844444446'')::text', (select id from gita))) like '%has signed in%', 'not after the customer has signed in');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(21), 'select count(*) from kitchen_customers()') = '5', 'its list shows four customers with orders and the new one');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(1), 'select admin_add_customer(''Panel Person'', ''9866666666'', ''p@x.in'')') ~ '^[0-9a-f-]{36}$' and pg_temp.as_who(pg_temp.a(21), 'select admin_add_customer(''Panel Two'', ''9866666667'')') = 'NOT_ALLOWED', 'an admin adds a customer without a password, a kitchen cannot use that call');

\echo --- riders
select pg_temp.ok(pg_temp.as_who(pg_temp.a(21), 'select kitchen_save_rider(null, ''Ravi Kumar'', ''9877777777'', ''Bike'', ''rj14 20200012345'')') ~ '^[0-9a-f-]{36}$', 'a kitchen adds a rider');
create temp table ravi as select id from profiles where phone = '9877777777';
grant select on ravi to authenticated;
select pg_temp.ok((select (role::text, vendor_mapping, delivery_details ->> 'license_number') = ('delivery', '["b0000000-0000-4000-8000-000000000001"]'::jsonb, 'RJ14 20200012345') from profiles where id = (select id from ravi)), 'who rides for this kitchen only');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(21), 'select kitchen_save_rider(null, ''Ravi Two'', ''9877777777'', ''Bike'')') like '%already has%' and pg_temp.as_who(pg_temp.a(21), 'select kitchen_save_rider(null, ''Ravi Two'', ''9877777778'', ''Rocket'')') like '%vehicle%', 'duplicates and wrong vehicles are refused');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(21), 'select count(*) from people where role = ''delivery''') = '4' and pg_temp.as_who(pg_temp.a(22), 'select count(*) from people where role = ''delivery''') = '3', 'other kitchens do not see that rider');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(22), format('select vendor_assign_delivery_partner((select id from orders where vendor_id = %L and status::text = ''PENDING'' limit 1), %L)', 'b0000000-0000-4000-8000-000000000002', (select id from ravi))) like '%cannot be chosen%', 'nor can they choose them');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(21), format('select vendor_assign_delivery_partner((select id from orders where user_id = %L), %L)', pg_temp.a(42), (select id from ravi))) = 'true', 'their own kitchen gives them meals');
select pg_temp.ok(pg_temp.as_who((select id from ravi), 'select count(*) from meals_ledger')::int > 0, 'and the rider sees the meals');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(21), format('select kitchen_set_rider_active(%L, false)', pg_temp.a(11))) like '%TIFBOX manages%', 'a rider of TIFBOX cannot be switched off by a kitchen');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(21), format('select kitchen_set_rider_active(%L, false)', (select id from ravi)))::int > 0, 'its own can');
select pg_temp.ok(not exists (select 1 from meals_ledger where delivery_partner_id = (select id from ravi)) and (select status from profiles where id = (select id from ravi)) = 'blocked', 'and the meals are free again');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(21), format('select kitchen_set_rider_active(%L, true)', (select id from ravi))) = '0', 'and switched on again');
select pg_temp.ok((select status from profiles where id = (select id from ravi)) = 'active', 'as an active rider');

\echo --- the example: 30 meals, a hold of 3 days
create temp table was as select pg_temp.ends(31) as ends, pg_temp.left_(31) as l, pg_temp.meals(31) as n, pg_temp.ends(39) as ends9, pg_temp.left_(39) as l9, pg_temp.ends(35) as ends5, (select sum(remaining_meals) from subscriptions) as everyone;
create temp table before as select id, delivery_date, status::text from meals_ledger where vendor_id = 'b0000000-0000-4000-8000-000000000002';
select pg_temp.ok(pg_temp.hold(22, 1, 3, 5, '{lunch,dinner}', pg_temp.only(31)) like '%"meals": 3%', 'three lunches are held');
select pg_temp.ok(pg_temp.meals(31, pg_temp.today() + 3, pg_temp.today() + 5) = 0, 'nothing is delivered on those days');
select pg_temp.ok(pg_temp.meals(31) = 30 and pg_temp.left_(31) = (select l from was), 'the plan still has 30 meals and none is used');
select pg_temp.ok(pg_temp.ends(31) = (select ends + 3 from was), 'and ends 3 days later');
select pg_temp.ok((select max(delivery_date) from meals_ledger where subscription_id = pg_temp.plan(31)) < pg_temp.ends(31), 'every meal is before the end date');
select pg_temp.ok((select count(*) = count(distinct (delivery_date, slot)) from meals_ledger where subscription_id = pg_temp.plan(31)), 'never two meals in one slot');
select pg_temp.ok((select (hold_start_date, hold_end_date, hold_reason) = (pg_temp.today() + 3, pg_temp.today() + 5, 'Family wedding') from subscriptions where id = pg_temp.plan(31)), 'the plan shows the hold');
select pg_temp.ok(pg_temp.ends(39) = (select ends9 from was), 'other customers are not touched');
select pg_temp.ok((select count(*) from notifications where user_id = pg_temp.a(31) and title like 'No meals on%') = 1, 'the customer is told once');
select pg_temp.ok(pg_temp.hold(22, 1, 3, 5, '{lunch,dinner}', pg_temp.only(31)) like '%"already_placed": true%' and pg_temp.ends(31) = (select ends + 3 from was), 'sending it twice changes nothing');
select pg_temp.ok(pg_temp.hold(22, 2, 3, 5, '{lunch}', pg_temp.only(31)) like '%nothing to hold%' and pg_temp.ends(31) = (select ends + 3 from was), 'nor does the same hold again');
select pg_temp.ok(pg_temp.hold(22, 3, 5, 7, '{lunch,dinner}', 'null') like '%"already_placed": false%' and pg_temp.ends(31) = (select ends + 5 from was), 'an overlapping hold for everyone adds only the 2 new days');
select pg_temp.ok(pg_temp.ends(39) = (select ends9 + 3 from was) and pg_temp.meals(39) = 60 and pg_temp.left_(39) = (select l9 from was), 'lunch and dinner on one day count as one day');
select pg_temp.ok(pg_temp.hold(22, 4, 7, 9, '{dinner}', 'null') like '%already on hold for%', 'two holds for everyone cannot overlap');
select pg_temp.ok(not exists (select 1 from meals_ledger where vendor_id = 'b0000000-0000-4000-8000-000000000002' and delivery_date between pg_temp.today() + 5 and pg_temp.today() + 7 and status::text = 'scheduled'), 'the kitchen has nothing to cook on those days');
select pg_temp.ok((select sum(remaining_meals) from subscriptions) = (select everyone from was), 'no meal credit was used anywhere');

\echo --- orders while a hold runs
select pg_temp.ok(pg_temp.as_who(pg_temp.a(39), 'select count(*) from customer_kitchen_closed(''b0000000-0000-4000-8000-000000000002'')') = '1', 'the app can ask when the kitchen is closed');
select pg_temp.ok(pg_temp.tryit(format('insert into orders (user_id, vendor_id, slot, start_date) values (%L, %L, ''Lunch'', %L)', pg_temp.a(46), 'b0000000-0000-4000-8000-000000000002', pg_temp.today() + 6)) = 'KITCHEN_ON_HOLD', 'an order cannot start on a closed day');
insert into meals_ledger (user_id, vendor_id, subscription_id, order_id, delivery_date, slot, status) select user_id, vendor_id, subscription_id, order_id, pg_temp.today() + 6, slot, 'scheduled' from meals_ledger where subscription_id = pg_temp.plan(43) limit 1;
select pg_temp.ok(pg_temp.meals(43, pg_temp.today() + 5, pg_temp.today() + 7) = 0, 'a meal planned later for a closed day moves too');

\echo --- starting again early
select pg_temp.ok(pg_temp.as_who(pg_temp.a(21), format('select kitchen_resume_hold(%L)', pg_temp.h(3))) = 'NOT_ALLOWED' and pg_temp.as_who(pg_temp.a(39), format('select kitchen_resume_hold(%L)', pg_temp.h(3))) = 'NOT_ALLOWED', 'another kitchen or a customer cannot end the hold');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(22), format('select kitchen_resume_hold(%L, %L)', pg_temp.h(3), pg_temp.today() + 7)) like '%"customers"%', 'the kitchen can');
select pg_temp.ok(pg_temp.ends(39) = (select ends9 + 2 from was) and pg_temp.meals(39, pg_temp.today() + 7, pg_temp.today() + 7) = 2 and pg_temp.meals(39) = 60, 'the last day is delivered, two days stay added');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(22), format('select kitchen_resume_hold(%L)', pg_temp.h(3))) like '%already ended%', 'a hold ends once');
select pg_temp.as_who(pg_temp.a(22), format('select kitchen_resume_hold(%L)', pg_temp.h(1)));
select pg_temp.ok(pg_temp.ends(31) = (select ends + 2 from was), 'days 3 and 4 are given back; 5 and 6 stay closed by the other hold');
select pg_temp.ok((select hold_start_date from subscriptions where id = pg_temp.plan(31)) = pg_temp.today() + 5, 'the plan shows the hold that is left');
select pg_temp.hold(22, 5, 10, 12, '{lunch,dinner}', 'null'); select pg_temp.as_who(pg_temp.a(22), format('select kitchen_resume_hold(%L)', pg_temp.h(5)));
select pg_temp.ok(pg_temp.ends(39) = (select ends9 + 2 from was) and pg_temp.meals(39, pg_temp.today() + 10, pg_temp.today() + 12) = 6, 'a hold taken back before it starts leaves no trace on the plan');
-- Customer 42 has two meals a day and an end date at the very start of the last day.
create temp table tight as select expiry_date as e from subscriptions where id = pg_temp.plan(42);
select pg_temp.hold(21, 7, 2, 4, '{lunch,dinner}', 'null');
select pg_temp.ok((select s.expiry_date = t.e + interval '3 days' from subscriptions s, tight t where s.id = pg_temp.plan(42)), 'a plan with two meals a day and no spare day is 3 days longer');
select pg_temp.as_who(pg_temp.a(21), format('select kitchen_resume_hold(%L)', pg_temp.h(7)));
select pg_temp.ok((select s.expiry_date = t.e from subscriptions s, tight t where s.id = pg_temp.plan(42)), 'and has its old end date to the second when the hold is taken back');
select pg_temp.ok(pg_temp.hold(22, 6, 10, 12, '{lunch}', 'null') like '%"already_placed": false%', 'and can be placed again');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(22), 'select count(*) from kitchen_hold_list()') = '4' and pg_temp.as_who(pg_temp.a(21), 'select count(*) from kitchen_hold_list()') = '1', 'the history keeps every hold, for its own kitchen only');

\echo --- limits and permissions
select pg_temp.ok(pg_temp.hold(22, 10, -1, 2, '{lunch}', 'null') like '%today or a later%' and pg_temp.hold(22, 10, 40, 39, '{lunch}', 'null') like '%before the first%' and pg_temp.hold(22, 10, 20, 60, '{lunch}', 'null') like '%31 days%'
  and pg_temp.hold(22, 10, 20, 21, '{breakfast}', 'null') like '%lunch, dinner%' and pg_temp.hold(22, 10, 20, 21, '{}', 'null') like '%lunch, dinner%' and pg_temp.hold(22, 10, 20, 21, '{lunch}', 'null', ' x ') like '%reason%' and pg_temp.hold(22, 10, 20, 21, '{lunch}', '''{}''') like '%at least one%', 'wrong dates, slots, reasons and lists are refused');
select pg_temp.ok(pg_temp.hold(22, 10, 20, 21, '{lunch}', pg_temp.only(38)) = 'NOT_ALLOWED', 'a kitchen cannot hold meals of another kitchen''s customer');
select pg_temp.ok(pg_temp.hold(31, 10, 20, 21, '{lunch}', 'null') = 'NOT_ALLOWED' and pg_temp.hold(11, 10, 20, 21, '{lunch}', 'null') = 'NOT_ALLOWED', 'customers and riders cannot hold');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(39), 'update kitchen_holds set end_date = end_date + 1') like '%permission denied%' and pg_temp.as_who(pg_temp.a(22), 'delete from kitchen_hold_meals') like '%permission denied%', 'nobody writes the history directly');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(39), 'select count(distinct user_id) from kitchen_hold_meals') = '1', 'a customer reads only their own moved meals');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(1), format('select kitchen_place_hold(%L, %L, %L, ''{lunch}'', null, ''Kitchen repair'', ''b0000000-0000-4000-8000-000000000001'')', pg_temp.h(11), pg_temp.today() + 1, pg_temp.today() + 1)) like '%"already_placed": false%', 'an admin can hold for a kitchen');
select pg_temp.ok((select count(distinct action) from audit_logs where action in ('CUSTOMER_ADDED', 'CUSTOMER_UPDATED', 'RIDER_ADDED', 'RIDER_SWITCHED_OFF', 'RIDER_SWITCHED_ON', 'MEALS_HELD', 'MEALS_RESUMED_BY_KITCHEN') and admin_id is not null) = 7, 'everything is in the audit log with who did it');
rollback;
