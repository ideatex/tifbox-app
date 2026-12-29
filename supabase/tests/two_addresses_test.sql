-- Run on a LOCAL database that has every migration and freshly loaded sample data (tifbox_admin/dev/seed.sql).
-- Everything is rolled back.
--   psql -d tdev -f supabase/tests/two_addresses_test.sql
begin;
create or replace function pg_temp.ok(p boolean, what text) returns text language sql as $$ select case when p then 'ok   ' else 'FAIL ' end || what $$;
create or replace function pg_temp.a(n int) returns uuid language sql as $$ select ('a0000000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
create or replace function pg_temp.v(n int) returns uuid language sql as $$ select ('b0000000-0000-4000-8000-00000000000' || n)::uuid $$;
create or replace function pg_temp.o(n int) returns uuid language sql as $$ select ('e0000000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
create or replace function pg_temp.d(n int) returns uuid language sql as $$ select ('d0000000-0000-4000-8000-0000000009' || lpad(n::text, 2, '0'))::uuid $$;
create or replace function pg_temp.as_who(who uuid, q text) returns text language plpgsql as $$
declare r text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', who, 'role', 'authenticated')::text, true);
  set local role authenticated;
  begin if q ~* '^(select|with)' then execute q into r; else execute q; end if; exception when others then r := sqlerrm; end;
  reset role; perform set_config('request.jwt.claims', '', true); return coalesce(r, 'null');
end $$;
create or replace function pg_temp.today() returns date language sql as $$ select (now() at time zone 'Asia/Kolkata')::date $$;
create or replace function pg_temp.clock() returns time language sql as $$ select (now() at time zone 'Asia/Kolkata')::time $$;
create or replace function pg_temp.pid(t text, n int) returns uuid language sql as $$ select id from plans where type::text = t and meals_count = n $$;
-- Places an order as customer 31 and gives back "done" or the refusal.
create or replace function pg_temp.place(n int, kitchen int, plan uuid, slots text[], start date, second jsonb default null, price numeric default null, home int default 1, who int default 31) returns text language plpgsql as $$
declare r text; p numeric := coalesce(price, (select x.price from plans x where x.id = plan));
begin
  r := pg_temp.as_who(pg_temp.a(who), format('select customer_place_order(%L, %L, %L, %L, %L, %L, %L, %s, %s, null, false, %L)::text', pg_temp.o(n), pg_temp.v(kitchen), plan, 'STUDENT', slots, start, pg_temp.d(home), p, p, second));
  return case when r like '{%' then 'done' else r end;
end $$;
create or replace function pg_temp.sec(slot text, address int, kitchen int) returns jsonb language sql as $$ select jsonb_build_object('slot', slot, 'address_id', pg_temp.d(address), 'vendor_id', pg_temp.v(kitchen)) $$;
-- How many meals of an order have this slot, kitchen and address.
create or replace function pg_temp.n(o int, s text, kitchen int, address int) returns int language sql as $$ select count(*)::int from meals_ledger where order_id = pg_temp.o(o) and _tifbox_slot(slot::text) = s and vendor_id is not distinct from pg_temp.v(kitchen) and address_id = pg_temp.d(address) $$;
create or replace function pg_temp.meal(o int, s text) returns uuid language sql as $$ select id from meals_ledger where order_id = pg_temp.o(o) and _tifbox_slot(slot::text) = s order by delivery_date limit 1 $$;

-- Kitchen 3 cooks in the north. "North" is out of range for all the others, "Far" for everyone.
update vendor_locations set geo_lat = 26.95, geo_lng = 75.82 where vendor_id = pg_temp.v(3);
insert into addresses (id, user_id, type, details, locality, city, pincode, latitude, longitude) values
  (pg_temp.d(1), pg_temp.a(31), 'Home', '1 Home Street', 'Gaurav Path', 'Jaipur', '302017', 26.8570, 75.8090), (pg_temp.d(2), pg_temp.a(31), 'Office', '2 Office Road', 'Malviya Nagar', 'Jaipur', '302017', 26.8600, 75.8120),
  (pg_temp.d(3), pg_temp.a(31), 'North', '3 North Lane', 'Amer Road', 'Jaipur', '302002', 26.9600, 75.8200), (pg_temp.d(4), pg_temp.a(31), 'Far', '4 Far Village', 'Chomu', 'Jaipur', '303702', 27.2000, 75.7000),
  (pg_temp.d(5), pg_temp.a(32), 'Home', '5 Other Person', 'Gaurav Path', 'Jaipur', '302017', 26.8570, 75.8090);
insert into vendor_prices (vendor_id, plan_id, meal_type, selling_price, vendor_price) values (pg_temp.v(1), pg_temp.pid('weekly', 14), 'STUDENT', 1099, 800), (pg_temp.v(3), pg_temp.pid('weekly', 14), 'STUDENT', 1500, 1000);
\set two 'pg_temp.pid(''weekly'', 14)'
\set day '(pg_temp.today() + 3)'

\echo --- one address, one kitchen
select pg_temp.ok(pg_temp.place(1, 1, :two, '{lunch,dinner}', :day) = 'done', 'a two-meal plan to one address is placed as before');
select pg_temp.ok(pg_temp.n(1, 'lunch', 1, 1) = 7 and pg_temp.n(1, 'dinner', 1, 1) = 7 and not exists (select 1 from order_deliveries where order_id = pg_temp.o(1)), 'with 7 lunches and 7 dinners and no extra rows');
select pg_temp.ok((select min(delivery_date) = :day and max(delivery_date) = :day + 6 and count(distinct delivery_date) = 7 from meals_ledger where order_id = pg_temp.o(1)), 'on 7 days in a row');
select pg_temp.ok((select vendor_price = 800 and profit = 299 and customer_address is not null from orders where id = pg_temp.o(1)), 'and the same share for the kitchen');
select pg_temp.ok(pg_temp.place(2, 1, :two, '{lunch,dinner}', :day, pg_temp.sec('dinner', 1, 1)) = 'done', 'the same address and kitchen named twice is an ordinary order');
select pg_temp.ok(not exists (select 1 from order_deliveries where order_id = pg_temp.o(2)), '   the same address and kitchen named twice is an ordinary order (saved)');

\echo --- two addresses, one kitchen
select pg_temp.ok(pg_temp.place(3, 1, :two, '{lunch,dinner}', :day, pg_temp.sec('dinner', 2, 1)) = 'done', 'the first kitchen reaches both addresses');
select pg_temp.ok(pg_temp.n(3, 'lunch', 1, 1) = 7 and pg_temp.n(3, 'dinner', 1, 2) = 7, 'lunch goes home and dinner to the office');
select pg_temp.ok((select vendor_price = 800 and profit = 299 and customer_address is null from orders where id = pg_temp.o(3)) and (select sum(vendor_price) = 800 from order_deliveries where order_id = pg_temp.o(3)), 'the kitchen earns the same in total');

\echo --- which kitchens reach the second address
select pg_temp.ok(pg_temp.as_who(pg_temp.a(31), format('select string_agg(vendor_id::text, '','') from customer_delivery_kitchens(%L, ''dinner'', ''STUDENT'', %L, %L)', pg_temp.d(3), :two, :day)) = pg_temp.v(3)::text, 'only the kitchen that is really near is offered');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(31), format('select count(*) from customer_delivery_kitchens(%L, ''dinner'', ''STUDENT'', %L)', pg_temp.d(2), :two)) = '3', 'nearby all three open kitchens are, the closed one is not');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(31), format('select count(*) from customer_delivery_kitchens(%L, ''dinner'', ''STUDENT'', %L)', pg_temp.d(4), :two)) = '0', 'nobody reaches the far address');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(32), format('select count(*) from customer_delivery_kitchens(%L, ''dinner'', ''STUDENT'', %L)', pg_temp.d(3), :two)) = 'ADDRESS_NOT_FOUND', 'nobody can ask about another person''s address');
savepoint s; update vendor_slots set active = false where vendor_id = pg_temp.v(3) and slot_name = 'Dinner';
select pg_temp.ok(pg_temp.as_who(pg_temp.a(31), format('select count(*) from customer_delivery_kitchens(%L, ''dinner'', ''STUDENT'', %L)', pg_temp.d(3), :two)) = '0', 'a kitchen without dinner is not offered for dinner');
rollback to s; update vendor_meals set active = false where vendor_id = pg_temp.v(3) and meal_type = 'STUDENT';
select pg_temp.ok(pg_temp.as_who(pg_temp.a(31), format('select count(*) from customer_delivery_kitchens(%L, ''dinner'', ''STUDENT'', %L)', pg_temp.d(3), :two)) = '0', 'nor one without that meal');
rollback to s;

\echo --- the database checks the second delivery itself
select pg_temp.ok(pg_temp.place(4, 1, :two, '{lunch,dinner}', :day, pg_temp.sec('dinner', 3, 1)) = 'SECOND_KITCHEN', 'the first kitchen is refused where it does not deliver');
select pg_temp.ok(pg_temp.place(4, 1, :two, '{lunch,dinner}', :day, pg_temp.sec('dinner', 4, 3)) = 'SECOND_KITCHEN', 'so is any kitchen at the far address');
select pg_temp.ok(pg_temp.place(4, 1, :two, '{lunch,dinner}', :day, pg_temp.sec('dinner', 2, 5)) = 'SECOND_KITCHEN', 'and a closed kitchen');
select pg_temp.ok(pg_temp.place(4, 1, :two, '{lunch,dinner}', :day, pg_temp.sec('dinner', 5, 1)) = 'ADDRESS_NOT_FOUND', 'and somebody else''s address');
select pg_temp.ok(pg_temp.place(4, 1, pg_temp.pid('weekly', 7), '{lunch}', :day, pg_temp.sec('dinner', 2, 1)) = 'WRONG_SLOTS', 'a plan with one meal a day has no second address');
select pg_temp.ok(pg_temp.place(4, 1, :two, '{lunch,dinner}', :day, pg_temp.sec('breakfast', 2, 1)) = 'WRONG_SLOTS', 'breakfast is no delivery');
select pg_temp.ok(not exists (select 1 from orders where id = pg_temp.o(4)), 'nothing was left behind');

\echo --- two addresses, two kitchens
select pg_temp.ok(pg_temp.place(5, 1, :two, '{lunch,dinner}', :day, pg_temp.sec('dinner', 3, 3)) = 'done', 'dinner is cooked by the kitchen near the second address');
select pg_temp.ok(pg_temp.n(5, 'lunch', 1, 1) = 7 and pg_temp.n(5, 'dinner', 3, 3) = 7, 'each meal has its own kitchen and address');
select pg_temp.ok((select count(*) = 1 and sum(total_meals) = 14 and sum(remaining_meals) = 14 from subscriptions where order_id = pg_temp.o(5)), 'and all belong to one plan with 14 meals');
select pg_temp.ok((select amount = 1099 and vendor_price = 400 and profit = 1099 - 400 - 500 from orders where id = pg_temp.o(5)), 'the customer pays once, each kitchen earns for its half');
select pg_temp.ok(pg_temp.place(5, 1, :two, '{lunch,dinner}', :day, pg_temp.sec('dinner', 3, 3)) = 'done', 'sending it twice places it once');
select pg_temp.ok((select count(*) = 14 from meals_ledger where order_id = pg_temp.o(5)), '   sending it twice places it once (saved)');
select pg_temp.ok(pg_temp.place(6, 1, :two, '{lunch,dinner}', :day, pg_temp.sec('lunch', 3, 3)) = 'done', 'it works for lunch too');
select pg_temp.ok(pg_temp.n(6, 'lunch', 3, 3) = 7 and pg_temp.n(6, 'dinner', 1, 1) = 7, '   it works for lunch too (saved)');
select pg_temp.ok(pg_temp.place(7, 1, pg_temp.pid('monthly', 60), '{lunch,dinner}', :day, pg_temp.sec('dinner', 3, 3)) = 'done', 'and for the monthly plan');
select pg_temp.ok(pg_temp.n(7, 'lunch', 1, 1) = 30 and pg_temp.n(7, 'dinner', 3, 3) = 30, '   and for the monthly plan (saved)');

\echo --- each kitchen sees only its part
\set k1 'pg_temp.a(21)'
\set k3 'pg_temp.a(23)'
select pg_temp.ok(pg_temp.as_who(:k3, format('select count(*) || string_agg(distinct slot::text, '''') from meals_ledger where order_id = %L', pg_temp.o(5))) = '7evening', 'the second kitchen reads its 7 dinners only');
select pg_temp.ok(pg_temp.as_who(:k1, format('select count(*) || string_agg(distinct slot::text, '''') from meals_ledger where order_id = %L', pg_temp.o(5))) = '7morning', 'the first one its 7 lunches');
select pg_temp.ok(pg_temp.as_who(:k3, format('select string_agg(address_text, '';'') from order_deliveries where order_id = %L', pg_temp.o(5))) like '3 North Lane%' and pg_temp.as_who(:k1, format('select string_agg(address_text, '';'') from order_deliveries where order_id = %L', pg_temp.o(5))) like '1 Home Street%', 'each reads one delivery with one address');
select pg_temp.ok(pg_temp.as_who(:k3, format('select coalesce(customer_address, ''none'') || coalesce(customer_lat::text, ''none'') from orders where id = %L', pg_temp.o(5))) = 'nonenone', 'the order does not tell the other address');
select pg_temp.ok(pg_temp.as_who(:k3, format('select count(*) from addresses where id in (%L, %L)', pg_temp.d(1), pg_temp.d(3))) = '1', 'neither does the address book');
select pg_temp.ok(pg_temp.as_who(:k3, format('select full_name from people where id = %L', pg_temp.a(31))) <> 'null' and pg_temp.as_who(pg_temp.a(24), format('select count(*) from people where id = %L', pg_temp.a(31))) = (select case when exists (select 1 from orders where user_id = pg_temp.a(31) and vendor_id = pg_temp.v(4)) then '1' else '0' end), 'the second kitchen knows the customer, others do not');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(24), format('select (select count(*) from orders where id = %L) + (select count(*) from order_deliveries where order_id = %L)', pg_temp.o(5), pg_temp.o(5))) = '0', 'a third kitchen sees nothing');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(32), format('select count(*) from order_deliveries where order_id = %L', pg_temp.o(5))) = '0' and pg_temp.as_who(pg_temp.a(31), format('select count(*) from order_deliveries where order_id = %L', pg_temp.o(5))) = '2', 'the customer sees both, other customers none');
select pg_temp.ok(pg_temp.as_who(:k3, format('update order_deliveries set vendor_price = 9999 where order_id = %L', pg_temp.o(5))) like 'permission denied%', 'nobody writes to them directly');
select pg_temp.ok(pg_temp.as_who(:k3, format('select (p ->> ''total'') || ''/'' || (p ->> ''left'') from kitchen_customers() c, jsonb_array_elements(c.plans) p where c.id = %L and p ->> ''id'' = (select id::text from subscriptions where order_id = %L)', pg_temp.a(31), pg_temp.o(5))) = '7/7', 'its customer list counts its own meals');
select pg_temp.ok(pg_temp.as_who(:k3, format('select area from kitchen_customers() where id = %L', pg_temp.a(31))) = 'Amer Road', 'and shows the area it delivers to');

\echo --- accepting, cooking, paying
select pg_temp.ok(pg_temp.as_who(:k3, format('select panel_set_meal_status(%L, ''ACCEPTED'')::text', pg_temp.meal(5, 'lunch'))) in ('NOT_ALLOWED', 'null') or pg_temp.as_who(:k3, format('select panel_set_meal_status(%L, ''ACCEPTED'')::text', pg_temp.meal(5, 'lunch'))) = 'NOT_ALLOWED', 'a kitchen cannot touch the other kitchen''s meal');
select pg_temp.ok(pg_temp.as_who(:k1, format('select panel_set_meal_status(%L, ''ACCEPTED'') ->> ''changed''', pg_temp.meal(5, 'lunch'))) = 'true', 'the first kitchen accepts');
select pg_temp.ok((select accepted_at is null from orders where id = pg_temp.o(5)) and (select count(*) = 1 from order_deliveries where order_id = pg_temp.o(5) and accepted_at is not null), 'the order still waits for the second one');
select pg_temp.ok(pg_temp.as_who(:k3, format('select panel_set_meal_status(%L, ''ACCEPTED'') ->> ''changed''', pg_temp.meal(5, 'dinner'))) = 'true', 'then it is confirmed');
select pg_temp.ok((select accepted_at is not null and lower(status::text) = 'accepted' from orders where id = pg_temp.o(5)), '   then it is confirmed (saved)');
select pg_temp.ok((select count(*) = 1 from notifications where order_id = pg_temp.o(5) and title = 'Your order is confirmed'), 'and the customer is told once');
select pg_temp.ok(pg_temp.as_who(:k3, format('select vendor_assign_delivery_partner(%L, %L)::text', pg_temp.o(5), pg_temp.a(11))) = 'true', 'a kitchen''s rider gets only that kitchen''s meals');
select pg_temp.ok((select count(*) = 7 and bool_and(_tifbox_slot(slot::text) = 'dinner') from meals_ledger where order_id = pg_temp.o(5) and delivery_partner_id = pg_temp.a(11)), '   a kitchen''s rider gets only that kitchen''s meals (saved)');
select pg_temp.ok((select vendor_id = pg_temp.v(1) and delivery_partner_id is null from orders where id = pg_temp.o(5)) and pg_temp.n(5, 'lunch', 1, 1) = 7, 'the other kitchen is left alone');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(11), format('select string_agg(address_text, '';'') from order_deliveries where order_id = %L', pg_temp.o(5))) like '3 North Lane%', 'that rider reads only that address');
select pg_temp.ok(pg_temp.as_who(:k3, format('select panel_set_meal_status(%L, ''DELIVERED'')::text', pg_temp.meal(5, 'dinner'))) like '%later day%', 'a meal of a later day cannot be delivered today');
-- The day has come.
select pg_temp.meal(5, 'dinner') as first_dinner \gset
update meals_ledger set delivery_date = pg_temp.today() where id = :'first_dinner';
select pg_temp.ok(pg_temp.as_who(:k3, format('select panel_set_meal_status(%L, %L) ->> ''changed''', pg_temp.meal(5, 'dinner'), x)) = 'true', 'dinner goes to ' || x) from unnest(array['PREPARING', 'READY_FOR_DISPATCH', 'OUT_FOR_DELIVERY', 'DELIVERED']) x;
select pg_temp.ok((select remaining_meals = 13 from subscriptions where order_id = pg_temp.o(5)), 'one meal is counted, once');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(11), format('select submit_cash_collection(%L, 1099)::text', pg_temp.meal(5, 'dinner'))) in ('', 'null'), 'the whole plan is paid once');
select pg_temp.ok((select payment_status::text = 'PAID' from orders where id = pg_temp.o(5)), '   the whole plan is paid once (saved)');
select pg_temp.ok((select sum(amount) = 1099 from cash_collections where order_id = pg_temp.o(5)) and not exists (select 1 from meals_ledger where order_id = pg_temp.o(5) and pending_amount > 0), 'and the other kitchen''s rider has nothing to collect');

\echo --- a kitchen turns down its half
select pg_temp.ok(pg_temp.as_who(:k3, format('select panel_set_meal_status(%L, ''REJECTED'', ''Too far'') ->> ''changed''', pg_temp.meal(7, 'dinner'))) = 'true', 'the second kitchen says no');
select pg_temp.ok(pg_temp.n(7, 'lunch', 1, 1) = 30 and (select count(*) = 30 and bool_and(status::text = 'scheduled') from meals_ledger where order_id = pg_temp.o(7) and vendor_id is null), 'the lunches stay, and the dinners wait for another kitchen');
select pg_temp.ok((select lower(status::text) = 'pending' and vendor_id = pg_temp.v(1) from orders where id = pg_temp.o(7)) and (select status::text = 'active' and remaining_meals = 60 from subscriptions where order_id = pg_temp.o(7)), 'order and plan go on');
select pg_temp.ok(pg_temp.as_who(:k3, format('select count(*) from orders where id = %L', pg_temp.o(7))) = '0', 'that kitchen no longer sees the order');
select pg_temp.ok(exists (select 1 from notifications where order_id = pg_temp.o(7) and title like '%cannot cook your dinner'), 'the customer is told');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(1), format('select admin_override_order_assignment(%L, %L, null, null, ''dinner'')::text', pg_temp.o(7), pg_temp.v(2))) = 'That kitchen does not deliver to the dinner address.', 'TIFBOX cannot choose a kitchen that is too far');
update vendor_locations set geo_lat = 26.955 where vendor_id = pg_temp.v(4);
select pg_temp.ok(pg_temp.as_who(pg_temp.a(1), format('select admin_override_order_assignment(%L, %L, null, null, ''dinner'')::text', pg_temp.o(7), pg_temp.v(4))) = 'true', 'it gives the dinners to one that reaches');
select pg_temp.ok(pg_temp.n(7, 'dinner', 4, 3) = 30 and pg_temp.n(7, 'lunch', 1, 1) = 30, '   it gives the dinners to one that reaches (saved)');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(24), format('select panel_set_meal_status(%L, ''REJECTED'') ->> ''changed''', pg_temp.meal(7, 'dinner'))) = 'true' and pg_temp.as_who(:k1, format('select panel_set_meal_status(%L, ''REJECTED'') ->> ''order_status''', pg_temp.meal(7, 'lunch'))) = 'REJECTED', 'when nobody is left the order ends');
select pg_temp.ok((select status::text = 'expired' from subscriptions where order_id = pg_temp.o(7)) and not exists (select 1 from meals_ledger where order_id = pg_temp.o(7) and _tifbox_rank(status::text) < 5), 'with its plan and meals');

\echo --- changes by TIFBOX
select pg_temp.ok(pg_temp.as_who(pg_temp.a(1), format('select admin_change_address(%L, %L, ''lunch'')', pg_temp.o(5), pg_temp.d(2))) = '7', 'only the lunch address changes');
select pg_temp.ok(pg_temp.n(5, 'lunch', 1, 2) = 7, '   only the lunch address changes (saved)');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(1), format('select admin_change_address(%L, %L, ''lunch'')', pg_temp.o(5), pg_temp.d(3))) like 'The lunch kitchen does not deliver%', 'never to a place its kitchen does not reach');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(1), format('select admin_change_address(%L, %L, ''dinner'')', pg_temp.o(1), pg_temp.d(2))) = '7', 'an ordinary order can be split later');
select pg_temp.ok(pg_temp.n(1, 'lunch', 1, 1) = 7 and pg_temp.n(1, 'dinner', 1, 2) = 7 and (select count(*) = 2 and sum(vendor_price) = 800 from order_deliveries where order_id = pg_temp.o(1)), '   an ordinary order can be split later (saved)');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(1), format('select admin_change_address(%L, %L)', pg_temp.o(2), pg_temp.d(2))) = '14', 'or moved as a whole, as before');
select pg_temp.ok((select customer_address like '2 Office Road%' from orders where id = pg_temp.o(2)) and not exists (select 1 from order_deliveries where order_id = pg_temp.o(2)), '   or moved as a whole, as before (saved)');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(1), format('select admin_plan_meals((select id from subscriptions where order_id = %L), %L, 4, null, true, ''Sorry for the delay'')', pg_temp.o(5), :day + 20)) = '4', 'extra meals keep the kitchen, rider and address of their half');
select pg_temp.ok(pg_temp.n(5, 'lunch', 1, 2) = 9 and (select count(*) = 9 and count(*) filter (where delivery_partner_id = pg_temp.a(11)) = 9 from meals_ledger where order_id = pg_temp.o(5) and vendor_id = pg_temp.v(3)), '   extra meals keep the kitchen, rider and address of their half (saved)');
select pg_temp.ok(pg_temp.as_who(:k3, format('select kitchen_place_hold(gen_random_uuid(), %L, %L, ''{dinner}'', array[(select id from subscriptions where order_id = %L)], ''Gas is out'') ->> ''meals''', :day + 1, :day + 1, pg_temp.o(6))) in ('NOT_ALLOWED', 'There is nothing to hold for these customers on those days.'), 'a hold for a delivery the kitchen does not cook does nothing');
select pg_temp.ok(pg_temp.as_who(:k3, format('select kitchen_place_hold(gen_random_uuid(), %L, %L, ''{lunch}'', array[(select id from subscriptions where order_id = %L)], ''Gas is out'') ->> ''meals''', :day + 1, :day + 1, pg_temp.o(6))) = '1', 'the second kitchen can hold its own meals');
select pg_temp.ok(pg_temp.n(6, 'dinner', 1, 1) = 7, '   the second kitchen can hold its own meals (saved)');

\echo --- cut-off
\set single 'pg_temp.pid(''weekly'', 7)'
update vendor_slots set order_cutoff = pg_temp.clock() + interval '1 second' where vendor_id = pg_temp.v(2);
update orders set created_at = created_at - interval '2 days';
select pg_temp.ok(pg_temp.clock() > '23:59:58' or pg_temp.place(20, 2, :single, '{dinner}', pg_temp.today()) = 'done', 'one second before the cut-off an order for today is taken');
update vendor_slots set order_cutoff = pg_temp.clock() where vendor_id = pg_temp.v(2);
select pg_temp.ok(pg_temp.place(21, 2, :single, '{dinner}', pg_temp.today()) = 'SLOT_CLOSED', 'exactly at the cut-off it is not');
update vendor_slots set order_cutoff = pg_temp.clock() - interval '1 second' where vendor_id = pg_temp.v(2);
select pg_temp.ok(pg_temp.clock() < '00:00:01' or pg_temp.place(21, 2, :single, '{dinner}', pg_temp.today()) = 'SLOT_CLOSED', 'nor after it');
select pg_temp.ok(not exists (select 1 from orders where id = pg_temp.o(21)), 'and no order was made for another day, meal or kitchen');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(31), format('select s ->> ''next'' from jsonb_array_elements(customer_booking_rules(%L) -> ''slots'') s where s ->> ''slot'' = ''dinner''', pg_temp.v(2))) = (pg_temp.today() + 1)::text, 'the next available day is tomorrow');
select pg_temp.ok(pg_temp.place(21, 2, :single, '{dinner}', pg_temp.today() + 1) = 'done', 'which can be ordered, for the meal that was chosen');
select pg_temp.ok((select min(delivery_date) = pg_temp.today() + 1 and count(*) = 7 from meals_ledger where order_id = pg_temp.o(21) and _tifbox_slot(slot::text) = 'dinner'), '   which can be ordered, for the meal that was chosen (saved)');
select pg_temp.ok(pg_temp.place(22, 2, :single, '{lunch}', pg_temp.today() + 9) = 'done', 'and so can a later day');
select pg_temp.ok((select start_date::date = pg_temp.today() + 9 from orders where id = pg_temp.o(22)), '   and so can a later day (saved)');
update system_settings set value = '"23:59:59"' where key = 'eveningCutoff';
update system_settings set value = '"00:00"' where key = 'morningCutoff';
update vendor_slots set order_cutoff = null;
select pg_temp.ok(pg_temp.place(23, 2, :single, '{dinner}', pg_temp.today()) = 'done' and pg_temp.place(24, 2, :single, '{lunch}', pg_temp.today()) = 'SLOT_CLOSED', 'without its own time a kitchen follows TIFBOX, lunch and dinner apart');
select pg_temp.ok(pg_temp.place(24, 2, :two, '{lunch,dinner}', pg_temp.today()) = 'SLOT_CLOSED', 'a plan with both cannot start when one is closed');
update vendor_slots set order_cutoff = '00:00' where vendor_id = pg_temp.v(3);
update system_settings set value = '"23:59:59"' where key = 'morningCutoff';
select pg_temp.ok(pg_temp.place(25, 1, :two, '{lunch,dinner}', pg_temp.today(), pg_temp.sec('dinner', 3, 3)) = 'SLOT_CLOSED' and pg_temp.place(25, 1, :two, '{lunch,dinner}', pg_temp.today()) = 'done', 'each kitchen''s own cut-off counts for its delivery');
select pg_temp.ok(pg_temp.place(26, 1, :single, '{lunch}', pg_temp.today() - 1) = 'BAD_DATE' and pg_temp.place(26, 1, :single, '{lunch}', pg_temp.today() + 61) = 'BAD_DATE' and pg_temp.place(26, 1, :single, '{lunch}', null) = 'BAD_DATE', 'no past day, no day too far ahead, no missing day');

\echo --- weekdays
update vendor_slots set days = array(select x from generate_series(1, 7) x where x <> extract(isodow from :day)::int) where vendor_id = pg_temp.v(2);
update orders set created_at = created_at - interval '2 days';
select pg_temp.ok(pg_temp.place(30, 2, :single, '{lunch}', :day) = 'NOT_A_DELIVERY_DAY', 'an order cannot start on a day off');
select pg_temp.ok(pg_temp.place(30, 2, :single, '{lunch}', :day - 2) = 'done', 'a plan skips the day off and keeps its 7 meals');
select pg_temp.ok((select count(*) = 7 and max(delivery_date) = :day + 5 and count(*) filter (where delivery_date = :day) = 0 from meals_ledger where order_id = pg_temp.o(30)), '   a plan skips the day off and keeps its 7 meals (saved)');
select pg_temp.ok((select (expiry_date at time zone 'Asia/Kolkata')::date > :day + 5 from subscriptions where order_id = pg_temp.o(30)), 'and does not end before the last one');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(31), format('select count(*) from customer_delivery_kitchens(%L, ''dinner'', ''STUDENT'', %L, %L) where vendor_id = %L and not on_start and next_day = %L', pg_temp.d(2), :two, :day, pg_temp.v(2), :day + 1)) = '1', 'the list of kitchens says when it can start');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(1), 'update vendor_slots set days = ''{8}''') like '%vendor_slots_days_ok%' and pg_temp.as_who(pg_temp.a(1), 'update vendor_slots set days = ''{}''') like '%vendor_slots_days_ok%', 'wrong weekdays are refused');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(22), 'update vendor_slots set days = ''{1,2}''') = 'NOT_ALLOWED', 'and a kitchen asks TIFBOX to change its days');
update vendor_slots set days = null;

\echo --- holidays
select pg_temp.ok(pg_temp.as_who(:k1, format('select admin_add_holiday(gen_random_uuid(), %L, %L, ''{lunch,dinner}'', ''Diwali'')::text', :day, :day)) = 'NOT_ALLOWED', 'only TIFBOX adds a holiday');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(2), format('select kitchen_place_hold(gen_random_uuid(), %L, %L, ''{lunch}'', null, ''Repairs'', %L)::text', :day, :day, pg_temp.v(2))) like '{%' or pg_temp.as_who(pg_temp.a(1), format('select kitchen_place_hold(gen_random_uuid(), %L, %L, ''{lunch}'', null, ''Repairs'', %L)::text', :day, :day, pg_temp.v(2))) like '{%', 'one kitchen is already closed for lunch');
create temp table before_ as select id, delivery_date, vendor_id from meals_ledger;
select pg_temp.ok(pg_temp.as_who(pg_temp.a(1), format('select admin_add_holiday(%L, %L, %L, ''{lunch,dinner}'', ''Diwali'') ->> ''kitchens''', pg_temp.o(99), :day, :day)) = '4', 'a holiday closes every open kitchen');
select pg_temp.ok(not exists (select 1 from meals_ledger where delivery_date = :day and vendor_id is not null and vendor_id <> pg_temp.v(5) and _tifbox_rank(status::text) <= 1 and lower(status::text) <> 'held'), 'nothing is delivered that day');
select pg_temp.ok((select count(*) = 14 and count(*) filter (where delivery_date > :day + 6) = 2 from meals_ledger where order_id = pg_temp.o(3)), 'the meals move to the end of the plan');
select pg_temp.ok(pg_temp.place(40, 1, :single, '{dinner}', :day) = 'KITCHEN_ON_HOLD' and pg_temp.place(40, 1, :single, '{dinner}', :day + 1) = 'done', 'orders cannot start on a holiday, but can the day after');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(1), 'select count(*) || reason || kitchens from admin_holidays() group by reason, kitchens') = '1Diwali4', 'the holiday is listed once');
update vendors set is_active = true where id = pg_temp.v(5);
select pg_temp.ok(exists (select 1 from kitchen_holds where vendor_id = pg_temp.v(5) and holiday_id = pg_temp.o(99)), 'a kitchen that opens later keeps it');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(1), format('select admin_end_holiday(%L)::text', pg_temp.o(99))) like '{%', 'taking it back puts every meal back');
select pg_temp.ok(not exists (select 1 from meals_ledger m join before_ b using (id) where m.delivery_date <> b.delivery_date), '   taking it back puts every meal back (saved)');
select pg_temp.ok(pg_temp.place(41, 1, :single, '{dinner}', :day) = 'done' and pg_temp.place(42, 2, :single, '{lunch}', :day) = 'KITCHEN_ON_HOLD', 'the day is open again, except where the kitchen itself is closed');

\echo --- who may call what
select pg_temp.ok(not has_function_privilege('anon', 'customer_booking_rules(uuid)', 'execute') and not has_function_privilege('authenticated', '_tifbox_split(uuid)', 'execute') and not has_function_privilege('authenticated', '_tifbox_assign(uuid,uuid,uuid,text,text)', 'execute'), 'helpers stay private');
select pg_temp.ok((select count(*) = 1 from pg_proc where proname = 'customer_place_order') and (select count(*) = 1 from pg_proc where proname = 'admin_change_address'), 'there is one version of each function');
rollback;
