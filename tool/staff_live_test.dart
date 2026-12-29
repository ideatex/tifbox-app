// The rider and kitchen apps' real queries against a LOCAL database, and what
// the admin panel then reads. Never point this at the live project.
//
//   cd ../tifbox_admin && DEV_DB=postgres://authenticator@127.0.0.1:55432/tdev node dev/stack.mjs
//   flutter test tool/staff_live_test.dart
import 'dart:typed_data';

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tifbox/core/errors.dart';
import 'package:tifbox/data/journey.dart';
import 'package:tifbox/data/models.dart';
import 'package:tifbox/kitchen/kitchen_live.dart';
import 'package:tifbox/kitchen/kitchen_state.dart';
import 'package:tifbox/partner/partner_live.dart';
import 'package:tifbox/partner/partner_state.dart';
import 'package:tifbox/staff/staff_meal.dart';

const _pw = 'Tifbox-dev-1';
const rider1 = 'a0000000-0000-4000-8000-000000000011', rider2 = 'a0000000-0000-4000-8000-000000000012';
SupabaseClient client() => SupabaseClient('http://127.0.0.1:54321', 'anon', authOptions: const AuthClientOptions(autoRefreshToken: false, authFlowType: AuthFlowType.implicit));

Matcher refused(String code) => throwsA(isA<ApiException>().having((e) => e.code, 'code', code));

// Changes that the apps and the panel are not allowed to make.
String sql(String q) {
  final r = Process.runSync(Platform.environment['PSQL'] ?? 'C:/Program Files/PostgreSQL/17/bin/psql.exe', ['-h', '127.0.0.1', '-p', '55432', '-U', 'postgres', '-d', 'tdev', '-qAt', '-v', 'ON_ERROR_STOP=1', '-c', q]);
  if (r.exitCode != 0) throw StateError('${r.stderr}');
  return '${r.stdout}'.trim();
}

void main() {
  final admin = client();
  final kc = client(), rc = client();
  final kitchen = KitchenState(LiveKitchenApi(client: kc)), rider = PartnerState(LivePartnerApi(client: rc));
  final today = KitchenState.today;
  Future<Map<String, dynamic>> row(String table, String id) => admin.from(table).select().eq('id', id).single();

  setUpAll(() async {
    await admin.auth.signInWithPassword(email: 'admin@dev.local', password: _pw);
    await kitchen.api.signIn('kitchen1@dev.local', _pw);
    await kitchen.signedIn();
    await rider.api.signIn('rider1@dev.local', _pw);
    await rider.signedIn();
  });

  test('each app refuses the other accounts', () async {
    for (final who in ['customer1', 'rider1', 'admin']) {
      final a = LiveKitchenApi(client: client());
      await a.signIn('$who@dev.local', _pw);
      await expectLater(a.load(), refused('ACCOUNT_BLOCKED'), reason: who);
    }
    final b = LivePartnerApi(client: client());
    await b.signIn('kitchen1@dev.local', _pw);
    await expectLater(b.load(), refused('ACCOUNT_BLOCKED'));
    await expectLater(b.signIn('rider1@dev.local', 'wrong'), refused('invalid_credentials'));
  });

  test('a blocked rider is signed out at the next refresh', () async {
    final s = PartnerState(LivePartnerApi(client: client()));
    await s.api.signIn('rider3@dev.local', _pw);
    await s.signedIn();
    const id = 'a0000000-0000-4000-8000-000000000013';
    await admin.from('profiles').update({'status': 'blocked'}).eq('id', id);
    await s.refresh();
    await admin.from('profiles').update({'status': 'active'}).eq('id', id);
    expect(s.loggedIn, isFalse);
    expect(s.notice, contains('blocked'));
  });

  test('duty shows in the panel', () async {
    if (rider.onDuty) await rider.act(() => rider.api.endDuty(km: 12060, expected: rider.cashInHand, handedIn: rider.cashInHand));
    expect(rider.onDuty, isFalse);
    expect((await row('profiles', rider1))['is_on_duty'], isFalse);
    await rider.act(() => rider.api.startDuty(km: 100));
    await rider.act(() => rider.api.startDuty(km: 100)); // a repeated tap
    expect(rider.data.sessions.where((s) => s.open).length, 1);
    expect(rider.duty!.startKm, 100);
    expect((await row('profiles', rider1))['is_on_duty'], isTrue);
  });

  test('an order from new to box returned, across both apps', () async {
    // A customer orders for tomorrow; the test then moves it to today.
    final c = client();
    await c.auth.signInWithPassword(email: 'customer13@dev.local', password: _pw);
    final uid = c.auth.currentUser!.id;
    final kid = kitchen.data.kitchen.id;
    final address = await c.from('addresses').select('id').eq('user_id', uid).limit(1).single();
    final quotes = (await c.rpc<List<dynamic>>('customer_plan_quotes', params: {'p_vendor_id': kid, 'p_meal_type': 'OFFICE', 'p_lat': 26.855, 'p_lng': 75.807, 'p_address': 'Malviya Nagar, Jaipur, 302017'})).cast<Map<String, dynamic>>();
    final q = quotes.firstWhere((q) => q['plan_type'] == 'weekly' && q['meals_per_day'] == 1);
    final id = newRequestId();
    await c.rpc<dynamic>('customer_place_order', params: {
      'p_request_id': id, 'p_vendor_id': kid, 'p_plan_id': q['plan_id'], 'p_meal_type': 'OFFICE', 'p_slots': ['lunch'], 'p_start_date': isoDate(today.add(const Duration(days: 1))), 'p_address_id': address['id'], 'p_plan_price': q['price'], 'p_expected_total': q['price'], //
    });

    final before = kitchen.data.orders.length;
    await kitchen.refresh();
    expect(kitchen.data.orders.length, before + 1);
    expect(kitchen.newOrders, greaterThan(0));
    final o = kitchen.data.orders.firstWhere((o) => o.id == id);
    expect(o.meals.length, 7);
    expect(o.share, greaterThan(0));
    expect(kitchen.data.meals.any((m) => m.orderId == id), isTrue);
    expect(kitchen.on(o.meals.first.date).any((m) => m.orderId == id), isFalse, reason: 'not on the cooking list before it is accepted');

    await kitchen.act(() => kitchen.api.accept(o));
    expect(kitchen.data.orders.any((x) => x.id == id), isFalse);
    expect((await row('order_shares', id))['status'], 'ACCEPTED');
    expect(kitchen.on(o.meals.last.date.subtract(const Duration(days: 2))).any((m) => m.orderId == id), isTrue);

    final first = o.meals.first.id;
    sql("update meals_ledger set delivery_date = '${isoDate(today)}' where id = '$first'");
    await kitchen.act(() => kitchen.api.assign(id, rider1));
    for (final to in [MealStage.cooking, MealStage.packed]) {
      await kitchen.act(() => kitchen.api.move(kitchen.byId(first)!, to));
      expect(kitchen.byId(first)!.stage, to);
    }
    await rider.refresh();
    expect(rider.newlyAssigned, greaterThan(0));
    var m = rider.byId(first)!;
    expect(m.stage, MealStage.packed);
    expect(m.kitchenPhone, isNotNull);
    expect(m.address, isNotEmpty);
    expect(m.due, q['price']);

    // Another rider cannot touch it, and a rider cannot cook.
    final other = LivePartnerApi(client: client());
    await other.signIn('rider2@dev.local', _pw);
    await expectLater(other.pickUp(m), refused('NOT_ALLOWED'));
    await expectLater(rider.api.pickUp(StaffMeal(id: newRequestId(), orderId: '', userId: '', date: today, slot: MealSlot.lunch, stage: MealStage.packed, customer: '')), throwsA(isA<ApiException>()));

    await rider.act(() => rider.api.pickUp(m));
    m = rider.byId(first)!;
    expect(m.stage, MealStage.onTheWay);

    final hand = rider.cashInHand;
    await rider.act(() => rider.api.deliver(m, 100));
    expect(rider.byId(first)!.stage, MealStage.delivered);
    expect(rider.cashInHand, hand + 100);
    expect((await row('order_shares', id))['payment_status'], 'PARTIAL');
    // The same tap again, as after a lost answer: nothing is recorded twice.
    await rider.api.deliver(m, 100);
    expect((await admin.from('cash_collections').select().eq('order_id', id)).length, 1);

    // The rest is asked for at the next delivery. A screen with an old amount is refused.
    final second = o.meals[1].id;
    sql("update meals_ledger set delivery_date = '${isoDate(today)}' where id = '$second'");
    await rider.refresh();
    await rider.act(() => rider.api.pickUp(rider.byId(second)!));
    final rest = rider.byId(second)!;
    expect(rest.due, (q['price'] as num) - 100);
    await expectLater(rider.api.deliver(rest.copyWith(due: q['price'] as num), q['price'] as num), refused('DUE_CHANGED'));
    expect(rider.boxesToCollect(rest).map((b) => b.id), contains(first));
    await rider.act(() => rider.api.deliver(rest, rest.due));
    await rider.act(() => rider.api.boxBack(rider.byId(first)!));
    expect(rider.byId(first)!.stage, MealStage.boxBack);
    final order = await row('order_shares', id);
    expect(order['payment_status'], 'PAID');
    final cash = await admin.from('cash_collections').select('amount,delivery_partner_id').eq('order_id', id);
    expect(cash.fold<num>(0, (a, r) => a + (r['amount'] as num)), q['price']);
    expect(cash.map((r) => r['delivery_partner_id']).toSet(), {rider1});

    // One meal off, one meal failed: the order goes on.
    final third = kitchen.data.meals.firstWhere((x) => x.id == o.meals[2].id);
    await kitchen.act(() => kitchen.api.cancelMeal(third, 'Kitchen is closed'));
    expect(kitchen.byId(third.id)!.stage, MealStage.cancelled);
    final fourth = o.meals[3].id;
    sql("update meals_ledger set delivery_date = '${isoDate(today)}' where id = '$fourth'");
    await rider.refresh();
    expect(rider.byId(fourth)!.due, 0, reason: 'the order is paid');
    await rider.act(() => rider.api.pickUp(rider.byId(fourth)!));
    await rider.act(() => rider.api.fail(rider.byId(fourth)!, 'Address not found'));
    expect(rider.byId(fourth)!.stage, MealStage.cancelled);
    expect((await row('order_shares', id))['status'], 'ACCEPTED');
    final log = await admin.from('order_status_logs').select('metadata').eq('meal_ledger_id', fourth);
    expect('$log', contains('Address not found'));

    // Handing the order to someone else takes it off this rider's list.
    await kitchen.act(() => kitchen.api.assign(id, rider2));
    await rider.refresh();
    expect(rider.data.meals.where((x) => x.orderId == id && x.stage.isOpen), isEmpty);
    await kitchen.act(() => kitchen.api.assign(id, null));
    expect(kitchen.data.meals.where((x) => x.orderId == id && x.stage.isOpen).every((x) => x.riderId == null), isTrue);
  });

  test('rejecting ends a new order', () async {
    final o = kitchen.data.orders.firstOrNull;
    if (o == null) return markTestSkipped('no other new order in the seed');
    await kitchen.act(() => kitchen.api.reject(o, 'Too many orders'));
    expect((await row('order_shares', o.id))['status'], 'REJECTED');
  });

  test('box counts pass between kitchen, rider and panel', () async {
    await kitchen.act(() => kitchen.api.saveBoxes(date: today, evening: true, riderId: rider1, given: 6, back: 0));
    await rider.refresh();
    Handover h() => rider.data.handovers.firstWhere((h) => h.date == today && h.evening);
    expect(h().waitsForRider, isTrue);
    expect(rider.kitchenOf(h()), kitchen.data.kitchen.name);
    await rider.act(() => rider.api.confirmReceived(h()));
    expect(h().status, 'received_confirmed');
    await rider.act(() => rider.api.confirmReturned(h(), 4));
    await kitchen.refresh();
    final k = kitchen.data.handovers.firstWhere((h) => h.date == today && h.evening && h.riderId == rider1);
    expect((k.back, k.status, k.riderName), (4, 'return_pending', 'Ramesh Kumar'));
    await kitchen.act(() => kitchen.api.saveBoxes(date: today, evening: true, riderId: rider1, given: 6, back: 6));
    final rows = await admin.from('tiffin_handovers').select('status,kitchen:vendors!vendor_id(full_name:business_name)').eq('date', isoDate(today)).eq('slot', 'evening').eq('delivery_partner_id', rider1);
    expect(rows.single['status'], 'closed');
    expect((rows.single['kitchen'] as Map)['full_name'], isNotNull);
  });

  test('duty ends with cash and distance', () async {
    final expected = rider.cashInHand;
    final id = rider.duty!.id;
    await rider.act(() => rider.api.endDuty(km: 125, expected: expected, handedIn: expected - 5, reason: 'Gave change'));
    final d = await row('duty_sessions', id);
    expect((d['status'], d['session_km'], d['system_cash_collected'], d['manual_cash_submitted'], d['cash_discrepancy_reason']), ('OFF_DUTY', 25, expected, expected - 5, 'Gave change'));
    expect(rider.onDuty, isFalse);
  });

  test('meals, hours, details and photos', () async {
    final api = kitchen.api;
    final d = (await api.meals()).first;
    await api.saveMeal(KitchenMeal(id: d.id, type: d.type, title: 'Special thali', description: d.description, veg: d.veg, kcal: 500, active: false));
    final saved = await row('vendor_meals', d.id);
    expect((saved['title'], saved['active'], saved['price']), ('Special thali', false, d.price));
    await api.saveMeal(d);

    final hours = await api.hours();
    await api.saveHours([for (final h in hours) h.slot == MealSlot.lunch ? h.copyWith(active: true, start: 735) : h]);
    expect([for (final h in hours) h.slot], MealSlot.offered);
    expect((await api.hours()).first.start, 735);
    expect((await admin.from('vendors').select('active_slots').eq('id', kitchen.data.kitchen.id).single())['active_slots'], allOf(contains('Lunch'), isNot(contains('Breakfast'))));
    await api.saveHours(hours);

    final k = kitchen.data.kitchen;
    await kitchen.act(() => api.saveKitchen(name: 'New name', contact: 'Asha', phone: '9800000299', about: 'Food', cuisine: 'North Indian'));
    expect(kitchen.data.kitchen.name, 'New name');
    await kitchen.act(() => api.saveKitchen(name: k.name, contact: k.contact ?? '', phone: k.phone ?? '', about: k.about ?? '', cuisine: k.cuisine ?? ''));

    final n = (await api.photos()).length;
    await api.addPhoto(Uint8List.fromList([0xFF, 0xD8, 1, 2, 3, 4]), 'image/jpeg');
    final p = (await api.photos()).last;
    expect((p.approved, (await api.photos()).length), (false, n + 1));
    await kc.from('vendor_images').update({'approved': true}).eq('id', p.id).then((_) {}, onError: (Object _) {});
    expect((await row('vendor_images', p.id))['approved'], isNot(true), reason: 'a kitchen cannot approve its own photo');
    await api.removePhoto(p);
    expect((await api.photos()).length, n);
  });

  test('earnings match the numbers the panel counts', () async {
    final from = DateTime(today.year, today.month - 1);
    final e = await kitchen.api.earnings(from, today);
    final orders = await admin.from('order_shares').select('status,vendor_price').eq('vendor_id', kitchen.data.kitchen.id).gte('created_at', indiaMidnight(from));
    final good = orders.where((o) => !const {'cancelled', 'refunded', 'REJECTED'}.contains(o['status']));
    expect(e.orders, good.length);
    expect(e.share, good.fold<num>(0, (a, o) => a + (o['vendor_price'] as num? ?? 0)));
    expect(e.delivered, greaterThan(0));
  });

  test('a kitchen sees only its own work', () async {
    final other = KitchenState(LiveKitchenApi(client: client()));
    await other.api.signIn('kitchen2@dev.local', _pw);
    await other.signedIn();
    final mine = {for (final m in kitchen.data.meals) m.id};
    expect(other.data.meals.where((m) => mine.contains(m.id)), isEmpty);
    await expectLater(other.api.move(kitchen.data.meals.firstWhere((m) => m.stage.isOpen), MealStage.packed), refused('NOT_ALLOWED'));
    await expectLater(other.api.assign(kitchen.data.meals.first.orderId, rider1), throwsA(isA<ApiException>()));
  });
}
