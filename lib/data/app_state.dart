import 'dart:async';
import 'dart:convert';
import 'dart:math' show min;
import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../core/errors.dart';
import '../core/validate.dart';
import 'journey.dart';
import 'local_store.dart';
import 'mock_data.dart';
import 'models.dart';
import 'otp.dart';
import 'places.dart';
import 'recent.dart';

export '../core/errors.dart';
export 'journey.dart';

/// Lets designers and QA preview every screen's loading, empty and error
/// states (Settings → Preview screen states, and the Design System gallery).
enum DemoScenario { normal, slow, empty, error }

/// Everything the customer app asks of its backend. This class answers from
/// built-in demo data and is used by tests and previews; `LiveApi` overrides
/// it with Supabase.
class Api {
  Api(this.state);
  final AppState state;

  bool get isLive => false;
  String? get userId => state.loggedIn ? 'demo' : null;

  Future<T> _call<T>(T Function() data, {T Function()? empty}) async {
    final s = state.scenario;
    await Future<void>.delayed(Duration(milliseconds: s == DemoScenario.slow ? 2600 : 650));
    if (s == DemoScenario.error) {
      throw const ApiException("We couldn't reach TIFBOX. Check your internet connection and try again.", kind: ApiFailure.offline);
    }
    if (s == DemoScenario.empty && empty != null) return empty();
    return data();
  }

  // ---- Session

  /// Connects and restores a saved sign-in. Returns whether someone is
  /// signed in.
  Future<bool> restoreSession() async => state.loggedIn;

  /// Loads the signed-in customer's profile, addresses, orders and plans.
  Future<void> loadAccount() async {}

  /// Sends a code by SMS. A number without an account gets one.
  Future<void> sendOtp(String phone) => _call(() {});
  Future<void> verifyOtp(String phone, String code) => _call(() {
        if (code != demoOtp) throw const ApiException('That code is not right. Check it and try again.', kind: ApiFailure.rejected, code: 'BAD_CODE');
        final d = mobileDigits(phone)!;
        state
          ..userName = _demoNames[d] ?? ''
          ..email = d == _demoPhone ? state.email : ''
          ..phone = mobileText(d);
      });

  /// Demo accounts: only this number is known at first.
  static const _demoPhone = '9876543210';
  final _demoNames = {_demoPhone: 'Aarav Sharma'};
  Future<void> saveProfile({String? name, String? email, String? phone}) => _call(() {
        if (name != null) _demoNames[mobileDigits(state.phone) ?? ''] = name;
      });

  Future<void> signOut() async {}

  /// Forgets kitchens kept by the backend itself.
  void forget() {}

  /// Kitchens already loaded for the current address, for instant counts.
  List<Kitchen> get nearbyNow => kitchens.where((k) => k.distanceKm <= state.radiusKm).toList();

  // ---- Kitchens, meals and plans

  Future<List<Kitchen>> nearbyKitchens({KitchenFilter? filter}) => _call(() {
        final f = filter ?? const KitchenFilter();
        return f.apply(kitchens.where((k) => k.distanceKm <= state.radiusKm).toList());
      }, empty: () => []);

  Future<Kitchen> kitchen(String id) => _call(() => kitchenById(id));
  Future<List<MealCategory>> mealCategories(Kitchen k) => _call(() => demoCategories(k), empty: () => []);
  Future<List<PlanQuote>> planQuotes(Kitchen k, ThaliType type) => _call(() => demoPlans(k, type), empty: () => []);
  Future<BookingRules> bookingRules() async => state.demoRules;

  /// The kitchen's own cut-offs, delivery days and closed days.
  Future<KitchenRules> kitchenRules(Kitchen k) async => state.demoKitchenRules[k.id] ?? const KitchenRules(upi: true);

  /// The kitchens that deliver this meal of this plan to [a], nearest first.
  Future<List<DeliveryKitchen>> deliveryKitchens(Address a, MealSlot slot, MealCategory c, PlanQuote p, {DateTime? start}) => _call(() {
        final reach = state.demoReach[a.id];
        return [
          for (final k in kitchens)
            if (k.available && k.slots.contains(slot) && k.meals.any((m) => m.type == c.type) && (reach == null || reach.contains(k.id)))
              () {
                final rules = state.demoRules.of(state.demoKitchenRules[k.id] ?? const KitchenRules());
                return DeliveryKitchen(
                  kitchen: k, meal: k.meals.firstWhere((m) => m.type == c.type).name, types: [for (final t in ThaliType.values) if (k.meals.any((m) => m.type == t)) t], //
                  next: rules.nextDay({slot}), onStart: start == null || rules.isOpen(slot, start, rules.now),
                );
              }(),
        ];
      });
  Future<List<Review>> reviewsFor(String id) => _call(() => reviews, empty: () => []);

  Future<List<Object>> search(String q) => _call(() => searchIn(kitchens, q), empty: () => []);

  static List<Object> searchIn(List<Kitchen> all, String q) {
    final ql = q.toLowerCase().trim();
    if (ql.isEmpty) return <Object>[];
    final out = <Object>[];
    for (final k in all) {
      if (k.name.toLowerCase().contains(ql) || k.cuisine.toLowerCase().contains(ql)) out.add(k);
      for (final m in k.meals) {
        if (m.name.toLowerCase().contains(ql) || m.description.toLowerCase().contains(ql)) out.add((k, m));
      }
    }
    return out;
  }

  // ---- Orders

  /// Places the order in [state]'s journey under [requestId]. Sending the
  /// same id again returns the first order.
  Future<PlacedOrder> placeOrder(String requestId) => _call(() {
        final seen = state.orders.where((o) => o.id == requestId).firstOrNull;
        if (seen != null) return PlacedOrder(id: seen.id, total: seen.total, earlier: true);
        final due = state.cashDue, credit = state.walletUsed;
        final o = state.recordDemoOrder(requestId);
        state.walletBalance -= credit;
        return PlacedOrder(id: o.id, total: due);
      });

  /// What [code] takes off [amount]. Refused codes throw with the reason.
  Future<({String code, num off})> checkCoupon(String code, num amount) => _call(() {
        if (code.trim().toUpperCase() != demoCoupon) throw const ApiException("We don't know that code. Check it and try again.", kind: ApiFailure.rejected, code: 'COUPON_UNKNOWN');
        return (code: demoCoupon, off: min(50, amount));
      });

  /// The order a request created, or null when it never arrived.
  Future<PlacedOrder?> findOrder(String requestId) => _call(() {
        final o = state.orders.where((o) => o.id == requestId).firstOrNull;
        return o == null ? null : PlacedOrder(id: o.id, total: o.total, earlier: true);
      });

  /// The UPI payment of an order. Null when it is paid another way.
  Future<UpiPayment?> upiPayment(String orderId) => _call(() {
        final o = state.orders.firstWhere((o) => o.id == orderId);
        if (!o.upi) return null;
        final st = switch (o.pay) { PayState.paid => UpiState.paid, PayState.checking => UpiState.checking, _ => state.demoRefusal == null ? UpiState.waiting : UpiState.refused };
        final n = indiaNow();
        return UpiPayment(state: st, amount: o.total, upiId: 'demo.kitchen@upi', payee: o.kitchen.name, note: 'TIFBOX ${o.ref}', until: DateTime(n.year, n.month, n.day + 1, 9), reason: state.demoRefusal, cash: true);
      });

  /// Sends the 12-digit UPI number and the screenshot. The kitchen looks for
  /// the money and confirms it.
  Future<void> sendUpi(String orderId, String reference, Uint8List proof, String type) => _call(() {
        state.demoRefusal = null;
        state.demoPay(orderId, PayState.checking);
      });
  Future<void> payCashInstead(String orderId) => _call(() => state.demoPay(orderId, PayState.due, upi: false));

  Future<List<Order>> orders() => _call(() => state.orders, empty: () => []);
  Future<List<Subscription>> subscriptions() => _call(() => state.subscriptions, empty: () => []);
  Future<void> holdPlan(Subscription s, DateTime from, DateTime until, Set<MealSlot> slots) =>
      _call(() => state.setSubscriptionStatus(s.id, SubStatus.onHold, resumesOn: monthDay(until)));
  Future<void> resumePlan(Subscription s) => _call(() => state.setSubscriptionStatus(s.id, SubStatus.active));
  Future<void> rateOrder(Order o, int stars, String text) async {}

  // ---- Account

  Future<List<AppNotification>> notifications() => _call(() => state.notifications, empty: () => []);
  Future<void> markRead(List<String> ids) async {}

  /// Calls [onChange] when TIFBOX, a kitchen or a delivery partner changes
  /// something for this customer. Returns how to stop.
  VoidCallback watchAccount(VoidCallback onChange) => () {};

  /// Sends a message to the TIFBOX team and returns its reference.
  Future<String> contactSupport({required String topic, required String message}) => _call(() => 'DEMO1234');
  Future<List<Address>> addresses() => _call(() => state.addresses, empty: () => []);
  Future<List<Review>> myReviews() => _call(() => state.myReviews, empty: () => []);
  Future<Address> saveAddress(Address a) async => a.id.isEmpty ? a.copyWith(id: newRequestId()) : a;
  Future<void> deleteAddress(String id) async {}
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

/// The places a link can open.
enum AppLink {
  home(0),
  orders(1),
  plans(2),
  alerts(3),
  profile(4),
  help(4);

  const AppLink(this.tab);
  final int tab;

  static AppLink? parse(Uri u) {
    final parts = u.pathSegments.where((s) => s.isNotEmpty).toList();
    final String name;
    if (u.scheme == 'tifbox') {
      name = u.host.isNotEmpty ? u.host : parts.firstOrNull ?? '';
    } else {
      // Flutter may hand over only the path of an https link.
      if (u.hasAuthority && !const {'tifbox.in', 'www.tifbox.in'}.contains(u.host)) return null;
      if (parts.firstOrNull != 'open') return null;
      name = parts.length > 1 ? parts[1] : '';
    }
    return name.isEmpty ? home : values.asNameMap()[name.toLowerCase()];
  }
}

/// Where the loader sends the customer.
enum BootTarget { signIn, name, journey, home, placed }

/// App-wide state for the customer app (session, location, order journey,
/// data).
class AppState extends ChangeNotifier {
  AppState({Api Function(AppState)? api, LocalStore? store, Places? places})
      : store = store ?? LocalStore(),
        places = places ?? DemoPlaces() {
    this.api = api?.call(this) ?? Api(this);
    if (this.api.isLive) clearAccount();
  }

  late final Api api;
  final LocalStore store;
  final Places places;
  DemoScenario scenario = DemoScenario.normal;

  /// Demo builds take orders for today at any hour, so previews never depend
  /// on the clock.
  BookingRules demoRules = const BookingRules(morningCutoff: 24 * 60, eveningCutoff: 24 * 60);
  Map<String, KitchenRules> demoKitchenRules = {};
  String? demoRefusal;

  /// Demo: the kitchens that reach an address. An address that is not listed is reached by all.
  Map<String, Set<String>> demoReach = {};

  // Session & location
  bool loggedIn = false;

  /// Limits on asking for and typing codes.
  final OtpLimits otp = OtpLimits();

  Future<void> sendCode(String phone) => otp.send(phone, () => api.sendOtp(phone));
  Future<void> verifyCode(String phone, String code) => otp.verify(phone, code, () => api.verifyOtp(phone, code));

  /// A new account has no name yet. It is asked for before anything else.
  bool get needsName => userName.trim().isEmpty;
  String userName = 'Aarav Sharma';
  String phone = '+91 98765 43210';
  String email = 'aarav.sharma@example.com';
  double radiusKm = 5;
  Address? deliveryAddress = addressesSeed.first;

  /// Credit TIFBOX has given this customer, in rupees.
  num walletBalance = 120;

  // Data
  final List<Address> addresses = [...addressesSeed];
  final List<Order> orders = seedOrders();
  final List<Subscription> subscriptions = seedSubscriptions();
  final List<AppNotification> notifications = [...seedNotifications];
  final List<Review> myReviews = [...myReviewsSeed];
  final Set<String> favorites = {'amma'};

  /// Goes up when the customer changes their orders or plans, so lists know
  /// to load again.
  int accountRev = 0;

  /// Last filter the customer applied; Home's filter button and the kitchen
  /// list reopen with it instead of starting over.
  KitchenFilter kitchenFilter = const KitchenFilter();

  final List<String> recentSearches = ["Amma's Spice Kitchen", 'Student Thali', 'Healthy Bowl'];

  // Settings
  bool offerAlerts = true;

  void setOfferAlerts(bool on) {
    update(() => offerAlerts = on);
    unawaited(store.write('offerAlerts', '$on'));
  }

  /// Alerts to list: without the ones removed on this phone, and without
  /// offers when the customer turned those off.
  List<AppNotification> get alerts => [
        for (final n in notifications)
          if (!hiddenAlerts.contains(n.id) && (offerAlerts || n.kind != NotifKind.offer)) n,
      ];
  int get unreadCount => alerts.where((n) => !n.read).length;

  /// Alerts removed on this phone. The server keeps its own record.
  final Set<String> hiddenAlerts = {};
  void hideAlert(String id, {bool hide = true}) {
    update(() => hide ? hiddenAlerts.add(id) : hiddenAlerts.remove(id));
    unawaited(store.write('hiddenAlerts', jsonEncode(hiddenAlerts.toList())));
  }
  /// Changes whenever anything in [list] is added, removed or replaced.
  static int stamp(Iterable<Object> list) => Object.hashAll(list);

  String get firstName => userName.split(' ').first;
  bool get hasPhone => mobileDigits(phone) != null;

  void update(VoidCallback fn) {
    fn();
    notifyListeners();
  }

  void setScenario(DemoScenario s) => update(() {
        recent.clear();
        scenario = s;
      });

  // ---------------------------------------------------------------- Loading

  /// Server answers the screens share. Every screen reads through the methods
  /// below, so opening the same thing twice does not load it twice.
  final Recent recent = Recent();

  /// The next look at anything asks the server again.
  void forget() {
    recent.expire();
    api.forget();
  }

  String get _spot => '${deliveryAddress?.lat},${deliveryAddress?.lng}';
  String get _nearKey => 'near $_spot $radiusKm';
  String _mealsKey(Kitchen k) => 'meals ${k.id} $_spot';
  String _plansKey(Kitchen k, ThaliType t) => 'plans ${k.id} ${t.name} $_spot';

  Future<List<Kitchen>> loadKitchens() => recent.get(_nearKey, api.nearbyKitchens);
  List<Kitchen>? get knownKitchens {
    final known = recent.peek<List<Kitchen>>(_nearKey);
    // Another radius around the same address needs no request.
    return known ?? (api.isLive && api.nearbyNow.isNotEmpty ? api.nearbyNow : null);
  }

  Future<Kitchen> loadKitchen(String id) => recent.get('kitchen $id $_spot', () => api.kitchen(id));
  Kitchen? knownKitchen(String id) => recent.peek<Kitchen>('kitchen $id $_spot') ?? knownKitchens?.where((k) => k.id == id).firstOrNull;

  Future<List<MealCategory>> loadMeals(Kitchen k) => recent.get(_mealsKey(k), () => api.mealCategories(k));
  List<MealCategory>? knownMeals(Kitchen k) => recent.peek(_mealsKey(k));

  Future<List<PlanQuote>> loadPlans(Kitchen k, ThaliType t) => recent.get(_plansKey(k, t), () => api.planQuotes(k, t));
  List<PlanQuote>? knownPlans(Kitchen k, ThaliType t) => recent.peek(_plansKey(k, t));

  Future<BookingRules> loadRules() => recent.get('rules', api.bookingRules);
  BookingRules? get knownRules => recent.peek('rules');

  Future<KitchenRules> _kitchenRules(Kitchen k) => recent.get('hours ${k.id}', () => api.kitchenRules(k));

  Future<void> warmRules(Kitchen k) => _kitchenRules(k);

  /// The rules of one kitchen by itself, when they are known.
  BookingRules? knownRulesOf(Kitchen k) => switch ((knownRules, recent.peek<KitchenRules>('hours ${k.id}'))) { (final r?, final own?) => r.of(own), _ => null };

  /// The ordering rules together with this kitchen's own, and with those of
  /// the second kitchen when the journey has one.
  Future<BookingRules> loadKitchenRules(Kitchen k) async {
    final o = journey.other;
    final (r, own, second) = await together(loadRules(), _kitchenRules(k), o == null ? Future<KitchenRules?>.value() : _kitchenRules(o.kitchen));
    return second == null ? r.of(own) : r.of(own).withOther(o!.slot, r.of(second));
  }

  BookingRules? knownKitchenRules(Kitchen k) {
    final own = knownRulesOf(k), o = journey.other;
    if (own == null || o == null) return own;
    final second = knownRulesOf(o.kitchen);
    return second == null ? null : own.withOther(o.slot, second);
  }

  Future<List<Review>> loadReviews(String kitchen) => recent.get('reviews $kitchen', () => api.reviewsFor(kitchen));
  List<Review>? knownReviews(String kitchen) => recent.peek('reviews $kitchen');

  Future<List<Order>> loadOrders() => recent.get('orders', api.orders);
  List<Order>? get knownOrders => recent.peek('orders');
  Future<List<Subscription>> loadSubscriptions() => recent.get('subscriptions', api.subscriptions);
  List<Subscription>? get knownSubscriptions => recent.peek('subscriptions');
  Future<List<AppNotification>> loadAlerts() => recent.get('alerts', api.notifications);
  List<AppNotification>? get knownAlerts => recent.peek('alerts');
  Future<List<Address>> loadAddresses() => recent.get('addresses', api.addresses);
  List<Address>? get knownAddresses => recent.peek('addresses');
  Future<List<Review>> loadMyReviews() => recent.get('my reviews', api.myReviews);
  List<Review>? get knownMyReviews => recent.peek('my reviews');

  /// Loads what the customer is about to need. A failure is reported by the
  /// screen that really needs it.
  void warm(Future<Object?> Function() load) => unawaited(load().then<void>((_) {}, onError: (Object _) {}));

  DateTime? _loadedAt;

  /// Loads the account and hands its lists to the tabs, which then open
  /// without loading them a second time.
  Future<void> _loadAccount() async {
    await api.loadAccount();
    _loadedAt = DateTime.now();
    recent
      ..put('orders', orders)
      ..put('subscriptions', subscriptions)
      ..put('alerts', notifications)
      ..put('addresses', addresses);
  }

  /// Anything may have changed while the app was in the background. A short
  /// look away (a permission question, the photo picker) is not that.
  Future<void> resumed() async {
    final at = _loadedAt;
    if (at != null && DateTime.now().difference(at) < const Duration(seconds: 15)) return;
    await refreshAccount();
  }

  void toggleFavorite(String id) {
    update(() => favorites.contains(id) ? favorites.remove(id) : favorites.add(id));
    unawaited(store.write('favorites', jsonEncode(favorites.toList())));
  }

  void markAllRead() => markRead([for (final n in alerts) n.id]);

  /// Shown as read at once; the server is told in the background.
  void markRead(List<String> ids) {
    final changed = <String>[];
    update(() {
      for (var i = 0; i < notifications.length; i++) {
        if (notifications[i].read || !ids.contains(notifications[i].id)) continue;
        changed.add(notifications[i].id);
        notifications[i] = notifications[i].asRead;
      }
    });
    if (changed.isNotEmpty) unawaited(api.markRead(changed).catchError((Object _) {}));
  }

  Future<void>? _refreshing;

  /// Loads the account again without disturbing what is on screen. Used when
  /// the app comes back to the front and when the server reports a change.
  Future<void> refreshAccount() => _refreshing ??= _refresh().whenComplete(() => _refreshing = null);
  Future<void> _refresh() async {
    if (!loggedIn || !api.isLive) return;
    try {
      await _loadAccount();
      notifyListeners();
    } on ApiException {
      // What is on screen stays; the next refresh tries again.
    }
  }

  // ---------------------------------------------------------------- Links

  /// Where a link into the app wants to go, until the signed-in shell has
  /// opened it. Only the places listed in [AppLink] can be opened.
  AppLink? pendingLink;

  /// Takes `https://tifbox.in/open/orders` or `tifbox://orders`. Anything
  /// else is ignored and the app opens as usual.
  void openLink(Uri uri) {
    final l = AppLink.parse(uri);
    if (l != null) update(() => pendingLink = l);
  }

  /// Drops everything that belongs to one customer.
  void clearAccount() {
    userName = '';
    phone = '';
    email = '';
    deliveryAddress = null;
    walletBalance = 0;
    addresses.clear();
    orders.clear();
    subscriptions.clear();
    notifications.clear();
    myReviews.clear();
    favorites.clear();
    recentSearches.clear();
  }

  // ---------------------------------------------------------------- Start-up

  /// Set by [boot] and by re-checks when a saved choice is no longer on offer.
  String? journeyNotice;

  /// The order an interrupted attempt turned out to have placed.
  PlacedOrder? recovered;

  /// Restores the session and any unfinished journey, checked against current
  /// data, and says where to go. Throws when the server cannot be reached.
  Future<BootTarget> boot() async {
    final signedIn = await api.restoreSession();
    if (!signedIn) {
      loggedIn = false;
      return BootTarget.signIn;
    }
    await _loadAccount();
    loggedIn = true;
    if (needsName) return BootTarget.name;
    final [fav, offers, hidden] = await Future.wait([store.read('favorites'), store.read('offerAlerts'), store.read('hiddenAlerts')]);
    if (fav != null) {
      favorites
        ..clear()
        ..addAll((jsonDecode(fav) as List).cast<String>());
    }
    offerAlerts = offers != 'false';
    if (hidden != null) hiddenAlerts.addAll((jsonDecode(hidden) as List).cast<String>());
    final target = await _restoreJourney();
    notifyListeners();
    return target;
  }

  Future<BootTarget> _restoreJourney() async {
    final raw = await store.read('journey');
    final saved = SavedJourney.parse(raw);
    final mine = saved != null && jsonDecode(raw!)['user'] == api.userId;
    final fallback = orders.isEmpty && subscriptions.isEmpty ? BootTarget.journey : BootTarget.home;
    if (!mine) return fallback;

    radiusKm = saved.radiusKm ?? radiusKm;
    final a = addresses.where((x) => x.id == saved.addressId).firstOrNull;
    if (a != null) deliveryAddress = a;

    // An order may have gone through just before the app was closed.
    for (final id in [saved.requestId, saved.uncertainId].nonNulls) {
      final found = await api.findOrder(id);
      if (found != null) {
        recovered = found;
        journey.clear();
        await _saveJourney();
        return BootTarget.placed;
      }
    }
    if (saved.kitchenId == null || deliveryAddress == null) return fallback;
    journeyNotice = await _rebuild(kitchenId: saved.kitchenId, type: saved.category, planId: saved.planId, slots: saved.slots, start: saved.start, other: saved.other);
    journey.step = saved.step.index <= furthestStep.index ? saved.step : furthestStep;
    await _saveJourney();
    return journey.kitchen == null ? fallback : BootTarget.journey;
  }

  // ---------------------------------------------------------------- Journey

  final Journey journey = Journey();

  /// The last step whose earlier choices are all made.
  JourneyStep get furthestStep {
    if (deliveryAddress?.hasPin != true) return JourneyStep.location;
    if (journey.kitchen == null) return JourneyStep.kitchen;
    if (journey.category == null) return JourneyStep.category;
    if (!journey.scheduled) return JourneyStep.plan;
    return JourneyStep.payment;
  }

  Future<void> _saveJourney() => store.write(
        'journey',
        loggedIn && (journey.started || journey.step != JourneyStep.location) ? jsonEncode({...journey.toJson(), 'user': api.userId, 'address': deliveryAddress?.id, 'radius': radiusKm}) : null,
      );

  /// Applies a change to the choices. A request already sent for the old
  /// choices is kept aside to be looked up, never forgotten.
  void _choose(VoidCallback fn) {
    fn();
    if (journey.requestId != null) {
      journey.uncertainId ??= journey.requestId;
      journey.requestId = null;
    }
    journeyNotice = null;
    notifyListeners();
    unawaited(_saveJourney());
  }

  void goToStep(JourneyStep s) {
    if (s.index > furthestStep.index) return;
    update(() => journey.step = s);
    unawaited(_saveJourney());
  }

  void pickKitchen(Kitchen k) => _choose(() {
        if (journey.kitchen?.id != k.id) {
          journey
            ..category = null
            ..plan = null
            ..start = null
            ..other = null
            ..missed = null
            ..slots.clear();
        }
        journey.kitchen = k;
      });

  void pickCategory(MealCategory c) => _choose(() {
        // The second kitchen was chosen for this meal, so it is asked for again.
        if (journey.category?.type != c.type) {
          journey
            ..plan = null
            ..other = null;
        }
        journey.category = c;
      });

  /// Wallet credit this order would use, and the cash left to pay.
  num get walletUsed => journey.useWallet ? min(walletBalance, journey.payable) : 0;
  num get cashDue => journey.payable - walletUsed;

  Future<void> applyCoupon(String code) async {
    final price = journey.plan!.price;
    final c = await api.checkCoupon(code.trim(), price);
    // The plan may have changed while the code was being checked.
    if (journey.plan?.price == price) _choose(() => journey.coupon = c);
  }

  void removeCoupon() => _choose(() => journey.coupon = null);
  void useWallet(bool on) => _choose(() => journey.useWallet = on);
  void payBy(PayBy p) => _choose(() => journey.payBy = p);

  void pickPlan(PlanQuote p) => _choose(() {
        // An offer was worked out for the old plan's price.
        if (journey.plan?.price != p.price) journey.coupon = null;
        journey.plan = p;
        if (p.mealsPerDay == 2) {
          journey.slots
            ..clear()
            ..addAll({MealSlot.lunch, MealSlot.dinner});
        } else {
          journey.other = null;
          if (journey.slots.length != 1) journey.slots.clear();
        }
      });

  /// Sends one of the two daily meals to a second address. Null: both go to
  /// the first one again.
  void pickOther(OtherDelivery? o) => _choose(() => journey.other = o != null && o.address.id == deliveryAddress?.id && o.kitchen.id == journey.kitchen?.id ? null : o);

  Address addressFor(MealSlot s) => journey.other?.slot == s ? journey.other!.address : deliveryAddress!;

  /// The kitchens that can bring [slot] to [a] for the chosen meal and plan.
  /// Always asked again: it decides who gets the order.
  Future<List<DeliveryKitchen>> kitchensFor(Address a, MealSlot slot) => api.deliveryKitchens(a, slot, journey.category!, journey.plan!, start: journey.start);

  /// Slots of a two-time plan are fixed: lunch and dinner.
  void pickSlot(MealSlot s) => _choose(() {
        if (journey.plan?.mealsPerDay == 2) return;
        journey.slots
          ..clear()
          ..add(s);
      });

  void pickStart(DateTime? d) => _choose(() => journey
    ..start = d == null ? null : dateOnly(d)
    ..missed = null);

  /// The first chosen meal that cannot start on the chosen date, if any.
  MissedDay? missedDay(BookingRules rules) {
    final d = journey.start, now = rules.now;
    if (d == null) return null;
    for (final s in MealSlot.offered.where(journey.slots.contains)) {
      final why = rules.check(s, d, now);
      if (why != DayState.open) return (day: d, slot: s, why: why);
    }
    return null;
  }

  /// The customer has been told about [Journey.missed].
  MissedDay? takeMissed() {
    final m = journey.missed;
    journey.missed = null;
    return m;
  }

  void pickLocation(Address a) => _choose(() => deliveryAddress = a);
  void pickRadius(double km) => _choose(() => radiusKm = km.clamp(1, 10));

  /// Checks the current choices against live data again: after the address
  /// changed, or when the server refused the order. Returns what changed.
  Future<String?> recheckJourney() async {
    final j = journey;
    if (j.kitchen == null) return null;
    final note = await _rebuild(kitchenId: j.kitchen?.id, type: j.category?.type, planId: j.plan?.id, slots: {...j.slots}, start: j.start, oldPrice: j.plan?.price,
        other: j.other == null ? null : (slot: j.other!.slot, address: j.other!.address.id, kitchen: j.other!.kitchen.id));
    if (j.step.index > furthestStep.index) j.step = furthestStep;
    journeyNotice = note;
    notifyListeners();
    await _saveJourney();
    return note;
  }

  Future<BookingRules> _askRules(Kitchen k) async {
    final (rules, own, _) = await together(api.bookingRules(), api.kitchenRules(k), Future<void>.value());
    recent
      ..put('rules', rules)
      ..put('hours ${k.id}', own);
    return rules.of(own);
  }

  /// Loads everything first and only then replaces the choices, so a failed
  /// request leaves them as they were.
  Future<String?> _rebuild({String? kitchenId, ThaliType? type, String? planId, Set<MealSlot> slots = const {}, DateTime? start, num? oldPrice, ({MealSlot slot, String address, String kitchen})? other}) async {
    final near = await api.nearbyKitchens();
    recent.put(_nearKey, near);
    final k = near.where((x) => x.id == kitchenId && x.available).firstOrNull;
    MealCategory? c;
    PlanQuote? p;
    BookingRules? rules;
    if (k != null && type != null) {
      // Asked together: one wait instead of three.
      final (meals, plans, now) = await together(api.mealCategories(k), planId == null ? Future.value(const <PlanQuote>[]) : api.planQuotes(k, type), _askRules(k));
      recent.put(_mealsKey(k), meals);
      if (planId != null) recent.put(_plansKey(k, type), plans);
      c = meals.where((x) => x.type == type && x.available).firstOrNull;
      if (c != null) p = plans.where((x) => x.id == planId).firstOrNull;
      rules = now;
    }
    final keptSlots = p != null && slots.length == p.mealsPerDay && slots.every(k!.slots.contains);
    // The second delivery is checked like the first: its address, and that its kitchen still goes there.
    OtherDelivery? second;
    String? lost;
    if (other != null && keptSlots && p.mealsPerDay == 2) {
      final to = addresses.where((a) => a.id == other.address && a.hasPin).firstOrNull;
      if (to == null) {
        lost = 'The address for your ${other.slot.label.toLowerCase()} is gone. Please choose again where it goes.';
      } else if (to.id != deliveryAddress?.id || other.kitchen != kitchenId) {
        final found = (await api.deliveryKitchens(to, other.slot, c!, p, start: start)).where((x) => x.kitchen.id == other.kitchen).firstOrNull;
        if (found == null) {
          lost = 'The kitchen for your ${other.slot.label.toLowerCase()} no longer delivers to ${to.label}. Please choose again where it goes.';
        } else {
          second = OtherDelivery(slot: other.slot, address: to, kitchen: found.kitchen);
          final main = rules!;
          rules = main.withOther(other.slot, second.kitchen.id == kitchenId ? main : await _askRules(second.kitchen));
        }
      }
    }
    MissedDay? missed;
    if (keptSlots && start != null) {
      final now = rules!.now;
      final s = MealSlot.offered.where((s) => slots.contains(s) && !rules!.isOpen(s, start, now)).firstOrNull;
      if (s != null) missed = (day: dateOnly(start), slot: s, why: rules.check(s, start, now));
    }
    // Without its second delivery the plan step has to be seen again.
    final keptStart = keptSlots && start != null && missed == null && lost == null;
    journey
      ..kitchen = k
      ..category = c
      ..plan = p
      ..start = keptStart ? dateOnly(start) : null
      ..other = second
      ..missed = missed
      ..slots.clear();
    if (keptSlots) journey.slots.addAll(slots);

    if (kitchenId != null && k == null) return 'That kitchen does not deliver to this address right now. Please pick another.';
    if (type != null && c == null) return '${k?.name} is not serving that meal right now. Please pick another.';
    if (planId != null && p == null) return 'That plan is no longer offered. Please pick another.';
    if (p != null && oldPrice != null && oldPrice != p.price) return 'The price of ${p.title} is now ₹${p.price.round()} (it was ₹${oldPrice.round()}).';
    if (slots.isNotEmpty && !keptSlots) return 'That meal slot is no longer available. Please pick another.';
    if (lost != null) return lost;
    if (start != null && !keptStart) return 'That start date has closed. Please pick a new one.';
    return null;
  }

  Future<PlacedOrder>? _placing;
  bool get placing => _placing != null;

  /// Sends the order. Extra taps while one is on its way share its result,
  /// and retries reuse its id, so one confirmation is always one order.
  Future<PlacedOrder> placeJourney() => _placing ??= _place().whenComplete(() => _placing = null);

  Future<PlacedOrder> _place() async {
    final j = journey;
    if (!j.scheduled || deliveryAddress?.hasPin != true) {
      throw const ApiException('Please finish the earlier steps first.', kind: ApiFailure.rejected);
    }
    PlacedOrder? done;
    if (j.uncertainId != null) {
      done = await api.findOrder(j.uncertainId!);
      if (done == null) j.uncertainId = null;
    }
    if (done == null) {
      j.requestId ??= newRequestId();
      // Saved before sending: if the app dies now, it will ask about this id.
      await _saveJourney();
      try {
        done = await api.placeOrder(j.requestId!);
      } on ApiException catch (e) {
        if (!e.outcomeUnknown) j.requestId = null;
        await _saveJourney();
        rethrow;
      }
    }
    j.clear();
    journeyNotice = null;
    accountRev++;
    await _saveJourney();
    recent.expire();
    try {
      await _loadAccount();
    } on ApiException {
      // The order is placed; the lists load again when they are opened.
    }
    notifyListeners();
    return done;
  }

  /// Sends a UPI payment, then loads the orders again.
  Future<void> sendUpi(String orderId, String reference, Uint8List proof, String type) => _payment(() => api.sendUpi(orderId, reference, proof, type));
  Future<void> payCashInstead(String orderId) => _payment(() => api.payCashInstead(orderId));
  Future<void> _payment(Future<void> Function() send) async {
    await send();
    recent.expire();
    await refreshAccount();
    update(() => accountRev++);
  }

  void demoPay(String id, PayState pay, {bool upi = true}) {
    final i = orders.indexWhere((o) => o.id == id), o = orders[i];
    orders[i] = Order(
      id: o.id, kitchen: o.kitchen, lines: o.lines, placedAt: o.placedAt, state: o.state, total: o.total, address: o.address, tracking: o.tracking, discount: o.discount, walletUsed: o.walletUsed, //
      planTitle: o.planTitle, dateLabel: o.dateLabel, reference: o.reference, pay: pay, upi: upi, rateMealId: o.rateMealId, deliveries: o.deliveries,
    );
  }

  /// Demo backend: what the server would have stored.
  Order recordDemoOrder(String id) {
    final j = journey;
    final k = j.kitchen!, c = j.category!, p = j.plan!;
    final slots = MealSlot.offered.where(j.slots.contains).toList();
    final meal = k.meals.firstWhere((m) => m.type == c.type);
    final day = friendlyDate(j.start!);
    final deliveries = j.other == null ? const <SlotDelivery>[] : [for (final s in slots) SlotDelivery(slot: s, kitchen: j.kitchenFor(s), address: addressFor(s))];
    final order = Order(
      id: id,
      reference: orderRef(id),
      kitchen: k,
      lines: [for (final s in slots) OrderLine(slot: s, meal: meal, qty: 1, time: s.window)],
      placedAt: 'Just now',
      state: day == 'Today' ? OrderState.live : OrderState.scheduled,
      dateLabel: day,
      total: cashDue.round(),
      discount: (j.coupon?.off ?? 0).round(),
      walletUsed: walletUsed.round(),
      pay: cashDue == 0 ? PayState.paid : PayState.due,
      upi: j.payBy == PayBy.upi && cashDue > 0,
      address: deliveryAddress!,
      planTitle: p.title,
      deliveries: deliveries,
      tracking: [
        for (final s in slots) SlotTracking(slot: s, stage: OrderStage.placed, window: s.window, eta: 'Waiting for kitchen to accept', times: {OrderStage.placed: 'Just now'}),
      ],
    );
    orders.insert(0, order);
    subscriptions.insert(
      0,
      Subscription(
        id: 'SUB-$id',
        reference: orderRef(id),
        title: p.title,
        kitchen: k,
        meal: c.name,
        used: 0,
        total: p.meals,
        validUntil: monthDay(j.start!.add(Duration(days: p.validityDays))),
        status: SubStatus.active,
        slots: {for (final s in slots) s: s.window},
        address: deliveryAddress!.full,
        deliveries: deliveries,
      ),
    );
    return order;
  }

  // ---------------------------------------------------------------- Account

  /// Called after any successful sign-in.
  Future<void> signedIn() async {
    recent.clear();
    await _loadAccount();
    journey.clear();
    update(() => loggedIn = true);
  }

  Future<void> logout() async {
    update(() {
      loggedIn = false;
      recent.clear();
      api.forget();
      journey.clear();
      journeyNotice = null;
      recovered = null;
      if (api.isLive) clearAccount();
    });
    await store.write('journey', null);
    await store.write('favorites', null);
    await store.write('hiddenAlerts', null);
    hiddenAlerts.clear();
    pendingLink = null;
    await api.signOut();
  }

  Future<void> saveProfile({String? name, String? email, String? phone}) async {
    await api.saveProfile(name: name, email: email, phone: phone);
    update(() {
      userName = name ?? userName;
      this.email = email ?? this.email;
      this.phone = phone ?? this.phone;
    });
  }

  Future<void> rateOrder(Order o, int stars, String text, Review r) async {
    await api.rateOrder(o, stars, text);
    update(() => myReviews.insert(0, r));
  }

  Future<Address> saveAddress(Address a) async {
    final saved = api.isLive || a.id.isEmpty ? await api.saveAddress(a) : a;
    update(() {
      final i = addresses.indexWhere((x) => x.id == saved.id);
      if (saved.isDefault) {
        for (var j = 0; j < addresses.length; j++) {
          addresses[j] = addresses[j].copyWith(isDefault: false);
        }
      }
      if (i >= 0) {
        addresses[i] = saved;
      } else {
        addresses.add(saved);
      }
      if (saved.isDefault || deliveryAddress?.id == saved.id) deliveryAddress = saved;
    });
    return saved;
  }

  Future<void> deleteAddress(String id) async {
    if (api.isLive) await api.deleteAddress(id);
    update(() {
      final wasDefault = addresses.any((a) => a.id == id && a.isDefault);
      addresses.removeWhere((a) => a.id == id);
      if (wasDefault && addresses.isNotEmpty) addresses[0] = addresses.first.copyWith(isDefault: true);
      if (deliveryAddress?.id == id || wasDefault) deliveryAddress = addresses.isEmpty ? null : addresses.first;
    });
  }

  void setSubscriptionStatus(String id, SubStatus status, {String? resumesOn}) => update(() {
        final i = subscriptions.indexWhere((s) => s.id == id);
        if (i < 0) return;
        final s = subscriptions[i];
        subscriptions[i] = Subscription(
          id: s.id, reference: s.reference, title: s.title, kitchen: s.kitchen, meal: s.meal, used: s.used, total: s.total,
          validUntil: s.validUntil, status: status, slots: s.slots, resumesOn: resumesOn, address: s.address, upcoming: s.upcoming,
        );
      });

  Future<void> holdPlan(Subscription s, DateTime from, DateTime until, Set<MealSlot> slots) async {
    await api.holdPlan(s, from, until, slots);
    update(() => accountRev++);
  }

  Future<void> resumePlan(Subscription s) async {
    await api.resumePlan(s);
    update(() => accountRev++);
  }
}

final addressesSeed = addresses;
final myReviewsSeed = myReviews;

/// Provides [AppState] to the widget tree and rebuilds dependents on change.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
  static AppState read(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

/// Rebuilds only when what [select] picks out of the app state changes, and
/// not for every other change. Use it for whole screens and for small parts
/// (a heart, a badge) instead of `context.app`. Lists are changed in place, so
/// select [AppState.stamp] of a list, not the list itself.
class AppSelect<T> extends StatefulWidget {
  const AppSelect({super.key, required this.select, required this.builder});
  final T Function(AppState app) select;
  final Widget Function(BuildContext context, AppState app, T value) builder;

  @override
  State<AppSelect<T>> createState() => _AppSelectState<T>();
}

class _AppSelectState<T> extends State<AppSelect<T>> {
  late final AppState _app = context.appRead;
  late T _value = widget.select(_app);

  void _look() {
    final v = widget.select(_app);
    if (v != _value) setState(() => _value = v);
  }

  @override
  void initState() {
    super.initState();
    _app.addListener(_look);
  }

  @override
  void dispose() {
    _app.removeListener(_look);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _app, _value = widget.select(_app));
}

extension AppContext on BuildContext {
  AppState get app => AppScope.of(this);
  AppState get appRead => AppScope.read(this);
  Api get api => AppScope.read(this).api;
}
