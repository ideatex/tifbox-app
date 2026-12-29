// The whole of "code sign-in, people and meal holds" with the real queries of
// the customer, kitchen and rider apps, against a LOCAL database with freshly
// loaded sample data. Never point this at the live project.
//
//   cd ../tifbox_admin && node dev/stack.mjs      (local API; codes are never sent by SMS)
//   psql -d tdev -f ../tifbox_admin/dev/seed.sql
//   flutter test tool/people_live_test.dart
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tifbox/data/app_state.dart';
import 'package:tifbox/data/live_api.dart';
import 'package:tifbox/data/models.dart';
import 'package:tifbox/kitchen/kitchen_live.dart';
import 'package:tifbox/kitchen/kitchen_state.dart';
import 'package:tifbox/partner/partner_live.dart';
import 'package:tifbox/partner/partner_state.dart';
import 'package:tifbox/staff/staff_meal.dart' show number;

const _pw = 'Tifbox-dev-1', _api = 'http://127.0.0.1:54321';
SupabaseClient client() => SupabaseClient(_api, 'anon', authOptions: const AuthClientOptions(autoRefreshToken: false, authFlowType: AuthFlowType.implicit));
Matcher refused(Object code) => throwsA(isA<ApiException>().having((e) => e.code, 'code', code));
Matcher says(String words) => throwsA(isA<ApiException>().having((e) => e.message, 'message', contains(words)));

/// The code that would have been sent to [phone].
Future<String> codeFor(String phone) async {
  final r = await (await HttpClient().getUrl(Uri.parse('$_api/dev/code?phone=91$phone'))).close();
  return (jsonDecode(await utf8.decodeStream(r)) as Map)['code'] as String;
}

void sql(String q) {
  final r = Process.runSync(Platform.environment['PSQL'] ?? 'C:/Program Files/PostgreSQL/17/bin/psql.exe', ['-h', '127.0.0.1', '-p', '55432', '-U', 'postgres', '-d', 'tdev', '-qAt', '-v', 'ON_ERROR_STOP=1', '-c', q]);
  if (r.exitCode != 0) throw StateError('${r.stderr}');
}

(AppState, SupabaseClient) customer() {
  final c = client();
  return (AppState(api: (s) => LiveApi(s, client: c)), c);
}

Future<void> signIn(AppState s, String phone) async {
  await s.sendCode(phone);
  await s.verifyCode(phone, await codeFor(phone));
  await s.signedIn();
}

void main() {
  final admin = client();
  final kitchen = KitchenState(LiveKitchenApi(client: client()));
  final (me, mine) = customer();
  final today = KitchenState.today;
  DateTime day(int n) => DateTime(today.year, today.month, today.day + n);
  const newPhone = '9811100001', guestPhone = '9811100002', riderPhone = '9811100003';
  late String riderId;

  setUpAll(() async {
    await admin.auth.signInWithPassword(email: 'admin@dev.local', password: _pw);
    await kitchen.api.signIn('kitchen1@dev.local', _pw);
    await kitchen.signedIn();
  });

  test('a new customer: wrong code, right code, mandatory name', () async {
    final (s, c) = customer();
    await s.sendCode('+91 $newPhone');
    await expectLater(s.verifyCode(newPhone, '000000'), refused('BAD_CODE'));
    await s.verifyCode(newPhone, await codeFor(newPhone));
    await s.signedIn();
    expect(s.needsName, isTrue);
    expect(s.phone, '+91 98111 00001');
    expect(await s.boot(), BootTarget.name, reason: 'also after the app was closed');

    await expectLater(s.saveProfile(name: 'R2D2'), refused('BAD_NAME'));
    await expectLater(s.saveProfile(phone: '9800000101'), refused('PHONE_LOCKED'));
    await expectLater(s.saveProfile(email: 'nope'), refused('BAD_EMAIL'));
    await expectLater(s.saveAddress(const Address(id: '', label: 'Home', line: '12, MG Road', pincode: '01', lat: 26.85, lng: 75.8)), refused('BAD_PINCODE'));
    await s.saveProfile(name: 'Asha Rao');
    final p = await admin.from('profiles').select('full_name,phone,role').eq('id', c.auth.currentUser!.id).single();
    expect(p, {'full_name': 'Asha Rao', 'phone': newPhone, 'role': 'customer'}, reason: 'as the panel reads it');
  });

  test('the same number again: same account, no second registration, and codes are limited', () async {
    final (s, c) = customer();
    await expectLater(s.api.sendOtp(newPhone), refused('over_sms_send_rate_limit'));
    sql("delete from dev.codes where phone = '91$newPhone'");
    await signIn(s, newPhone);
    expect((s.userName, s.needsName), ('Asha Rao', false));
    expect(await admin.from('profiles').select('id').eq('phone', newPhone), hasLength(1));

    // A used code and an old code are refused by the server itself.
    await expectLater(s.api.verifyOtp(newPhone, await codeFor(newPhone)), refused('otp_expired'));
    sql("delete from dev.codes where phone = '91$newPhone'");
    await s.api.sendOtp(newPhone);
    sql("update dev.codes set expires_at = now() - interval '1 second' where phone = '91$newPhone'");
    await expectLater(s.api.verifyOtp(newPhone, await codeFor(newPhone)), refused('otp_expired'));
    await c.auth.signOut();
  });

  test('a website customer keeps their account, and the old password ends', () async {
    // They never proved their number with a code.
    sql("update auth.users set phone = null, phone_confirmed_at = null where email = 'customer12@dev.local'");
    final old = client();
    final uid = (await old.auth.signInWithPassword(email: 'customer12@dev.local', password: _pw)).user!.id;
    final (s, c) = customer();
    await signIn(s, '9800000112');
    expect(c.auth.currentUser!.id, uid);
    expect((s.userName, s.needsName), ('Neha Bansal', false));
    expect(s.subscriptions, isNotEmpty, reason: 'with the running plan');
    await Future<void>.delayed(const Duration(milliseconds: 500));
    await expectLater(client().auth.signInWithPassword(email: 'customer12@dev.local', password: _pw), throwsA(isA<AuthException>()));
  });

  test('staff numbers do not open the customer app', () async {
    final (s, _) = customer();
    sql("update auth.users set phone = '919800000011' where id = 'a0000000-0000-4000-8000-000000000011'");
    await s.sendCode('9800000011');
    await s.verifyCode('9800000011', await codeFor('9800000011'));
    await expectLater(s.signedIn(), refused('ACCOUNT_BLOCKED'));
  });

  test('a kitchen adds a customer, who then signs in and orders 30 meals', () async {
    final api = kitchen.api;
    await api.addCustomer(name: 'Gita Devy', phone: guestPhone, address: 'Flat 4, Rose Tower', pincode: '302017');
    await expectLater(api.addCustomer(name: 'Someone', phone: guestPhone), says('already has a TIFBOX account'));
    await expectLater(api.addCustomer(name: 'Someone', phone: '9800000101'), says('already has a TIFBOX account'));
    await expectLater(api.addCustomer(name: '1', phone: '9811100009'), says('full name'));
    var g = (await api.customers()).singleWhere((c) => c.phone == guestPhone);
    expect((g.added, g.canEdit, g.plans.length), (true, true, 0));
    await api.updateCustomer(g.id, name: 'Gita Devi', phone: guestPhone);

    await signIn(me, guestPhone);
    expect((me.userName, me.needsName), ('Gita Devi', false), reason: 'no second registration');
    expect(me.api.userId, g.id);
    await expectLater(api.updateCustomer(g.id, name: 'Other', phone: guestPhone), says('has signed in'));

    final a = await me.saveAddress(me.addresses.single.copyWith(lat: 26.855, lng: 75.807));
    me
      ..pickLocation(a)
      ..pickRadius(10);
    final k = (await me.loadKitchens()).firstWhere((k) => k.id == kitchen.data.kitchen.id);
    me.pickKitchen(k);
    me.pickCategory((await me.loadMeals(k)).firstWhere((c) => c.available));
    me.pickPlan((await me.loadPlans(k, me.journey.category!.type)).firstWhere((p) => p.kind == PlanKind.monthly && p.mealsPerDay == 1));
    expect(me.journey.plan!.meals, 30);
    me
      ..pickSlot(MealSlot.lunch)
      ..pickStart(day(1));
    await me.placeJourney();
    await kitchen.refresh();
    await kitchen.act(() => api.accept(kitchen.data.orders.firstWhere((o) => o.customer == 'Gita Devi')));
    g = (await api.customers()).singleWhere((c) => c.id == g.id);
    expect((g.running.single.left, g.running.single.total, g.canEdit), (30, 30, false));
  });

  test('a kitchen adds a rider, who signs in and gets the meals', () async {
    final api = kitchen.api;
    await kitchen.act(() => api.saveRider(name: 'Ravi Kumar', phone: riderPhone, vehicle: 'Bike', licence: 'RJ14 20200012345'));
    await expectLater(api.saveRider(name: 'Ravi Two', phone: riderPhone, vehicle: 'Bike'), says('already has a TIFBOX account'));
    final r = kitchen.data.riders.singleWhere((r) => r.name == 'Ravi Kumar');
    riderId = r.id;
    expect((r.ours, r.mine, r.vehicle, r.licence), (true, true, 'Bike', 'RJ14 20200012345'));

    final other = KitchenState(LiveKitchenApi(client: client()));
    await other.api.signIn('kitchen2@dev.local', _pw);
    await other.signedIn();
    expect(other.data.riders.where((x) => x.id == riderId), isEmpty, reason: 'another kitchen does not see them');
    await expectLater(other.api.setRiderActive(riderId, false), throwsA(isA<ApiException>()));

    final order = me.orders.first.id;
    await kitchen.act(() => api.assign(order, riderId));
    final rider = PartnerState(LivePartnerApi(client: client()));
    await rider.api.sendOtp(riderPhone);
    await rider.api.verifyOtp(riderPhone, await codeFor(riderPhone));
    await rider.signedIn();
    expect(rider.data.name, 'Ravi Kumar');
    expect(rider.data.meals.where((m) => m.orderId == order), isNotEmpty);
    final row = await admin.from('profiles').select('role,vendor_mapping,delivery_details').eq('id', riderId).single();
    expect((row['role'], (row['vendor_mapping'] as List).join()), ('delivery', kitchen.data.kitchen.id), reason: 'the panel shows the kitchen of the rider');
  });

  test('a hold of 3 days: 30 meals stay 30 meals, the plan is 3 days longer, everywhere', () async {
    final api = kitchen.api;
    Future<Map<String, dynamic>> plan() => admin.from('subscriptions').select().eq('id', me.subscriptions.first.id).single();
    DateTime ends(Map<String, dynamic> p) => dateOnly(DateTime.parse(p['expiry_date'] as String).toUtc().add(const Duration(hours: 5, minutes: 30)));
    final was = await plan();
    final id = newRequestId();
    HoldResult r = (meals: 0, customers: 0);
    await kitchen.act(() async => r = await api.placeHold(id: id, from: day(3), until: day(5), slots: {MealSlot.lunch, MealSlot.dinner}, reason: 'Family wedding'));
    expect(r.meals, greaterThanOrEqualTo(3));
    await api.placeHold(id: id, from: day(3), until: day(5), slots: {MealSlot.lunch, MealSlot.dinner}, reason: 'Family wedding');
    await expectLater(api.placeHold(id: newRequestId(), from: day(5), until: day(6), slots: {MealSlot.lunch}, reason: 'Again'), says('already on hold'));

    final now = await plan();
    expect(ends(now), DateTime(ends(was).year, ends(was).month, ends(was).day + 3));
    expect((now['remaining_meals'], now['total_meals']), (30, 30));
    final meals = await admin.from('meals_ledger').select('delivery_date,status').eq('subscription_id', now['id'] as String).order('delivery_date', ascending: true);
    expect(meals, hasLength(30));
    expect({for (final m in meals) m['delivery_date']}, hasLength(30), reason: 'one lunch a day');
    expect(meals.where((m) => [3, 4, 5].map((n) => isoDate(day(n))).contains(m['delivery_date'])), isEmpty);
    expect(DateTime.parse(meals.last['delivery_date'] as String), day(33));

    // The customer app.
    await me.refreshAccount();
    final s = me.subscriptions.first;
    expect((s.left, s.total, s.validUntil), (30, 30, monthDay(ends(now))));
    expect((s.kitchenBreak!.days, s.kitchenBreak!.reason, s.kitchenBreak!.now), ('${monthDay(day(3))} to ${monthDay(day(5))}', 'Family wedding', false));
    expect(me.notifications.first.title, startsWith('No meals on'));
    expect(me.notifications.first.body, contains('You lose nothing'));

    // The kitchen app.
    final p = (await api.customers()).singleWhere((c) => c.name == 'Gita Devi').running.single;
    expect((p.left, p.total, p.ends, p.addedDays, p.onHold), (30, 30, ends(now), 3, true));
    expect(kitchen.hold!.id, id);
    expect(kitchen.hold!.customers, contains('Gita Devi'));
    expect(kitchen.data.meals.where((m) => m.date == day(4) && m.stage.isOpen && m.stage.name != 'held'), isEmpty, reason: 'nothing to cook');

    // The panel's activity log.
    expect(await admin.from('audit_logs').select('id').eq('action', 'MEALS_HELD').eq('admin_id', kitchen.data.kitchen.profileId), hasLength(1));
  });

  test('nobody can start an order on a closed day', () async {
    final (s, _) = customer();
    sql("delete from dev.codes where phone = '91$newPhone'");
    await signIn(s, newPhone);
    final a = await s.saveAddress(const Address(id: '', label: 'Home', line: '12, MG Road', locality: 'Malviya Nagar', city: 'Jaipur', pincode: '302017', lat: 26.855, lng: 75.807, isDefault: true));
    s
      ..pickLocation(a)
      ..pickRadius(10);
    final k = (await s.loadKitchens()).firstWhere((k) => k.id == kitchen.data.kitchen.id);
    final rules = await s.loadKitchenRules(k);
    expect(rules.isOpen(MealSlot.lunch, day(2), indiaNow()), isTrue);
    expect(rules.isOpen(MealSlot.lunch, day(4), indiaNow()), isFalse);
    s.pickKitchen(k);
    s.pickCategory((await s.loadMeals(k)).firstWhere((c) => c.available));
    s.pickPlan((await s.loadPlans(k, s.journey.category!.type)).firstWhere((p) => p.kind == PlanKind.weekly && p.mealsPerDay == 1));
    s
      ..pickSlot(MealSlot.lunch)
      ..pickStart(day(4));
    await expectLater(s.placeJourney(), refused('KITCHEN_ON_HOLD'));
    expect(s.orders, isEmpty);

    // Starting before the pause is fine: its days are left out by themselves.
    s.pickStart(day(2));
    await s.placeJourney();
    final m = await admin.from('meals_ledger').select('delivery_date').eq('order_id', s.orders.first.id).order('delivery_date', ascending: true);
    expect([for (final x in m) x['delivery_date']], [2, 6, 7, 8, 9, 10, 11].map((n) => isoDate(day(n))));
    expect(s.subscriptions.first.left, 7);
  });

  test('starting again early gives the days back, and the history keeps it', () async {
    final before = (await kitchen.api.customers()).singleWhere((c) => c.name == 'Gita Devi').running.single;
    final h = kitchen.hold!;
    await kitchen.act(() => kitchen.api.resumeHold(h.id, day(5)));
    final after = (await kitchen.api.customers()).singleWhere((c) => c.name == 'Gita Devi').running.single;
    expect((after.left, after.addedDays), (30, 2));
    expect(before.ends.difference(after.ends).inDays, 1);
    final old = kitchen.data.holds.singleWhere((x) => x.id == h.id);
    expect((old.until, old.planned, old.resumedAt != null), (day(4), day(5), true));
    await expectLater(kitchen.api.resumeHold(h.id, day(5)), says('already ended'));
    await me.refreshAccount();
    expect(me.notifications.first.title, startsWith('Your meals start again'));
    expect(me.subscriptions.first.validUntil, monthDay(after.ends));
  });

  test('all 30 meals are delivered within the longer plan, and only then is it used up', () async {
    final sub = me.subscriptions.first.id;
    final meals = await admin.from('meals_ledger').select('id,delivery_date').eq('subscription_id', sub).order('delivery_date', ascending: true);
    for (final (i, m) in meals.indexed) {
      await admin.rpc<dynamic>('panel_set_meal_status', params: {'p_meal_id': m['id'], 'p_status': 'DELIVERED', 'p_reason': null});
      if (i == 14) expect((await admin.from('subscriptions').select('remaining_meals').eq('id', sub).single())['remaining_meals'], 15);
    }
    final p = await admin.from('subscriptions').select('remaining_meals,expiry_date').eq('id', sub).single();
    expect(number(p['remaining_meals']), 0);
    expect(DateTime.parse('${meals.last['delivery_date']}T00:00:00+05:30').isBefore(DateTime.parse(p['expiry_date'] as String)), isTrue);
    await me.refreshAccount();
    expect((me.subscriptions.first.used, me.subscriptions.first.status), (30, SubStatus.expired));
  });

  test('switching a rider off ends their session and frees the meals', () async {
    final n = await kitchen.api.setRiderActive(riderId, false);
    expect(n, greaterThanOrEqualTo(0));
    await kitchen.refresh();
    expect(kitchen.data.offRiders.map((r) => r.id), contains(riderId));
    sql("delete from dev.codes where phone = '91$riderPhone'");
    final rider = PartnerState(LivePartnerApi(client: client()));
    await rider.api.sendOtp(riderPhone);
    await rider.api.verifyOtp(riderPhone, await codeFor(riderPhone));
    await expectLater(rider.signedIn(), refused('ACCOUNT_BLOCKED'));
    expect(await kitchen.api.setRiderActive(riderId, true), 0);
  });
}
