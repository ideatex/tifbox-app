import 'dart:math';

import 'package:flutter/widgets.dart';

import '../core/errors.dart';
import 'mock_data.dart';

export '../core/errors.dart';
import 'models.dart';

/// Lets designers and QA preview every screen's loading, empty and error
/// states (Settings → Preview screen states, and the Design System gallery).
enum DemoScenario { normal, slow, empty, error }

/// Mock API. Every call goes through [_call] so the scenario switch applies to
/// the whole app. Swap this class for the real HTTP client.
class Api {
  Api(this.state);
  final AppState state;

  Future<T> _call<T>(T Function() data, {T Function()? empty}) async {
    final s = state.scenario;
    await Future<void>.delayed(Duration(milliseconds: s == DemoScenario.slow ? 2600 : 650));
    if (s == DemoScenario.error) {
      throw const ApiException("We couldn't reach TIFBOX. Check your internet connection and try again.", kind: ApiFailure.offline);
    }
    if (s == DemoScenario.empty && empty != null) return empty();
    return data();
  }

  Future<List<Kitchen>> nearbyKitchens({KitchenFilter? filter}) => _call(() {
        final f = filter ?? const KitchenFilter();
        return f.apply(kitchens.where((k) => k.distanceKm <= state.radiusKm).toList());
      }, empty: () => []);

  Future<Kitchen> kitchen(String id) => _call(() => kitchenById(id));
  Future<List<Review>> reviewsFor(String id) => _call(() => reviews, empty: () => []);
  Future<List<Order>> orders() => _call(() => state.orders, empty: () => []);
  Future<List<Subscription>> subscriptions() => _call(() => state.subscriptions, empty: () => []);
  Future<List<AppNotification>> notifications() => _call(() => state.notifications, empty: () => []);
  Future<List<Address>> addresses() => _call(() => state.addresses, empty: () => []);
  Future<List<Review>> myReviews() => _call(() => state.myReviews, empty: () => []);

  Future<List<Object>> search(String q) => _call(() {
        final ql = q.toLowerCase().trim();
        if (ql.isEmpty) return <Object>[];
        final out = <Object>[];
        for (final k in kitchens) {
          if (k.name.toLowerCase().contains(ql) || k.cuisine.toLowerCase().contains(ql)) out.add(k);
          for (final m in k.meals) {
            if (m.name.toLowerCase().contains(ql) || m.description.toLowerCase().contains(ql)) out.add((k, m));
          }
        }
        return out;
      }, empty: () => []);

  Future<void> placeOrder() => _call(() {});
  Future<void> login() => _call(() {});
}

class KitchenFilter {
  const KitchenFilter({
    this.sort = 'Nearest First',
    this.maxKm = 10,
    this.diet,
    this.slots = const {},
    this.minRating = 0,
    this.cuisines = const {},
    this.offersOnly = false,
  });

  final String sort;
  final double maxKm;
  final Diet? diet;
  final Set<MealSlot> slots;
  final double minRating;
  final Set<String> cuisines;
  final bool offersOnly;

  int get activeCount =>
      (sort != 'Nearest First' ? 1 : 0) + (maxKm < 10 ? 1 : 0) + (diet != null ? 1 : 0) + slots.length +
      (minRating > 0 ? 1 : 0) + cuisines.length + (offersOnly ? 1 : 0);

  KitchenFilter copyWith({String? sort, double? maxKm, Diet? diet, bool clearDiet = false, Set<MealSlot>? slots,
          double? minRating, Set<String>? cuisines, bool? offersOnly}) =>
      KitchenFilter(
        sort: sort ?? this.sort,
        maxKm: maxKm ?? this.maxKm,
        diet: clearDiet ? null : (diet ?? this.diet),
        slots: slots ?? this.slots,
        minRating: minRating ?? this.minRating,
        cuisines: cuisines ?? this.cuisines,
        offersOnly: offersOnly ?? this.offersOnly,
      );

  List<Kitchen> apply(List<Kitchen> list) {
    var r = list.where((k) {
      if (k.distanceKm > maxKm) return false;
      if (diet == Diet.pureVeg && k.diet != Diet.pureVeg) return false;
      if (diet == Diet.nonVeg && k.diet == Diet.pureVeg) return false;
      if (slots.isNotEmpty && !slots.every(k.slots.contains)) return false;
      if (k.rating < minRating) return false;
      if (cuisines.isNotEmpty && !cuisines.any((c) => k.cuisine.contains(c))) return false;
      if (offersOnly && k.offer == null && !k.freeDelivery) return false;
      return true;
    }).toList();
    switch (sort) {
      case 'Highest Rated':
        r.sort((a, b) => b.rating.compareTo(a.rating));
      case 'Price: Low to High':
        r.sort((a, b) => a.startingPrice.compareTo(b.startingPrice));
      default:
        r.sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
    }
    return r;
  }
}

/// A cart line is one meal in one slot.
typedef CartKey = (MealSlot, String mealId);

class Cart {
  Kitchen? kitchen;
  final Set<MealSlot> slots = {};
  final Map<CartKey, int> qty = {};
  PlanKind plan = PlanKind.single;
  String? promo;
  String notes = '';

  bool get isEmpty => qty.values.every((q) => q == 0);
  int get itemCount => qty.values.fold(0, (a, b) => a + b);

  Meal meal(String id) => kitchen!.meals.firstWhere((m) => m.id == id);

  List<(MealSlot, Meal, int)> get lines => [
        for (final s in MealSlot.values)
          for (final e in qty.entries)
            if (e.key.$1 == s && e.value > 0) (s, meal(e.key.$2), e.value),
      ];

  /// Quantity a meal has per selected slot (used by the menu stepper).
  int qtyFor(String mealId) {
    final v = qty.entries.where((e) => e.key.$2 == mealId).map((e) => e.value);
    return v.isEmpty ? 0 : v.reduce(max);
  }

  /// Number of distinct slots per meal → One/Two/Three Time plan.
  int timesFor(String mealId) => qty.entries.where((e) => e.key.$2 == mealId && e.value > 0).length;

  int get itemTotal {
    if (kitchen == null) return 0;
    if (plan == PlanKind.single) return lines.fold(0, (a, l) => a + l.$2.price * l.$3);
    final ids = qty.entries.where((e) => e.value > 0).map((e) => e.key.$2).toSet();
    return ids.fold(0, (a, id) {
      final m = meal(id);
      final times = timesFor(id).clamp(1, 3);
      return a + planPrice(m, plan, times).price * qtyFor(id);
    });
  }

  int get discount {
    final p = promos[promo];
    if (p == null) return 0;
    return (itemTotal * p).round().clamp(0, plan == PlanKind.single ? 100 : 1500);
  }

  int get total => itemTotal - discount;

  String get planTitle {
    if (plan == PlanKind.single || kitchen == null || isEmpty) return 'Single Order · Today';
    final id = qty.entries.firstWhere((e) => e.value > 0).key.$2;
    return planPrice(meal(id), plan, timesFor(id).clamp(1, 3)).title;
  }

  void clear() {
    kitchen = null;
    slots.clear();
    qty.clear();
    plan = PlanKind.single;
    promo = null;
    notes = '';
  }
}

/// App-wide state for the customer app (session, location, cart, data).
class AppState extends ChangeNotifier {
  AppState() {
    api = Api(this);
  }

  late final Api api;
  DemoScenario scenario = DemoScenario.normal;

  // Session & location
  bool loggedIn = false;
  String userName = 'Aarav Sharma';
  String phone = '+91 98765 43210';
  String email = 'aarav.sharma@example.com';
  double radiusKm = 5;
  Address? deliveryAddress = addressesSeed.first;

  // Data
  final List<Address> addresses = [...addressesSeed];
  final List<Order> orders = seedOrders();
  final List<Subscription> subscriptions = seedSubscriptions();
  final List<AppNotification> notifications = [...seedNotifications];
  final List<Review> myReviews = [...myReviewsSeed];
  final Set<String> favorites = {'amma'};
  /// Last filter the customer applied; Home's filter button and the kitchen
  /// list reopen with it instead of starting over.
  KitchenFilter kitchenFilter = const KitchenFilter();

  final List<String> recentSearches = ["Amma's Spice Kitchen", 'Student Thali', 'Healthy Bowl'];
  final Cart cart = Cart();
  Order? lastOrder;

  // Settings
  bool orderAlerts = true;
  bool tiffinReminders = true;
  bool promoAlerts = false;

  int get unreadCount => notifications.where((n) => !n.read).length;
  String get firstName => userName.split(' ').first;

  void update(VoidCallback fn) {
    fn();
    notifyListeners();
  }

  void setScenario(DemoScenario s) => update(() => scenario = s);

  void toggleFavorite(String id) => update(() => favorites.contains(id) ? favorites.remove(id) : favorites.add(id));

  void markAllRead() => update(() {
        for (var i = 0; i < notifications.length; i++) {
          final n = notifications[i];
          notifications[i] = AppNotification(id: n.id, kind: n.kind, title: n.title, body: n.body, ago: n.ago, read: true, orderId: n.orderId);
        }
      });

  // ---- Cart actions
  void startCart(Kitchen k) {
    if (cart.kitchen?.id != k.id) {
      cart.clear();
      cart.kitchen = k;
      cart.slots.addAll(k.slots.contains(MealSlot.lunch) ? {MealSlot.lunch} : {k.slots.first});
    }
    notifyListeners();
  }

  void toggleSlot(MealSlot s) => update(() {
        if (cart.slots.contains(s)) {
          if (cart.slots.length == 1) return;
          cart.slots.remove(s);
          cart.qty.removeWhere((k, _) => k.$1 == s);
        } else {
          cart.slots.add(s);
          // Meals already chosen are added to the new slot too.
          for (final m in cart.kitchen!.meals) {
            final q = cart.qtyFor(m.id);
            if (q > 0 && m.slots.contains(s)) cart.qty[(s, m.id)] = q;
          }
        }
      });

  /// ADD straight from a kitchen's menu: changes [m] in slot [s] only, and
  /// keeps the cart's slots in step with what is actually in it. The trial
  /// covers one slot, so adding a second slot returns the cart to a single
  /// order; returns true when that happened so the UI can say so.
  bool setMenuQty(MealSlot s, Meal m, int q) {
    var trialDropped = false;
    update(() {
      if (q > 0) {
        cart.qty[(s, m.id)] = q.clamp(1, 9);
      } else {
        cart.qty.remove((s, m.id));
      }
      final used = cart.qty.keys.map((k) => k.$1).toSet();
      if (used.isNotEmpty) {
        cart.slots
          ..clear()
          ..addAll(used);
      }
      if (cart.plan == PlanKind.trial && used.length > 1) {
        cart.plan = PlanKind.single;
        trialDropped = true;
      }
    });
    return trialDropped;
  }

  /// Sets a meal's quantity across every selected slot it is served in.
  void setMealQty(Meal m, int q) => update(() {
        for (final s in cart.slots) {
          if (m.slots.contains(s)) cart.qty[(s, m.id)] = q.clamp(0, 9);
        }
        cart.qty.removeWhere((_, v) => v == 0);
      });

  void setLineQty(MealSlot s, Meal m, int q) => update(() {
        if (q <= 0) {
          cart.qty.remove((s, m.id));
        } else {
          cart.qty[(s, m.id)] = q.clamp(1, 9);
        }
      });

  /// Changes the plan. A promo that is not valid for the new plan is removed;
  /// returns that code so the UI can tell the customer.
  String? setPlan(PlanKind k) {
    String? dropped;
    update(() {
      cart.plan = k;
      final p = cart.promo;
      if (p != null && promoError(p, k) != null) {
        cart.promo = null;
        dropped = p;
      }
    });
    return dropped;
  }

  /// Why [code] cannot be used with [plan], or null when it can.
  /// TIFBOX20: single orders only (up to ₹100). TIFBOX25: Weekly plans and above.
  static String? promoError(String code, PlanKind plan) {
    if (!promos.containsKey(code)) return 'This code is not valid';
    if (code == 'TIFBOX20' && plan != PlanKind.single) return 'TIFBOX20 works on single orders only';
    if (code == 'TIFBOX25' && (plan == PlanKind.single || plan == PlanKind.trial)) {
      return 'TIFBOX25 works on Weekly plans and above';
    }
    return null;
  }

  /// Returns null on success or an error message.
  String? applyPromo(String code) {
    final c = code.trim().toUpperCase();
    final e = promoError(c, cart.plan);
    if (e != null) return e;
    update(() => cart.promo = c);
    return null;
  }

  void removePromo() => update(() => cart.promo = null);

  Order placeOrder() {
    final k = cart.kitchen!;
    final id = 'TFB-${_nextNumber(orders.map((o) => o.id), 8500)}';
    final sub = cart.plan == PlanKind.single ? null : _subscriptionFromCart();
    final lines = [
      for (final l in cart.lines)
        OrderLine(slot: l.$1, meal: l.$2, qty: l.$3, time: switch (l.$1) {
          MealSlot.breakfast => '8:00 AM',
          MealSlot.lunch => '12:30 PM',
          MealSlot.dinner => '8:00 PM',
        }),
    ];
    final order = Order(
      id: id,
      kitchen: k,
      lines: lines,
      placedAt: 'Just now',
      state: OrderState.live,
      total: cart.total,
      discount: cart.discount,
      address: deliveryAddress ?? addresses.first,
      planTitle: cart.plan == PlanKind.single ? null : cart.planTitle,
      tracking: [
        for (final s in lines.map((l) => l.slot).toSet())
          SlotTracking(
            slot: s,
            stage: OrderStage.placed,
            window: switch (s) {
              MealSlot.breakfast => '8:00 AM – 8:30 AM',
              MealSlot.lunch => '12:30 PM – 1:15 PM',
              MealSlot.dinner => '8:00 PM – 8:45 PM',
            },
            eta: 'Waiting for kitchen to accept',
            times: {OrderStage.placed: 'Just now'},
          ),
      ],
    );
    update(() {
      orders.insert(0, order);
      if (sub != null) subscriptions.insert(0, sub);
      lastOrder = order;
      cart.clear();
    });
    return order;
  }

  /// Next free number for ids like TFB-8492 / SUB-4401 (never reuses one).
  static int _nextNumber(Iterable<String> ids, int floor) =>
      ids.map((i) => int.tryParse(i.split('-').last) ?? 0).fold(floor - 1, max) + 1;

  /// A plan purchase becomes an active subscription in My Subscriptions.
  Subscription _subscriptionFromCart() {
    final k = cart.kitchen!;
    final ids = cart.qty.entries.where((e) => e.value > 0).map((e) => e.key.$2).toSet();
    final first = cart.meal(ids.first);
    final meals = ids.fold<int>(0, (a, id) => a + planPrice(cart.meal(id), cart.plan, cart.timesFor(id).clamp(1, 3)).meals * cart.qtyFor(id));
    final end = DateTime.now().add(Duration(days: cart.plan.days));
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return Subscription(
      id: 'SUB-${_nextNumber(subscriptions.map((s) => s.id), 4400)}',
      title: cart.planTitle,
      kitchen: k,
      meal: '${first.name}${k.diet == Diet.pureVeg ? ' (Pure Veg)' : ''}',
      used: 0,
      total: meals,
      validUntil: '${months[end.month - 1]} ${end.day}',
      status: SubStatus.active,
      slots: {for (final s in MealSlot.values) if (cart.slots.contains(s) && cart.lines.any((l) => l.$1 == s)) s: s.window},
    );
  }

  void addReview(Review r) => update(() => myReviews.insert(0, r));

  void saveAddress(Address a) => update(() {
        final i = addresses.indexWhere((x) => x.id == a.id);
        if (a.isDefault) {
          for (var j = 0; j < addresses.length; j++) {
            final x = addresses[j];
            addresses[j] = Address(id: x.id, label: x.label, line: x.line, phone: x.phone);
          }
        }
        if (i >= 0) {
          addresses[i] = a;
        } else {
          addresses.add(a);
        }
        if (a.isDefault || deliveryAddress?.id == a.id) deliveryAddress = a;
      });

  void deleteAddress(String id) => update(() {
        final wasDefault = addresses.any((a) => a.id == id && a.isDefault);
        addresses.removeWhere((a) => a.id == id);
        if (wasDefault && addresses.isNotEmpty) {
          final a = addresses.first;
          addresses[0] = Address(id: a.id, label: a.label, line: a.line, phone: a.phone, isDefault: true);
        }
        if (deliveryAddress?.id == id || wasDefault) deliveryAddress = addresses.isEmpty ? null : addresses.first;
      });

  void setSubscriptionStatus(String id, SubStatus status, {String? resumesOn}) => update(() {
        final i = subscriptions.indexWhere((s) => s.id == id);
        if (i < 0) return;
        final s = subscriptions[i];
        subscriptions[i] = Subscription(
          id: s.id, title: s.title, kitchen: s.kitchen, meal: s.meal, used: s.used, total: s.total,
          validUntil: s.validUntil, status: status, slots: s.slots, resumesOn: resumesOn,
        );
      });

  void logout() => update(() {
        loggedIn = false;
        cart.clear();
      });
}

final addressesSeed = addresses;
final myReviewsSeed = myReviews;

/// Provides [AppState] to the widget tree and rebuilds dependents on change.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
  static AppState read(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

extension AppContext on BuildContext {
  AppState get app => AppScope.of(this);
  AppState get appRead => AppScope.read(this);
  Api get api => AppScope.read(this).api;
}
