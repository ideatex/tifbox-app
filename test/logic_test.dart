// Business rules of the customer app: pricing, plans, promos, cart, orders,
// subscriptions and addresses. Runs against AppState (no UI).
import 'package:flutter_test/flutter_test.dart';
import 'package:tifbox/core/tokens.dart';
import 'package:tifbox/data/app_state.dart';
import 'package:tifbox/data/mock_data.dart';
import 'package:tifbox/data/models.dart';

AppState _withOfficeThali({Set<MealSlot> slots = const {MealSlot.lunch}, int qty = 1}) {
  final s = AppState();
  final k = kitchenById('amma');
  s.startCart(k);
  for (final slot in slots) {
    if (!s.cart.slots.contains(slot)) s.toggleSlot(slot);
  }
  if (!slots.contains(MealSlot.lunch)) s.toggleSlot(MealSlot.lunch);
  s.setMealQty(k.meals.firstWhere((m) => m.type == ThaliType.office), qty);
  return s;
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

  group('Cart pricing', () {
    test('single order: price × qty per slot', () {
      final s = _withOfficeThali(slots: {MealSlot.lunch, MealSlot.dinner});
      expect(s.cart.itemCount, 2);
      expect(s.cart.itemTotal, 270);
      expect(s.cart.total, 270);
    });

    test('quantity is clamped to 0..9', () {
      final s = _withOfficeThali(qty: 42);
      expect(s.cart.itemCount, 9);
      s.setMealQty(s.cart.lines.first.$2, -3);
      expect(s.cart.isEmpty, isTrue);
    });

    test('weekly two-time plan uses the website price table', () {
      final s = _withOfficeThali(slots: {MealSlot.lunch, MealSlot.dinner});
      s.setPlan(PlanKind.weekly);
      expect(s.cart.itemTotal, 1590);
      expect(s.cart.planTitle, 'Weekly Two Time Plan');
    });

    test('the last slot cannot be deselected', () {
      final s = _withOfficeThali();
      s.toggleSlot(MealSlot.lunch);
      expect(s.cart.slots, {MealSlot.lunch});
    });

    test('adding a slot copies chosen meals into it', () {
      final s = _withOfficeThali();
      s.toggleSlot(MealSlot.dinner);
      expect(s.cart.lines.map((l) => l.$1).toSet(), {MealSlot.lunch, MealSlot.dinner});
    });

    test('switching kitchen starts a new cart', () {
      final s = _withOfficeThali();
      s.startCart(kitchenById('meera'));
      expect(s.cart.isEmpty, isTrue);
      expect(s.cart.kitchen!.id, 'meera');
    });
  });

  group('Promo codes', () {
    test('unknown code is rejected', () {
      final s = _withOfficeThali();
      expect(s.applyPromo('FREEFOOD'), isNotNull);
      expect(s.cart.promo, isNull);
    });

    test('codes are case and space insensitive', () {
      final s = _withOfficeThali();
      expect(s.applyPromo('  tifbox20 '), isNull);
      expect(s.cart.promo, 'TIFBOX20');
    });

    test('TIFBOX20: 20% off a single order, capped at ₹100', () {
      final s = _withOfficeThali(slots: {MealSlot.lunch, MealSlot.dinner}, qty: 3); // ₹810
      s.applyPromo('TIFBOX20');
      expect(s.cart.discount, 100);
      expect(s.cart.total, 710);
    });

    test('TIFBOX20 is for single orders only (as advertised)', () {
      final s = _withOfficeThali(slots: {MealSlot.lunch, MealSlot.dinner});
      s.setPlan(PlanKind.weekly);
      expect(s.applyPromo('TIFBOX20'), isNotNull);
    });

    test('TIFBOX25 is rejected on single orders and the trial', () {
      final s = _withOfficeThali();
      expect(s.applyPromo('TIFBOX25'), isNotNull);
      s.setPlan(PlanKind.trial);
      expect(s.applyPromo('TIFBOX25'), isNotNull);
    });

    test('TIFBOX25: 25% off weekly plans', () {
      final s = _withOfficeThali(slots: {MealSlot.lunch, MealSlot.dinner});
      s.setPlan(PlanKind.weekly);
      expect(s.applyPromo('TIFBOX25'), isNull);
      expect(s.cart.discount, (1590 * .25).round());
    });

    test('changing the plan drops a promo that no longer applies', () {
      final s = _withOfficeThali(slots: {MealSlot.lunch, MealSlot.dinner});
      s.setPlan(PlanKind.weekly);
      s.applyPromo('TIFBOX25');
      s.setPlan(PlanKind.single);
      expect(s.cart.promo, isNull, reason: 'TIFBOX25 must not stay applied to a single order');
      expect(s.cart.discount, 0);
    });

    test('discount never exceeds the item total', () {
      final s = _withOfficeThali();
      s.applyPromo('TIFBOX20');
      expect(s.cart.total, greaterThanOrEqualTo(0));
      expect(s.cart.discount, lessThanOrEqualTo(s.cart.itemTotal));
    });
  });

  group('Orders', () {
    test('placing an order records it, clears the cart and keeps the total', () {
      final s = _withOfficeThali(slots: {MealSlot.lunch, MealSlot.dinner});
      s.applyPromo('TIFBOX20');
      final before = s.orders.length;
      final o = s.placeOrder();
      expect(s.orders.length, before + 1);
      expect(o.total, 216);
      expect(o.discount, 54);
      expect(o.tracking.length, 2);
      expect(s.cart.isEmpty, isTrue);
      expect(s.cart.promo, isNull);
    });

    test('order ids are unique', () {
      final s = AppState();
      final ids = <String>{...s.orders.map((o) => o.id)};
      for (var i = 0; i < 60; i++) {
        s.startCart(kitchenById('amma'));
        s.setMealQty(kitchenById('amma').meals[1], 1);
        final o = s.placeOrder();
        expect(ids.add(o.id), isTrue, reason: 'duplicate order id ${o.id}');
      }
    });

    test('buying a plan activates a subscription', () {
      final s = _withOfficeThali(slots: {MealSlot.lunch, MealSlot.dinner});
      s.setPlan(PlanKind.weekly);
      final before = s.subscriptions.length;
      final o = s.placeOrder();
      expect(s.subscriptions.length, before + 1, reason: 'plan purchase should appear in My Subscriptions');
      final sub = s.subscriptions.first;
      expect(sub.title, 'Weekly Two Time Plan');
      expect(sub.total, 14);
      expect(sub.used, 0);
      expect(sub.status, SubStatus.active);
      expect(o.planTitle, 'Weekly Two Time Plan');
    });

    test('a single order does not create a subscription', () {
      final s = _withOfficeThali();
      final before = s.subscriptions.length;
      s.placeOrder();
      expect(s.subscriptions.length, before);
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
    test('add, edit and delete', () {
      final s = AppState();
      final n = s.addresses.length;
      s.saveAddress(const Address(id: 'a-new', label: 'Hostel', line: 'Block C, Room 12'));
      expect(s.addresses.length, n + 1);
      s.saveAddress(const Address(id: 'a-new', label: 'Hostel', line: 'Block D, Room 4'));
      expect(s.addresses.firstWhere((a) => a.id == 'a-new').line, 'Block D, Room 4');
      s.deleteAddress('a-new');
      expect(s.addresses.length, n);
    });

    test('only one default address', () {
      final s = AppState();
      final other = s.addresses.firstWhere((a) => !a.isDefault);
      s.saveAddress(Address(id: other.id, label: other.label, line: other.line, phone: other.phone, isDefault: true));
      expect(s.addresses.where((a) => a.isDefault).length, 1);
      expect(s.deliveryAddress!.id, other.id);
    });

    test('deleting the default promotes another address to default', () {
      final s = AppState();
      final def = s.addresses.firstWhere((a) => a.isDefault);
      s.deleteAddress(def.id);
      expect(s.addresses.where((a) => a.isDefault).length, 1);
      expect(s.deliveryAddress, isNotNull);
    });
  });

  group('Session', () {
    test('logout signs out and empties the cart', () {
      final s = _withOfficeThali()..loggedIn = true;
      s.logout();
      expect(s.loggedIn, isFalse);
      expect(s.cart.isEmpty, isTrue);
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

  test('setMenuQty keeps slots in step with items and ends the trial on a second slot', () {
    final app = AppState();
    final k = kitchens.firstWhere((k) => k.id == 'amma');
    final m = k.meals.firstWhere((m) => m.slots.length > 1);
    final a = m.slots.first, b = m.slots.last;
    app.startCart(k);
    app.setMenuQty(a, m, 1);
    expect(app.cart.slots, {a});
    app.setPlan(PlanKind.trial);
    expect(app.setMenuQty(a, m, 2), isFalse);
    expect(app.cart.plan, PlanKind.trial);
    expect(app.setMenuQty(b, m, 1), isTrue, reason: 'trial covers one slot only');
    expect(app.cart.plan, PlanKind.single);
    expect(app.cart.slots, {a, b});
    app.setMenuQty(b, m, 0);
    expect(app.cart.slots, {a});
    app.setMenuQty(a, m, 0);
    expect(app.cart.isEmpty, isTrue);
  });
}
