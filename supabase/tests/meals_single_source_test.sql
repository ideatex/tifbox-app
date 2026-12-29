-- Run on a LOCAL database that has every migration and the panel's seed data. Everything is rolled back.
--   psql -d tdev -f supabase/tests/meals_single_source_test.sql
begin;
create or replace function pg_temp.ok(p boolean, what text) returns text language sql as $$ select case when p then 'ok   ' else 'FAIL ' end || what $$;
create or replace function pg_temp.tryit(q text) returns text language plpgsql as $$ begin execute q; return 'done'; exception when others then return sqlerrm; end $$;
create or replace function pg_temp.types(v uuid) returns text language sql as $$ select coalesce(string_agg(meal_type, ',' order by meal_type), '') from customer_meal_categories(v, 26.855, 75.807) $$;
create temp table was as select (select count(*) from orders) o, (select count(*) from subscriptions) s, (select count(*) from meals_ledger) l, (select count(*) from vendor_meals) m;
grant select on was to authenticated; grant execute on all functions in schema pg_temp to authenticated;
\set k '''b0000000-0000-4000-8000-000000000002'''
\set kitchen '''{"sub":"a0000000-0000-4000-8000-000000000022","role":"authenticated"}'''
\set admin '''{"sub":"a0000000-0000-4000-8000-000000000001","role":"authenticated"}'''
select pg_temp.ok(pg_temp.types(:k) = 'HEALTHY,OFFICE,STUDENT', 'three meals on sale, three offered');
update vendor_meals set active = false where vendor_id = :k and meal_type = 'OFFICE';
select pg_temp.ok(pg_temp.types(:k) = 'HEALTHY,STUDENT', 'a meal switched off is not offered');
update vendor_meals set active = false where vendor_id = :k;
select pg_temp.ok(pg_temp.types(:k) = '', 'every meal switched off: nothing is offered');
delete from vendor_meals where vendor_id = :k; delete from vendor_prices where vendor_id = :k;
select pg_temp.ok(pg_temp.types(:k) = 'HEALTHY,OFFICE,STUDENT', 'a kitchen that never had meals still offers the standard types');
insert into vendor_meals (vendor_id, meal_type, title, price) values (:k, 'STUDENT', 'One', 80);
select pg_temp.ok(pg_temp.tryit(format('insert into vendor_meals (vendor_id, meal_type, title, price) values (%L, %L, %L, 80)', :k, 'student thali', 'Two')) like '%already offers a Student meal%', 'a second active meal of the type is refused');
insert into vendor_meals (vendor_id, meal_type, title, price, active) values (:k, 'STUDENT', 'Two', 80, false);
select pg_temp.ok(pg_temp.tryit(format('update vendor_meals set active = true where vendor_id = %L and title = %L', :k, 'Two')) like '%already offers%', 'nor can it be switched on');
select pg_temp.ok(pg_temp.tryit(format('update vendor_meals set title = %L where vendor_id = %L and title = %L', 'Uno', :k, 'One')) = 'done', 'the active meal can still be edited');
select set_config('request.jwt.claims', :kitchen, true); set local role authenticated;
select pg_temp.ok(pg_temp.tryit(format('insert into vendor_meals (vendor_id, meal_type, title, price) values (%L, %L, %L, 0)', 'b0000000-0000-4000-8000-000000000001', 'OFFICE', 'Mine')) <> 'done', 'a kitchen cannot add a meal to another kitchen');
reset role; select set_config('request.jwt.claims', :admin, true); set local role authenticated;
select pg_temp.ok(pg_temp.tryit(format('insert into vendor_meals (vendor_id, meal_type, title, price) values (%L, %L, %L, 90)', :k, 'OFFICE', 'New')) = 'done', 'an admin can add a meal');
select pg_temp.ok(pg_temp.types(:k) = 'OFFICE,STUDENT', 'and the app offers it');
reset role;
select pg_temp.ok((select (o, s, l) from was) = (select ((select count(*) from orders), (select count(*) from subscriptions), (select count(*) from meals_ledger))), 'orders, subscriptions and scheduled meals are unchanged');
rollback;
