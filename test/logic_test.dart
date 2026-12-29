// Business rules of the customer app: the order journey, plans, orders,
// subscriptions and addresses. Runs against AppState (no UI).
import 'package:flutter_test/flutter_test.dart';
import 'package:tifbox/core/tokens.dart';
import 'package:tifbox/data/app_state.dart';
import 'package:tifbox/data/local_store.dart';
import 'package:tifbox/data/mock_data.dart';
import 'package:tifbox/data/models.dart';

/// A mock backend whose failures and answers a test can set.
class FakeApi extends Api {
  FakeApi(super.state);
  Object? failOrder;

  /// The order is stored, but the answer is lost.
  bool dropAnswer = false;
  int sent = 0;
  final ids = <String>[];
  num raise = 0;
  bool closed = false;
  bool noPlans = false;
  Future<void>? gate;

  @override
  Future<List<Kitchen>> nearbyKitchens({KitchenFilter? filter}) async => closed ? [] : kitchens.where((k) => k.distanceKm <= state.radiusKm).toList();
  @override
  Future<List<MealCategory>> mealCategories(Kitchen k) async => demoCategories(k);
  @override
  Future<List<PlanQuote>> planQuotes(Kitchen k, ThaliType type) async => noPlans
      ? []
      : [for (final p in demoPlans(k, type)) PlanQuote(id: p.id, kind: p.kind, mealsPerDay: p.mealsPerDay, meals: p.meals, validityDays: p.validityDays, price: p.price + raise)];
  @override
  Future<PlacedOrder?> findOrder(String id) async {
    final o = state.orders.where((o) => o.id == id).firstOrNull;
    return o == null ? null : PlacedOrder(id: o.id, total: o.total, earlier: true);
  }

  @override
  Future<PlacedOrder> placeOrder(String id) async {
    sent++;
    ids.add(id);
    await gate;
    if (failOrder case final e?) throw e;
    final seen = await findOrder(id);
    if (seen != null) return seen;
    final o = state.recordDemoOrder(id);
    if (dropAnswer) throw const ApiException('lost', kind: ApiFailure.timeout);
    return PlacedOrder(id: o.id, total: o.total);
  }
}

DateTime _inDays(int n) => dateOnly(indiaNow()).add(Duration(days: n, hours: 12));

(AppState, FakeApi) _app({LocalStore? store}) {
  late FakeApi api;
  final s = AppState(api: (s) => api = FakeApi(s), store: store)..loggedIn = true;
  return (s, api);
}

/// Every choice made: Amma's, Office Thali, plan number [plan], tomorrow.
void _fill(AppState s, {int plan = 1}) {
  final k = kitchenById('amma');
  s.pickKitchen(k);
  s.pickCategory(demoCategories(k)[1]);
  s.pickPlan(demoPlans(k, ThaliType.office)[plan]);
  if (s.journey.plan!.mealsPerDay == 1) s.pickSlot(MealSlot.lunch);
  s.pickStart(_inDays(1));
  s.goToStep(JourneyStep.payment);
}

void main() {
  group('Formatting', () {
    test('rupees uses Indian digit grouping', () {
      expect(rupees(99), '₹99');
      expect(rupees(1590), '₹1,590');
      expect(rupees(1240000), '₹12,40,000');
      expect(rupees(-54), '−₹54');
    });
  });

  group('Journey choices', () {
    test('steps open only once the earlier ones are done', () {
      final (s, _) = _app();
      expect(s.furthestStep, JourneyStep.kitchen);
      s.goToStep(JourneyStep.payment);
      expect(s.journey.step, JourneyStep.location, reason: 'cannot jump ahead');
      s.pickKitchen(kitchenById('amma'));
      expect(s.furthestStep, JourneyStep.category);
      _fill(s);
      expect(s.furthestStep, JourneyStep.payment);
      expect(s.journey.step, JourneyStep.payment);
    });

    test('going back keeps every choice', () {
      final (s, _) = _app();
      _fill(s);
      for (final step in JourneyStep.values.reversed) {
        s.goToStep(step);
      }
      expect(s.journey.scheduled, isTrue);
      s.goToStep(JourneyStep.payment);
      expect(s.journey.step, JourneyStep.payment);
    });

    test('another kitchen clears meal, plan and schedule; the same one does not', () {
      final (s, _) = _app();
      _fill(s);
      s.pickKitchen(kitchenById('amma'));
      expect(s.journey.scheduled, isTrue);
      s.pickKitchen(kitchenById('meera'));
      expect([s.journey.category, s.journey.plan, s.journey.start], everyElement(isNull));
      expect(s.journey.slots, isEmpty);
    });

    test('another meal clears the plan', () {
      final (s, _) = _app();
      _fill(s);
      s.pickCategory(demoCategories(kitchenById('amma'))[2]);
      expect(s.journey.plan, isNull);
    });

    test('a two-time plan is always lunch and dinner; a one-time plan is one slot', () {
      final (s, _) = _app();
      _fill(s, plan: 2);
      expect(s.journey.slots, {MealSlot.lunch, MealSlot.dinner});
      s.pickSlot(MealSlot.breakfast);
      expect(s.journey.slots, {MealSlot.lunch, MealSlot.dinner});
      s.pickPlan(demoPlans(kitchenById('amma'), ThaliType.office)[1]);
      expect(s.journey.slotsChosen, isFalse, reason: 'must choose which one');
      s.pickSlot(MealSlot.lunch);
      s.pickSlot(MealSlot.dinner);
      expect(s.journey.slots, {MealSlot.dinner});
    });

    test('radius stays within 1 to 10 km', () {
      final (s, _) = _app();
      s.pickRadius(25);
      expect(s.radiusKm, 10);
    });

    test('only the five TIFBOX plans exist', () {
      final titles = demoPlans(kitchenById('amma'), ThaliType.student).map((p) => p.title);
      expect(titles, ['Trial Plan', 'Weekly One Time', 'Weekly Two Time', 'Monthly One Time', 'Monthly Two Time']);
    });
  });

  group('Booking cut-offs', () {
    const r = BookingRules();
    final day = DateTime(2026, 12, 28);
    test('lunch closes at 9 AM and dinner at 5 PM on the day', () {
      expect(r.isOpen(MealSlot.lunch, day, DateTime(2026, 12, 28, 8, 59)), isTrue);
      expect(r.isOpen(MealSlot.lunch, day, DateTime(2026, 12, 28, 9)), isFalse);
      expect(r.isOpen(MealSlot.dinner, day, DateTime(2026, 12, 28, 16, 59)), isTrue);
      expect(r.isOpen(MealSlot.dinner, day, DateTime(2026, 12, 28, 17)), isFalse);
    });
    test('later days are open, past days never', () {
      expect(r.isOpen(MealSlot.lunch, day, DateTime(2026, 12, 27, 23)), isTrue);
      expect(r.isOpen(MealSlot.lunch, day, DateTime(2026, 12, 29)), isFalse);
    });
    test('a kitchen can have its own cut-off, days off and closed days', () {
      final own = r.of(KitchenRules(cutoffs: const {MealSlot.dinner: 15 * 60 + 30}, weekdays: const {MealSlot.dinner: {1, 2, 3, 4, 5, 6}}, breaks: [KitchenBreak(DateTime(2026, 12, 31), DateTime(2027, 1, 1), const {MealSlot.dinner})]));
      expect(own.check(MealSlot.dinner, day, DateTime(2026, 12, 28, 15, 29)), DayState.open);
      expect(own.check(MealSlot.dinner, day, DateTime(2026, 12, 28, 15, 30)), DayState.cutoff);
      expect(own.check(MealSlot.lunch, day, DateTime(2026, 12, 28, 9)), DayState.cutoff, reason: 'lunch keeps the time of TIFBOX');
      expect(own.check(MealSlot.dinner, DateTime(2027, 1, 3), day), DayState.weekday);
      expect(own.check(MealSlot.dinner, DateTime(2027, 1, 1), day), DayState.closed);
      expect(own.check(MealSlot.dinner, DateTime(2026, 12, 27), day), DayState.past);
      expect(own.check(MealSlot.dinner, DateTime(2027, 2, 26), day), DayState.open, reason: '60 days ahead');
      expect(own.check(MealSlot.dinner, DateTime(2027, 2, 27), day), DayState.tooFar);
    });
    test('with two kitchens each meal follows its own kitchen', () {
      final both = r.of(const KitchenRules()).withOther(MealSlot.dinner, r.of(const KitchenRules(cutoffs: {MealSlot.dinner: 12 * 60, MealSlot.lunch: 0}, weekdays: {MealSlot.dinner: {1}})));
      expect(both.check(MealSlot.lunch, day, DateTime(2026, 12, 28, 8)), DayState.open);
      expect(both.check(MealSlot.dinner, day, DateTime(2026, 12, 28, 13)), DayState.cutoff);
      expect(both.check(MealSlot.dinner, DateTime(2026, 12, 29), day), DayState.weekday);
      expect(both.openDays({MealSlot.lunch, MealSlot.dinner}).every((d) => d.weekday == 1), isTrue);
    });
    test('a wrong phone clock is corrected by the time of the server', () {
      final late = r.of(const KitchenRules(clock: Duration(hours: 30)));
      expect(late.now.difference(indiaNow()).inHours, closeTo(30, 1));
    });
    test('admin times are read as HH:MM, with a fallback', () {
      expect(BookingRules.minutes('10:30', 0), 630);
      expect(BookingRules.minutes('soon', 540), 540);
    });
  });

  group('Placing an order', () {
    test('creates one order and one plan, unpaid, and clears the journey', () async {
      final (s, api) = _app();
      _fill(s);
      final (o, p) = (s.orders.length, s.subscriptions.length);
      final placed = await s.placeJourney();
      expect((s.orders.length, s.subscriptions.length), (o + 1, p + 1));
      expect(s.orders.first.pay, PayState.due, reason: 'cash is not collected yet');
      expect(s.orders.first.total, placed.total);
      expect(s.journey.started, isFalse);
      expect(await s.store.read('journey'), isNull);
      expect(api.sent, 1);
    });

    test('two taps share one request', () async {
      final (s, api) = _app();
      _fill(s);
      final n = s.orders.length;
      final r = await Future.wait([s.placeJourney(), s.placeJourney()]);
      expect(r[0].id, r[1].id);
      expect(api.sent, 1);
      expect(s.orders.length, n + 1);
    });

    test('offline: keeps choices and id, and the retry places one order', () async {
      final (s, api) = _app();
      _fill(s);
      final n = s.orders.length;
      api.failOrder = const ApiException('offline', kind: ApiFailure.offline);
      await expectLater(s.placeJourney(), throwsA(isA<ApiException>()));
      expect(s.journey.scheduled, isTrue);
      api.failOrder = null;
      await s.placeJourney();
      expect(api.ids.toSet(), hasLength(1), reason: 'the retry must reuse the id');
      expect(s.orders.length, n + 1);
    });

    test('answer lost after the server saved it: the retry finds that order', () async {
      final (s, api) = _app();
      _fill(s);
      final n = s.orders.length;
      api.dropAnswer = true;
      await expectLater(s.placeJourney(), throwsA(isA<ApiException>()));
      api.dropAnswer = false;
      expect((await s.placeJourney()).earlier, isTrue);
      expect(s.orders.length, n + 1);
    });

    test('answer lost, then the plan is changed: the first order still counts', () async {
      final (s, api) = _app();
      _fill(s);
      final n = s.orders.length;
      api.dropAnswer = true;
      await expectLater(s.placeJourney(), throwsA(isA<ApiException>()));
      api.dropAnswer = false;
      s.pickPlan(demoPlans(kitchenById('amma'), ThaliType.office)[2]);
      final r = await s.placeJourney();
      expect(r.earlier, isTrue);
      expect(api.sent, 1, reason: 'no second order is sent');
      expect(s.orders.length, n + 1);
    });

    test('refused by the server: nothing placed, and a new attempt gets a new id', () async {
      final (s, api) = _app();
      _fill(s);
      api.failOrder = const ApiException('price', kind: ApiFailure.rejected, code: 'PRICE_CHANGED');
      await expectLater(s.placeJourney(), throwsA(isA<ApiException>()));
      expect(s.journey.requestId, isNull);
      api
        ..failOrder = null
        ..raise = 50;
      expect(await s.recheckJourney(), contains('is now'));
      expect(s.journey.plan!.price, 659);
      await s.placeJourney();
      expect(api.ids.toSet(), hasLength(2));
    });

    test('nothing is sent before every step is done', () async {
      final (s, api) = _app();
      s.pickKitchen(kitchenById('amma'));
      await expectLater(s.placeJourney(), throwsA(isA<ApiException>()));
      expect(api.sent, 0);
    });
  });

  group('Restart', () {
    test('signed out goes to sign-in', () async {
      final (s, _) = _app();
      s.loggedIn = false;
      expect(await s.boot(), BootTarget.signIn);
    });

    test('signed in without a journey: Home with history, the journey without', () async {
      final (s, _) = _app();
      expect(await s.boot(), BootTarget.home);
      s.orders.clear();
      s.subscriptions.clear();
      expect(await s.boot(), BootTarget.journey);
    });

    test('an unfinished journey comes back at the same step', () async {
      final store = LocalStore();
      final (a, _) = _app(store: store);
      _fill(a);
      final (b, _) = _app(store: store);
      expect(await b.boot(), BootTarget.journey);
      expect(b.journey.step, JourneyStep.payment);
      expect(b.journey.plan!.title, 'Weekly One Time');
      expect(b.journey.slots, {MealSlot.lunch});
      expect(b.journeyNotice, isNull);
    });

    test('a kitchen that closed is dropped, with a reason', () async {
      final store = LocalStore();
      final (a, _) = _app(store: store);
      _fill(a);
      final (b, api) = _app(store: store);
      api.closed = true;
      expect(await b.boot(), BootTarget.home);
      expect(b.journey.kitchen, isNull);
    });

    test('a plan that was withdrawn is dropped and the plan step opens', () async {
      final store = LocalStore();
      final (a, _) = _app(store: store);
      _fill(a);
      final (b, api) = _app(store: store);
      api.noPlans = true;
      expect(await b.boot(), BootTarget.journey);
      expect(b.journey.step, JourneyStep.plan);
      expect(b.journeyNotice, contains('no longer offered'));
    });

    test('a start date that has passed must be picked again', () async {
      final store = LocalStore();
      final (a, _) = _app(store: store);
      _fill(a);
      a.pickStart(_inDays(-1));
      final (b, _) = _app(store: store);
      await b.boot();
      expect(b.journey.start, isNull);
      expect(b.journey.step, JourneyStep.plan);
    });

    test('app killed while the order was on its way: shows that order, places no other', () async {
      final store = LocalStore();
      final (a, api) = _app(store: store);
      _fill(a);
      api.dropAnswer = true;
      await expectLater(a.placeJourney(), throwsA(isA<ApiException>()));
      final (b, api2) = _app(store: store);
      b.orders.insert(0, a.orders.first);
      expect(await b.boot(), BootTarget.placed);
      expect(b.recovered!.id, a.orders.first.id);
      expect(b.journey.started, isFalse);
      expect(api2.sent, 0);
    });

    test('damaged saved data is ignored', () async {
      final store = LocalStore();
      await store.write('journey', '{oops');
      final (s, _) = _app(store: store);
      expect(await s.boot(), BootTarget.home);
    });
  });

  group('Subscriptions', () {
    test('hold and resume', () {
      final s = AppState();
      s.setSubscriptionStatus('SUB-4401', SubStatus.onHold, resumesOn: 'Dec 24');
      expect(s.subscriptions.firstWhere((x) => x.id == 'SUB-4401').status, SubStatus.onHold);
      s.setSubscriptionStatus('SUB-4401', SubStatus.active);
      final sub = s.subscriptions.firstWhere((x) => x.id == 'SUB-4401');
      expect(sub.status, SubStatus.active);
      expect(sub.resumesOn, isNull);
    });

    test('unknown subscription id is ignored, not a crash', () {
      final s = AppState();
      expect(() => s.setSubscriptionStatus('SUB-0000', SubStatus.onHold), returnsNormally);
    });
  });

  group('Addresses', () {
    test('add, edit and delete', () async {
      final s = AppState();
      final n = s.addresses.length;
      await s.saveAddress(const Address(id: 'a-new', label: 'Hostel', line: 'Block C, Room 12'));
      expect(s.addresses.length, n + 1);
      await s.saveAddress(const Address(id: 'a-new', label: 'Hostel', line: 'Block D, Room 4'));
      expect(s.addresses.firstWhere((a) => a.id == 'a-new').line, 'Block D, Room 4');
      await s.deleteAddress('a-new');
      expect(s.addresses.length, n);
    });

    test('only one default address', () async {
      final s = AppState();
      final other = s.addresses.firstWhere((a) => !a.isDefault);
      await s.saveAddress(Address(id: other.id, label: other.label, line: other.line, phone: other.phone, isDefault: true));
      expect(s.addresses.where((a) => a.isDefault).length, 1);
      expect(s.deliveryAddress!.id, other.id);
    });

    test('deleting the default promotes another address to default', () async {
      final s = AppState();
      final def = s.addresses.firstWhere((a) => a.isDefault);
      await s.deleteAddress(def.id);
      expect(s.addresses.where((a) => a.isDefault).length, 1);
      expect(s.deliveryAddress, isNotNull);
    });
  });

  group('Session', () {
    test('logout clears the journey, in memory and on the phone', () async {
      final (s, _) = _app();
      _fill(s);
      await s.logout();
      expect(s.loggedIn, isFalse);
      expect(s.journey.started, isFalse);
      expect(await s.store.read('journey'), isNull);
    });
  });

  group('Kitchen filter', () {
    test('pure veg + lunch + rating filter and sort', () {
      const f = KitchenFilter(diet: Diet.pureVeg, slots: {MealSlot.lunch}, minRating: 4.5, sort: 'Highest Rated');
      final r = f.apply(kitchens);
      expect(r, isNotEmpty);
      expect(r.every((k) => k.diet == Diet.pureVeg && k.slots.contains(MealSlot.lunch) && k.rating >= 4.5), isTrue);
      for (var i = 1; i < r.length; i++) {
        expect(r[i - 1].rating, greaterThanOrEqualTo(r[i].rating));
      }
    });

    test('price sort ascending', () {
      final r = const KitchenFilter(sort: 'Price: Low to High').apply(kitchens);
      for (var i = 1; i < r.length; i++) {
        expect(r[i - 1].startingPrice, lessThanOrEqualTo(r[i].startingPrice));
      }
    });
  });

  test('every search shortcut on the Search screen returns results (no dead ends)', () async {
    final app = AppState();
    for (final q in ['Office', 'Student', 'Healthy', 'Rice', 'South Indian', 'Punjabi', 'Amma', 'Thali']) {
      expect(await app.api.search(q), isNotEmpty, reason: q);
    }
  });
}
