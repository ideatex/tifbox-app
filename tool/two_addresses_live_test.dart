// A two-meal plan with two addresses and two kitchens, through the real queries
// of the customer, kitchen and rider apps, against a LOCAL database with
// freshly loaded sample data. Never point this at the live project.
// Start it as described in people_live_test.dart.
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

const _pw = 'Tifbox-dev-1', _api = 'http://127.0.0.1:54321';
const k1 = 'b0000000-0000-4000-8000-000000000001', k3 = 'b0000000-0000-4000-8000-000000000003', rider1 = 'a0000000-0000-4000-8000-000000000011';
SupabaseClient client() => SupabaseClient(_api, 'anon', authOptions: const AuthClientOptions(autoRefreshToken: false, authFlowType: AuthFlowType.implicit));
Matcher refused(Object code) => throwsA(isA<ApiException>().having((e) => e.code, 'code', code));

String sql(String q) {
  final r = Process.runSync(Platform.environment['PSQL'] ?? 'C:/Program Files/PostgreSQL/17/bin/psql.exe', ['-h', '127.0.0.1', '-p', '55432', '-U', 'postgres', '-d', 'tdev', '-qAt', '-v', 'ON_ERROR_STOP=1', '-c', q]);
  if (r.exitCode != 0) throw StateError('${r.stderr}');
  return '${r.stdout}'.trim();
}

Future<AppState> customer(String phone) async {
  final s = AppState(api: (s) => LiveApi(s, client: client()));
  sql("delete from dev.codes where phone = '91$phone'");
  await s.sendCode(phone);
  final r = await (await HttpClient().getUrl(Uri.parse('$_api/dev/code?phone=91$phone'))).close();
  await s.verifyCode(phone, (jsonDecode(await utf8.decodeStream(r)) as Map)['code'] as String);
  await s.signedIn();
  return s;
}

Future<KitchenState> kitchen(int n) async {
  final k = KitchenState(LiveKitchenApi(client: client()));
  await k.api.signIn('kitchen$n@dev.local', _pw);
  await k.signedIn();
  return k;
}

void main() {
  late AppState me;
  late KitchenState south, north, third;
  late Address home, office, far;
  late String order;
  final today = KitchenState.today;
  DateTime day(int n) => DateTime(today.year, today.month, today.day + n);

  /// A weekly two-meal plan from kitchen 1.
  Future<void> choose(AppState s) async {
    s
      ..pickLocation(home)
      ..pickRadius(10);
    final k = (await s.loadKitchens()).firstWhere((k) => k.id == k1);
    s.pickKitchen(k);
    s.pickCategory((await s.loadMeals(k)).firstWhere((c) => c.available));
    s.pickPlan((await s.loadPlans(k, s.journey.category!.type)).firstWhere((p) => p.kind == PlanKind.weekly && p.mealsPerDay == 2));
  }

  setUpAll(() async {
    sql("update vendor_locations set geo_lat = 26.95, geo_lng = 75.82 where vendor_id = '$k3'");
    (south, north, third) = (await kitchen(1), await kitchen(3), await kitchen(2));
    me = await customer('9800000116');
    home = await me.saveAddress(const Address(id: '', label: 'Home', line: '1 South Street', city: 'Jaipur', pincode: '302017', lat: 26.857, lng: 75.809));
    office = await me.saveAddress(const Address(id: '', label: 'Office', line: '2 North Lane', city: 'Jaipur', pincode: '302002', lat: 26.96, lng: 75.82));
    far = await me.saveAddress(const Address(id: '', label: 'Other', line: '3 Far Village', city: 'Jaipur', pincode: '303702', lat: 27.2, lng: 75.7));
  });

  test('only kitchens that really deliver there are offered', () async {
    await choose(me);
    me.pickStart(day(2));
    expect((await me.kitchensFor(home, MealSlot.dinner)).map((k) => k.kitchen.id), contains(k1));
    final north = await me.kitchensFor(office, MealSlot.dinner);
    expect(north.map((k) => k.kitchen.id), [k3], reason: 'the first kitchen does not reach it');
    expect(north.single.onStart, isTrue);
    expect(await me.kitchensFor(far, MealSlot.dinner), isEmpty);
  });

  test('one order and one plan, and each kitchen gets only its own delivery', () async {
    final other = (await me.kitchensFor(office, MealSlot.dinner)).single.kitchen;
    me.pickOther(OtherDelivery(slot: MealSlot.dinner, address: office, kitchen: other));
    order = (await me.placeJourney()).id;
    await me.refreshAccount();
    final o = me.orders.firstWhere((o) => o.id == order);
    expect({for (final d in o.deliveries) d.slot: (d.kitchen!.id, d.address.id)}, {MealSlot.lunch: (k1, home.id), MealSlot.dinner: (k3, office.id)});
    final plans = me.subscriptions.where((s) => s.deliveries.isNotEmpty).toList();
    expect((plans.length, plans.single.left, plans.single.total), (1, 14, 14));

    for (final (k, slot, mine, theirs) in [(south, MealSlot.lunch, 'South Street', 'North Lane'), (north, MealSlot.dinner, 'North Lane', 'South Street')]) {
      await k.refresh();
      final x = k.data.orders.singleWhere((x) => x.id == order);
      expect(x.slots, {slot});
      expect(x.meals, hasLength(7));
      expect(x.address, allOf(contains(mine), isNot(contains(theirs))));
      expect(x.share, num.parse(sql("select vendor_price from order_deliveries where order_id = '$order' and slot = '${slot.name}'")));
      final meals = k.data.meals.where((m) => m.orderId == order);
      expect({for (final m in meals) m.slot}, {slot});
      expect(meals.map((m) => m.address), everyElement(contains(mine)));
    }
    await third.refresh();
    expect([...third.data.orders.map((o) => o.id), ...third.data.meals.map((m) => m.orderId)], isNot(contains(order)));
  });

  test('each kitchen accepts for itself, and the rider gets the right address', () async {
    await south.act(() => south.api.accept(south.data.orders.firstWhere((o) => o.id == order)));
    await north.refresh();
    expect(north.data.orders.map((o) => o.id), contains(order), reason: 'dinner still waits for its own kitchen');
    expect(south.data.orders.map((o) => o.id), isNot(contains(order)));
    expect(south.on(day(3)).map((m) => m.orderId), contains(order), reason: 'lunch is on the cooking list');
    expect(north.on(day(3)).map((m) => m.orderId), isNot(contains(order)));
    await north.act(() => north.api.accept(north.data.orders.firstWhere((o) => o.id == order)));
    expect(sql("select status || ' ' || (accepted_at is not null) from orders where id = '$order'"), 'ACCEPTED true');

    await north.act(() => north.api.assign(order, rider1));
    expect(sql("select count(*) from meals_ledger where order_id = '$order' and delivery_partner_id = '$rider1' and vendor_id = '$k3'"), '7');
    expect(sql("select count(*) from meals_ledger where order_id = '$order' and delivery_partner_id = '$rider1' and vendor_id = '$k1'"), '0', reason: 'a kitchen gives riders to its own meals only');
    // Riders see today's meals.
    sql("update meals_ledger set delivery_date = '${isoDate(today)}' where id in (select id from meals_ledger where order_id = '$order' and vendor_id = '$k3' order by delivery_date limit 1)");
    final rider = PartnerState(LivePartnerApi(client: client()));
    await rider.api.signIn('rider1@dev.local', _pw);
    await rider.signedIn();
    final drops = rider.data.meals.where((m) => m.orderId == order);
    expect(drops, isNotEmpty);
    expect(drops.map((m) => m.address), everyElement(contains('North Lane')));
  });

  test('earnings count each kitchen for its own share', () async {
    for (final (k, id, slot) in [(south, k1, 'lunch'), (north, k3, 'dinner')]) {
      final with_ = await k.api.earnings(DateTime(today.year, today.month - 1), today);
      final share = num.parse(sql("select vendor_price from order_deliveries where order_id = '$order' and slot = '$slot'"));
      final rest = num.parse(sql("select coalesce(sum(vendor_price), 0) from orders where vendor_id = '$id' and id <> '$order' and lower(status::text) not in ('cancelled', 'refunded', 'rejected') and created_at > now() - interval '27 days'"));
      expect(with_.share, rest + share, reason: slot);
    }
  });

  test('a kitchen keeps its own cut-off, in the app and in the database', () async {
    sql("update vendor_slots set order_cutoff = '00:00' where vendor_id = '$k1' and slot_name ilike 'lunch'");
    addTearDown(() => sql("update vendor_slots set order_cutoff = null where vendor_id = '$k1'"));
    final s = await customer('9800000109');
    home = s.addresses.first;
    await choose(s);
    final rules = await s.loadKitchenRules(s.journey.kitchen!);
    expect(rules.check(MealSlot.lunch, today, rules.now), DayState.cutoff);
    expect(rules.nextDay({MealSlot.lunch, MealSlot.dinner}), day(1));
    s.pickStart(today);
    expect(s.missedDay(rules)?.slot, MealSlot.lunch);
    await expectLater(s.placeJourney(), refused('SLOT_CLOSED'), reason: 'the database refuses it on its own');
    expect((await south.api.hours()).first.cutoff, 0, reason: 'the kitchen app shows it');
    s.pickStart(day(1));
    final id = (await s.placeJourney()).id;
    expect(sql("select min(m.delivery_date) || ' ' || start_date from meals_ledger m join orders o on o.id = m.order_id where o.id = '$id' group by start_date"), '${isoDate(day(1))} ${isoDate(day(1))}', reason: 'exactly the date that was chosen');
  });
}
