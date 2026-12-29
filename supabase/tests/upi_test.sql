-- UPI payment. Run on a LOCAL database with freshly loaded sample data. Everything is rolled back.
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


create or replace function pg_temp.upi(n int, kitchen int, second jsonb default null, wallet boolean default false, expected numeric default 1099, start int default 3) returns text language plpgsql as $$
declare r text; begin
  r := pg_temp.as_who(pg_temp.a(31), format('select customer_place_order(%L, %L, %L, %L, %L, %L, %L, 1099, %s, null, %L, %L, %L)::text', pg_temp.o(n), pg_temp.v(kitchen), pg_temp.pid('weekly', 14), 'STUDENT', '{lunch,dinner}', pg_temp.today() + start, pg_temp.d(1), expected, wallet, second, 'upi'));
  return case when r like '{%' then 'done' else r end; end $$;
create or replace function pg_temp.state(n int, who int default 31) returns text language sql as $$ select coalesce((pg_temp.as_who(pg_temp.a(who), format('select customer_payment(%L)::text', pg_temp.o(n))))::jsonb ->> 'state', '-') $$;
create or replace function pg_temp.path(n int, who int default 31) returns text language sql as $$ select pg_temp.a(who) || '/' || pg_temp.o(n) || '/proof.jpg' $$;
create or replace function pg_temp.up(n int, who int default 31, owner int default 31) returns text language sql as $$ select pg_temp.as_who(pg_temp.a(who), format('insert into storage.objects (bucket_id, name) values (%L, %L)', 'payment-proofs', pg_temp.path(n, owner))) $$;
create or replace function pg_temp.pay(n int, ref text, who int default 31) returns text language sql as $$ select pg_temp.as_who(pg_temp.a(who), format('select customer_submit_payment(%L, %L, %L)::text', pg_temp.o(n), ref, pg_temp.path(n))) $$;
create or replace function pg_temp.p(n int) returns uuid language sql as $$ select id from payments where order_id = pg_temp.o(n) order by created_at desc, status = 'submitted' desc, id limit 1 $$;
create or replace function pg_temp.answer(who int, n int, ok boolean, why text default null) returns text language sql as $$ select pg_temp.as_who(pg_temp.a(who), format('select kitchen_review_payment(%L, %L, %L)::text', pg_temp.p(n), ok, why)) $$;
create or replace function pg_temp.step(who int, n int, s text) returns text language sql as $$ select pg_temp.as_who(pg_temp.a(who), format('select panel_set_meal_status(%L, %L)::text', pg_temp.meal(n, 'lunch'), s)) $$;
insert into addresses (id, user_id, type, details, locality, city, pincode, latitude, longitude) values (pg_temp.d(1), pg_temp.a(31), 'Home', '1 Home Street', 'Gaurav Path', 'Jaipur', '302017', 26.8570, 75.8090), (pg_temp.d(2), pg_temp.a(31), 'Office', '2 Office Road', 'Malviya Nagar', 'Jaipur', '302017', 26.8600, 75.8120);

\echo --- who offers it
select pg_temp.ok((customer_booking_rules(pg_temp.v(1)) ->> 'upi')::boolean and not (customer_booking_rules(pg_temp.v(2)) ->> 'upi')::boolean, 'only a kitchen with a UPI id offers UPI');
select pg_temp.ok(pg_temp.upi(1, 2) = 'UPI_OFF', 'an order with UPI at another kitchen is refused');
select pg_temp.ok(pg_temp.upi(1, 1, pg_temp.sec('dinner', 2, 2)) = 'UPI_ONE_KITCHEN', 'and so is one payment for two kitchens');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(31), 'select upi_id from vendors limit 1') like '%permission denied%', 'nobody can list the UPI ids');
\echo --- pay
select pg_temp.ok(pg_temp.upi(1, 1) = 'done' and pg_temp.state(1) = 'waiting', 'the order waits for the payment');
select pg_temp.ok(pg_temp.upi(1, 1) = 'done' and (select count(*) = 1 from orders where id = pg_temp.o(1)), 'placing it again makes no second order');
select pg_temp.ok((select payment_status::text = 'PENDING' and payment_method = 'upi' and amount = 1099 from orders where id = pg_temp.o(1)), 'and is not paid');
select pg_temp.ok(pg_temp.step(21, 1, 'ACCEPTED') = 'NOT_PAID_YET' and pg_temp.step(1, 1, 'PREPARING') = 'NOT_PAID_YET', 'neither kitchen nor admin can start it');
select pg_temp.ok(pg_temp.pay(1, '123456789012') = 'PROOF_MISSING', 'a number without a screenshot is not enough');
select pg_temp.ok(pg_temp.up(1, 32, 31) like '%row-level security%', 'nobody uploads into the folder of someone else');
select pg_temp.ok(pg_temp.up(1, 32, 32) like '%row-level security%', 'nor for the order of someone else');
select pg_temp.up(1) as u \gset
select pg_temp.ok(:'u' in ('done', 'null'), 'the customer uploads the screenshot');
select pg_temp.ok(pg_temp.pay(1, '12345') = 'BAD_REFERENCE' and pg_temp.pay(1, 'abcdefghijkl') = 'BAD_REFERENCE', 'the UPI number has 12 digits');
select pg_temp.ok(pg_temp.pay(1, '123456789012', 32) = 'ORDER_NOT_FOUND', 'only the own order can be paid');
select pg_temp.ok(pg_temp.pay(1, '1234 5678 9012') in ('done', 'null', '') and pg_temp.state(1) = 'checking', 'then the kitchen checks it');
select pg_temp.ok(pg_temp.pay(1, '999956789012') = 'PAYMENT_IN_CHECK', 'one at a time');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(31), format('select customer_pay_cash_instead(%L)::text', pg_temp.o(1))) = 'PAYMENT_IN_CHECK', 'no change to cash while it is checked');
\echo --- privacy
select pg_temp.ok(pg_temp.as_who(pg_temp.a(21), format('select count(*)::text from storage.objects where name = %L', pg_temp.path(1))) = '1', 'the kitchen sees the screenshot');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(22), format('select count(*)::text from storage.objects where name = %L', pg_temp.path(1))) = '0' and pg_temp.as_who(pg_temp.a(32), format('select count(*)::text from storage.objects where name = %L', pg_temp.path(1))) = '0' and pg_temp.as_who(pg_temp.a(11), format('select count(*)::text from storage.objects where name = %L', pg_temp.path(1))) = '0', 'other kitchens, customers and riders do not');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(22), 'select count(*)::text from payments') = '0' and pg_temp.as_who(pg_temp.a(21), format('select count(*)::text from payments where order_id = %L', pg_temp.o(1))) = '1', 'the same for the record');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(31), $q$update payments set status = 'captured'$q$) like '%permission denied%' and pg_temp.as_who(pg_temp.a(31), format('insert into payments (order_id, amount, status) values (%L, 1, %L)', pg_temp.o(1), 'captured')) like '%permission denied%', 'nobody writes a payment directly');
select pg_temp.ok(pg_temp.answer(31, 1, true) = 'NOT_ALLOWED' and pg_temp.answer(22, 1, true) = 'NOT_ALLOWED' and pg_temp.answer(11, 1, true) = 'NOT_ALLOWED', 'only its kitchen or an admin confirms it');
\echo --- answer
select pg_temp.ok(pg_temp.answer(21, 1, false) = 'REASON_NEEDED', 'a refusal needs a reason');
select pg_temp.ok(pg_temp.answer(21, 1, false, 'Not in our bank account') in ('done', 'null', '') and pg_temp.state(1) = 'refused', 'the kitchen did not get it');
select pg_temp.ok(exists (select 1 from notifications where user_id = pg_temp.a(31) and kind = 'payment' and body like 'Not in our bank%'), 'and the customer is told why');
select pg_temp.ok(pg_temp.pay(1, '123456789012') in ('done', 'null', ''), 'the customer sends it again');
select pg_temp.answer(21, 1, true) as u \gset
select pg_temp.ok(:'u' in ('done', 'null', '') and pg_temp.state(1) = 'paid' and (select payment_status::text = 'PAID' from orders where id = pg_temp.o(1)), 'now it is received and the order is paid');
select pg_temp.ok(pg_temp.answer(21, 1, false, 'Changed my mind') = 'PAYMENT_ANSWERED', 'an answer is final');
select pg_temp.ok(pg_temp.step(21, 1, 'ACCEPTED') like '%ACCEPTED%', 'the kitchen accepts the order');
select pg_temp.ok(coalesce((select sum(pending_amount) from meals_ledger where order_id = pg_temp.o(1)), 0) = 0, 'the rider has no cash to collect');
select pg_temp.ok((pg_temp.as_who(pg_temp.a(1), format('select paid::text || due::text from admin_order_money(%L)', pg_temp.o(1)))) = '1099.000', 'the panel counts it as paid');
\echo --- the same number twice, cash instead, wallet
select pg_temp.ok(pg_temp.upi(2, 1) = 'done' and pg_temp.up(2) in ('done', 'null') and pg_temp.pay(2, '123456789012') = 'REFERENCE_USED', 'one transfer pays one order');
select pg_temp.as_who(pg_temp.a(31), format('select customer_pay_cash_instead(%L)::text', pg_temp.o(2))) as u \gset
select pg_temp.ok(:'u' in ('done', 'null', '') and pg_temp.state(2) = '-' and (select payment_method = 'cod' from orders where id = pg_temp.o(2)), 'cash instead');
select pg_temp.ok(pg_temp.step(21, 2, 'ACCEPTED') like '%ACCEPTED%', 'which the kitchen can accept');
update profiles set wallet_balance = 5000 where id = pg_temp.a(31);
select pg_temp.upi(3, 1, null, true, 0) as u \gset
select pg_temp.ok(:'u' = 'done' and (select payment_status::text = 'PAID' and payment_method = 'cod' from orders where id = pg_temp.o(3)), 'nothing to pay when the wallet covers it');
update profiles set wallet_balance = 0 where id = pg_temp.a(31);
\echo --- settings
update system_settings set value = 'false' where key = 'codEnabled';
select pg_temp.ok(pg_temp.upi(4, 1) = 'done' and pg_temp.place(5, 1, pg_temp.pid('weekly', 14), '{lunch,dinner}', pg_temp.today() + 3) = 'COD_DISABLED', 'with cash switched off, UPI still works and cash does not');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(31), format('select customer_pay_cash_instead(%L)::text', pg_temp.o(4))) = 'COD_DISABLED', 'also not later');
update system_settings set value = 'true' where key = 'codEnabled'; update system_settings set value = 'false' where key = 'upiEnabled';
select pg_temp.ok(pg_temp.upi(6, 1) = 'UPI_OFF', 'an admin can switch UPI off'); update system_settings set value = 'true' where key = 'upiEnabled';
\echo --- too late
select pg_temp.ok(_tifbox_end_unpaid() = 0, 'nothing ends early');
update meals_ledger set delivery_date = delivery_date - 4 where order_id = pg_temp.o(4);
select pg_temp.ok(pg_temp.state(4) = 'late' and pg_temp.up(4) in ('done', 'null') and pg_temp.pay(4, '777756789012') = 'PAYMENT_LATE', 'after the cut-off no payment is taken');
select _tifbox_end_unpaid() as u \gset
select pg_temp.ok(:u = 1 and pg_temp.state(4) = 'ended' and not exists (select 1 from meals_ledger where order_id = pg_temp.o(4) and status::text <> 'CANCELLED'), 'and the order ends by itself');
\echo --- a paid order that is turned down
select pg_temp.ok(pg_temp.upi(7, 1) = 'done' and pg_temp.up(7) in ('done', 'null') and pg_temp.pay(7, '888856789012') in ('done', 'null', '') and pg_temp.answer(1, 7, true) in ('done', 'null', ''), 'an admin can confirm a payment too');
select pg_temp.step(21, 7, 'REJECTED') as u \gset
select pg_temp.ok(:'u' like '%REJECTED%' and exists (select 1 from notifications where order_id = pg_temp.o(7) and body like 'TIFBOX will return your UPI payment.%'), 'the customer hears that the money comes back');
select pg_temp.as_who(pg_temp.a(1), format('select admin_record_refund(%L, 1099, %L, %L)::text', pg_temp.o(7), 'upi', 'Kitchen closed')) as u \gset
select pg_temp.ok(:'u' in ('done', 'null', ''), 'and the admin records the refund');
\echo --- the UPI id of a kitchen
select pg_temp.ok(pg_temp.as_who(pg_temp.a(22), $q$select kitchen_save_upi('not an id', 'Desi')::text$q$) = 'BAD_UPI' and pg_temp.as_who(pg_temp.a(22), $q$select kitchen_save_upi('desi@ybl', '')::text$q$) = 'BAD_UPI_NAME', 'a wrong id or no name is refused');
select pg_temp.as_who(pg_temp.a(22), $q$select kitchen_save_upi('Desi@YBL', 'Desi Rasoi')::text$q$) as u \gset
select pg_temp.ok(:'u' in ('done', 'null', '') and (pg_temp.as_who(pg_temp.a(22), 'select kitchen_upi()::text')::jsonb ->> 'upi_id') = 'desi@ybl', 'a kitchen saves its own');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(22), format('select kitchen_save_upi(%L, %L, %L)::text', 'thief@ybl', 'Thief', pg_temp.v(1))) in ('done', 'null', '') and (select upi_id = 'annapurna@okaxis' from vendors where id = pg_temp.v(1)), 'but never that of another');
select pg_temp.ok(pg_temp.as_who(pg_temp.a(31), $q$select kitchen_save_upi('me@ybl', 'Me')::text$q$) = 'NOT_ALLOWED', 'and a customer none');
select pg_temp.ok((select count(*) >= 2 from audit_logs where action = 'UPI_ID_CHANGED'), 'every change is written down');
rollback;
