// Data and actions of the kitchen app.
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart';

import '../core/errors.dart';
import '../data/journey.dart';
import '../data/models.dart';
import '../staff/staff_meal.dart';
import '../core/validate.dart';
import '../staff/staff_state.dart';
import 'kitchen_people_data.dart';

export 'kitchen_people_data.dart';

/// Where the UPI payment of a new order stands. An order the kitchen has to
/// look for first cannot be accepted yet.
class KitchenPayment {
  const KitchenPayment({this.id, this.amount = 0, this.reference, this.proof, this.sent, this.paid = false});

  /// Null while the customer has not sent anything.
  final String? id;
  final num amount;
  final String? reference;

  /// Where the screenshot is kept.
  final String? proof;
  final DateTime? sent;
  final bool paid;
  bool get toCheck => id != null && !paid;
}

/// An order the kitchen has not answered yet.
class KitchenOrder {
  const KitchenOrder({required this.id, required this.customer, this.phone, this.address = '', required this.dish, required this.plan, this.qty = 1, required this.placed, this.share, required this.meals, this.payment});
  final String id;
  final String customer;
  final String? phone;
  final String address;
  final String dish;
  final String plan;
  final int qty;
  final DateTime placed;

  /// What the kitchen earns with the whole order. Null when not set.
  final num? share;

  /// Null for cash on delivery.
  final KitchenPayment? payment;
  bool get canAccept => payment?.paid ?? true;

  /// Every meal of the order still to come, first one first.
  final List<({String id, DateTime date, MealSlot slot})> meals;

  String get ref => '#${orderRef(id)}';
  Set<MealSlot> get slots => {for (final m in meals) m.slot};
}

class Rider {
  const Rider({required this.id, required this.name, this.phone, this.onDuty = false, this.ours = false, this.shared = false, this.mine = false, this.active = true, this.vehicle, this.licence});
  final String id;
  final String name;
  final String? phone;
  final bool onDuty;

  /// Rides for this kitchen, not for every kitchen.
  final bool ours;

  /// Rides for any kitchen. A rider who is neither once had a meal from here.
  final bool shared;

  /// This kitchen added the rider and manages the details.
  final bool mine;
  final bool active;
  final String? vehicle;
  final String? licence;

  static const vehicles = ['Bike', 'Scooter', 'Bicycle', 'Car'];
}

class KitchenProfile {
  const KitchenProfile({required this.id, required this.profileId, required this.name, this.contact, this.phone, this.about, this.cuisine, this.area, this.active = true, this.approved = true});
  final String id;
  final String profileId;
  final String name;
  final String? contact;
  final String? phone;
  final String? about;
  final String? cuisine;
  final String? area;
  final bool active;
  final bool approved;
}

/// What the main screens show: orders to answer, and yesterday to next week.
class KitchenData {
  const KitchenData({required this.kitchen, this.orders = const [], this.meals = const [], this.riders = const [], this.handovers = const [], this.offRiders = const [], this.holds = const []});
  final KitchenProfile kitchen;
  final List<KitchenOrder> orders;
  final List<StaffMeal> meals;
  final List<Rider> riders;
  final List<Handover> handovers;

  /// Riders of this kitchen that are switched off.
  final List<Rider> offRiders;

  /// Newest first.
  final List<KitchenHold> holds;
}

/// A meal as the kitchen edits it. The same record customers see and order.
class KitchenMeal {
  const KitchenMeal({required this.id, required this.type, required this.title, this.description, this.veg = true, this.kcal, this.price, this.active = true});
  final String id;
  final ThaliType? type;
  final String title;
  final String? description;
  final bool veg;
  final int? kcal;
  final num? price;
  final bool active;
}

class KitchenPhoto {
  const KitchenPhoto(this.id, this.image, this.approved);
  final String id;
  final ImageRef image;
  final bool approved;
}

class SlotHours {
  const SlotHours(this.slot, {required this.active, required this.start, required this.end, this.cutoff, this.days = const {}});
  final MealSlot slot;
  final bool active;

  /// Minutes after midnight.
  final int start;
  final int end;

  /// When orders for the same day close, and the weekdays with delivery (1 is
  /// Monday). TIFBOX sets both in the admin panel. Null when not known.
  final int? cutoff;
  final Set<int> days;
  static const _names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  String get dayNames => days.isEmpty || days.length == 7 ? 'every day' : [for (var d = 1; d <= 7; d++) if (days.contains(d)) _names[d - 1]].join(', ');
  SlotHours copyWith({bool? active, int? start, int? end}) => SlotHours(slot, active: active ?? this.active, start: start ?? this.start, end: end ?? this.end, cutoff: cutoff, days: days);

  static const usual = {MealSlot.lunch: (720, 870), MealSlot.dinner: (1170, 1305)};
}

class Payout {
  const Payout(this.amount, this.date, {this.reference, this.note});
  final num amount;
  final DateTime date;
  final String? reference;
  final String? note;
}

class Earnings {
  const Earnings({required this.orders, required this.share, required this.unpriced, required this.delivered, required this.payouts, this.received = 0});
  final int orders;
  final num share;

  /// Orders without a kitchen price. They are not part of [share].
  final int unpriced;
  final int delivered;
  final List<Payout> payouts;
  num get paid => payouts.fold(0, (a, p) => a + p.amount);

  /// What customers paid this kitchen by UPI for orders of this period.
  final num received;
}

abstract class KitchenApi extends StaffApi<KitchenData> {
  /// Says whether the money of a UPI payment has arrived. Only then the order
  /// counts as paid.
  Future<void> reviewPayment(String paymentId, {required bool received, String? reason});
  Future<Uint8List> paymentProof(String path);

  /// The UPI ID customers pay to, or nulls when there is none.
  Future<({String? id, String? name})> upi();
  Future<void> saveUpi(String? id, String? name);

  Future<void> accept(KitchenOrder o);

  /// Turns down the whole order.
  Future<void> reject(KitchenOrder o, String reason);
  Future<void> move(StaffMeal m, MealStage to);

  /// Cancels one meal of an order that is already running.
  Future<void> cancelMeal(StaffMeal m, String reason);

  /// [riderId] null takes the rider off again.
  Future<void> assign(String orderId, String? riderId);
  Future<void> saveBoxes({required DateTime date, required bool evening, required String riderId, required int given, required int back});

  Future<void> saveKitchen({required String name, required String contact, required String phone, required String about, required String cuisine});
  Future<List<KitchenMeal>> meals();
  Future<void> saveMeal(KitchenMeal d);
  Future<List<KitchenPhoto>> photos();
  Future<void> addPhoto(Uint8List bytes, String type);
  Future<void> removePhoto(KitchenPhoto p);
  Future<List<SlotHours>> hours();
  Future<void> saveHours(List<SlotHours> h);

  /// Everyone with an order here, and everyone this kitchen added.
  Future<List<KitchenCustomer>> customers();
  Future<void> addCustomer({required String name, required String phone, String? address, String? pincode});
  Future<void> updateCustomer(String id, {required String name, required String phone});

  /// [id] null adds a rider.
  Future<void> saveRider({String? id, required String name, required String phone, required String vehicle, String? licence});

  /// Returns how many planned meals have no rider now.
  Future<int> setRiderActive(String id, bool active);

  /// Moves the meals of these days to the end of each plan. [id] is made by
  /// the form, so sending it twice pauses once. [plans] null means everyone.
  Future<HoldResult> placeHold({required String id, required DateTime from, required DateTime until, required Set<MealSlot> slots, List<String>? plans, required String reason});
  Future<HoldResult> resumeHold(String id, DateTime from);

  /// Orders placed, meals delivered and payouts made in a period, both days
  /// included, as the reports in the admin panel count them.
  Future<Earnings> earnings(DateTime from, DateTime to);
}

class KitchenState extends StaffState<KitchenData, KitchenApi> {
  /// Sample data unless a live [api] is given.
  factory KitchenState([KitchenApi? api]) {
    if (api != null) return KitchenState._(api);
    final demo = DemoKitchenApi();
    return KitchenState._(demo, demo.data);
  }
  KitchenState._(super.api, [KitchenData? d]) : super(initial: d);

  static DateTime get today => dateOnly(indiaNow());

  /// New orders since the last refresh, for a message on screen.
  int newOrders = 0;

  /// Meals to work on: not on hold, not cancelled, and from accepted orders.
  List<StaffMeal> on(DateTime day, [MealSlot? slot]) =>
      data.meals.where((m) => m.date == day && (slot == null || m.slot == slot) && m.orderAccepted && m.stage != MealStage.held && m.stage != MealStage.cancelled).toList();

  /// Today first; yesterday only while something from it is unfinished.
  List<DateTime> get days {
    final t = today, y = DateTime(t.year, t.month, t.day - 1);
    return [if (on(y).any((m) => m.stage.isOpen)) y, for (var i = 0; i < 7; i++) DateTime(t.year, t.month, t.day + i)];
  }

  StaffMeal? byId(String id) => data.meals.where((m) => m.id == id).firstOrNull;
  Rider? rider(String? id) => [...data.riders, ...data.offRiders].where((r) => r.id == id).firstOrNull;

  /// The pause that is running or comes next.
  KitchenHold? get hold => (data.holds.where((h) => !h.over).toList()..sort((a, b) => a.from.compareTo(b.from))).firstOrNull;

  /// Boxes given to riders that have not come back.
  int get boxesOut => data.handovers.where((h) => !h.closed && h.given > h.back).fold(0, (a, h) => a + h.given - h.back);

  @override
  void arrived(KitchenData old, KitchenData next) {
    final known = {for (final o in old.orders) o.id};
    final n = next.orders.where((o) => !known.contains(o.id)).length;
    if (n > 0) {
      newOrders = n;
    }
  }
}

class KitchenScope extends InheritedNotifier<KitchenState> {
  const KitchenScope({super.key, required KitchenState state, required super.child}) : super(notifier: state);
}

extension KitchenContext on BuildContext {
  KitchenState get kitchen => dependOnInheritedWidgetOfExactType<KitchenScope>()!.notifier!;
  KitchenState get kitchenRead => getInheritedWidgetOfExactType<KitchenScope>()!.notifier!;
}

/// Sample data that behaves like the database, for demos and tests.
class DemoKitchenApi implements KitchenApi {
  static DateTime get _t => KitchenState.today;
  static DateTime _day(int n) => DateTime(_t.year, _t.month, _t.day + n);

  KitchenProfile _kitchen = const KitchenProfile(id: 'v1', profileId: 'k1', name: "Amma's Spice Kitchen", contact: 'Lakshmi Iyer', phone: '+919800001002', about: 'Home-style North and South Indian meals.', cuisine: 'South Indian', area: 'Malviya Nagar');
  final _riders = [
    const Rider(id: 'r1', name: 'Ramesh Kumar', phone: '9800011122', onDuty: true, ours: true, vehicle: 'Scooter'),
    const Rider(id: 'r2', name: 'Imran Khan', phone: '9800011133', shared: true, vehicle: 'Bike'),
    const Rider(id: 'r3', name: 'Suresh Meena', phone: '9800011144', ours: true, mine: true, vehicle: 'Bike', licence: 'RJ14 20190012345'),
  ];
  final List<KitchenHold> _holds = [
    KitchenHold(id: 'hold-0', from: _day(-20), until: _day(-19), planned: _day(-19), slots: const {MealSlot.lunch, MealSlot.dinner}, everyone: true, reason: 'Festival at home', placed: _day(-23), by: 'Lakshmi Iyer', meals: 9, customers: const ['Aarav Sharma', 'Sneha Rao', 'Vikram Joshi']),
  ];
  late final List<KitchenCustomer> _customers = [
    KitchenCustomer(id: 'Aarav Sharma', name: 'Aarav Sharma', phone: '9800001001', area: 'Malviya Nagar', signedIn: true, plans: [CustomerPlan(id: 's1', title: 'Monthly Premium', meal: 'Office Thali', total: 30, left: 21, ends: _day(28), next: _day(1), addedDays: 2)]),
    KitchenCustomer(id: 'Sneha Rao', name: 'Sneha Rao', phone: '9800001002', area: 'Jagatpura', signedIn: true, plans: [CustomerPlan(id: 's2', title: 'Weekly Basic', meal: 'Healthy Thali', total: 7, left: 4, ends: _day(6), next: _day(1), skipped: 1)]),
    KitchenCustomer(id: 'Vikram Joshi', name: 'Vikram Joshi', phone: '9800001003', area: 'Malviya Nagar', signedIn: true, plans: [CustomerPlan(id: 's3', title: 'Weekly Basic', meal: 'Student Thali', total: 7, left: 0, ends: _day(-2), running: false)]),
    const KitchenCustomer(id: 'Meena Soni', name: 'Meena Soni', phone: '9800001004', added: true),
  ];
  late final List<KitchenOrder> _orders = [
    KitchenOrder(id: 'tfb-8510', customer: 'Kavya Nair', phone: '+919800001010', address: '7 Shanti Path, Jawahar Nagar', dish: 'Office Thali', plan: 'Weekly plan', placed: indiaNow(), share: 457, meals: [for (var i = 1; i <= 7; i++) (id: 'n$i', date: _day(i), slot: MealSlot.lunch)]),
    KitchenOrder(id: 'tfb-8511', customer: 'Rohit Meena', phone: '+919800001011', address: 'B-12, Gandhi Path, Vaishali Nagar', dish: 'Healthy Thali', plan: 'Trial', placed: indiaNow(), share: 68, payment: KitchenPayment(id: 'pay-1', amount: 80, reference: '512345678901', proof: 'demo', sent: indiaNow()), meals: [(id: 'n8', date: _day(1), slot: MealSlot.dinner)]),
  ];
  late final List<StaffMeal> _meals = [
    _m('m1', 0, MealSlot.lunch, MealStage.delivered, 'Aarav Sharma', 'Office Thali', 'r1'),
    _m('m2', 0, MealSlot.lunch, MealStage.packed, 'Sneha Rao', 'Healthy Thali', 'r1'),
    _m('m3', 0, MealSlot.lunch, MealStage.packed, 'Neha Gupta', 'Office Thali', null),
    _m('m4', 0, MealSlot.lunch, MealStage.cooking, 'Vikram Joshi', 'Student Thali', 'r1'),
    _m('m5', 0, MealSlot.lunch, MealStage.accepted, 'Ishaan Verma', 'Office Thali', 'r1'),
    _m('m6', 0, MealSlot.lunch, MealStage.scheduled, 'Pooja Saini', 'Office Thali', 'r1'),
    _m('m7', 0, MealSlot.dinner, MealStage.scheduled, 'Aarav Sharma', 'Office Thali', 'r1'),
    _m('m8', 1, MealSlot.lunch, MealStage.scheduled, 'Sneha Rao', 'Healthy Thali', 'r1'),
  ];
  static StaffMeal _m(String id, int day, MealSlot slot, MealStage stage, String who, String dish, String? rider) => StaffMeal(
        id: id, orderId: 'tfb-9$id', userId: who, date: _day(day), slot: slot, stage: stage, customer: who, customerPhone: '+919800001001', address: '42 Gaurav Path, Malviya Nagar', dish: dish, plan: 'Weekly plan', riderId: rider, //
        kitchen: "Amma's Spice Kitchen", deliveredAt: stage.isDone ? _day(day).add(const Duration(hours: 12, minutes: 50)) : null,
      );
  final List<Handover> _handovers = [
    Handover(id: 'h0', date: _day(-1), evening: true, kitchenId: 'k1', riderId: 'r1', riderName: 'Ramesh Kumar', given: 4, back: 1, status: 'return_pending'),
  ];
  List<KitchenMeal> _onSale = const [
    KitchenMeal(id: 'd1', type: ThaliType.student, title: 'Student Thali', description: '3 phulka, dal, sabzi, rice', price: 80, kcal: 620),
    KitchenMeal(id: 'd2', type: ThaliType.office, title: 'Office Thali', description: '4 phulka, paneer, dal fry, jeera rice, curd', price: 110, kcal: 740),
    KitchenMeal(id: 'd3', type: ThaliType.healthy, title: 'Healthy Thali', description: 'Millet roti, sprouts, grilled vegetables', price: 130, kcal: 480, active: false),
  ];
  final List<KitchenPhoto> _photos = [const KitchenPhoto('p1', ImageRef.asset('assets/food/thali_north.jpg'), true), const KitchenPhoto('p2', ImageRef.asset('assets/food/curries.jpg'), false)];
  List<SlotHours> _hours = const [SlotHours(MealSlot.lunch, active: true, start: 750, end: 810, cutoff: 540), SlotHours(MealSlot.dinner, active: true, start: 1170, end: 1230, cutoff: 1020)];

  KitchenData get data => KitchenData(kitchen: _kitchen, orders: List.of(_orders), meals: List.of(_meals), riders: [for (final r in _riders) if (r.active) r], offRiders: [for (final r in _riders) if (!r.active) r], handovers: List.of(_handovers), holds: List.of(_holds));

  void _set(String id, StaffMeal Function(StaffMeal) f) {
    final i = _meals.indexWhere((m) => m.id == id);
    _meals[i] = f(_meals[i]);
  }

  static Future<void> _wait() => Future<void>.delayed(const Duration(milliseconds: 250));

  @override
  bool get isLive => false;
  @override
  Future<bool> restore() async => false;
  @override
  Future<void> signIn(String id, String password) => _wait();
  @override
  Future<void> sendOtp(String phone) => _wait();
  @override
  Future<void> verifyOtp(String phone, String code) async {
    if (code != demoOtp) throw const ApiException('That code is not right. Check it and try again.', kind: ApiFailure.rejected, code: 'BAD_CODE');
  }

  @override
  Future<void> signOut() async {}
  @override
  Future<KitchenData> load() async => data;

  @override
  Future<void> reviewPayment(String paymentId, {required bool received, String? reason}) async {
    await _wait();
    final i = _orders.indexWhere((o) => o.payment?.id == paymentId), o = _orders[i], p = o.payment!;
    _orders[i] = KitchenOrder(id: o.id, customer: o.customer, phone: o.phone, address: o.address, dish: o.dish, plan: o.plan, qty: o.qty, placed: o.placed, share: o.share, meals: o.meals, payment: received ? KitchenPayment(id: p.id, amount: p.amount, reference: p.reference, paid: true) : KitchenPayment(amount: p.amount));
  }

  @override
  Future<Uint8List> paymentProof(String path) async => (await rootBundle.load('assets/food/papad_thali.jpg')).buffer.asUint8List();
  ({String? id, String? name}) _upi = (id: 'ammas.kitchen@okaxis', name: "Amma's Spice Kitchen");
  @override
  Future<({String? id, String? name})> upi() async => _upi;
  @override
  Future<void> saveUpi(String? id, String? name) async => _upi = (id: id, name: name);

  @override
  Future<void> accept(KitchenOrder o) async {
    if (!o.canAccept) _no('This order is not paid yet. Check the UPI payment first.');
    _orders.removeWhere((x) => x.id == o.id);
    for (final (i, m) in o.meals.indexed) {
      _meals.add(StaffMeal(id: m.id, orderId: o.id, userId: o.customer, date: m.date, slot: m.slot, stage: i == 0 ? MealStage.accepted : MealStage.scheduled, customer: o.customer, customerPhone: o.phone, address: o.address, dish: o.dish, plan: o.plan, qty: o.qty, kitchen: _kitchen.name));
    }
  }

  @override
  Future<void> reject(KitchenOrder o, String reason) async => _orders.removeWhere((x) => x.id == o.id);
  @override
  Future<void> move(StaffMeal m, MealStage to) async => _set(m.id, (x) => x.copyWith(stage: to, deliveredAt: to == MealStage.delivered ? indiaNow() : null));
  @override
  Future<void> cancelMeal(StaffMeal m, String reason) async => _set(m.id, (x) => x.copyWith(stage: MealStage.cancelled));
  @override
  Future<void> assign(String orderId, String? riderId) async {
    for (final m in _meals.where((m) => m.orderId == orderId && m.stage.isOpen).toList()) {
      _set(m.id, (x) => x.copyWith(riderId: riderId, noRider: riderId == null));
    }
  }

  @override
  Future<void> saveBoxes({required DateTime date, required bool evening, required String riderId, required int given, required int back}) async {
    final i = _handovers.indexWhere((h) => h.date == date && h.evening == evening && h.riderId == riderId);
    final old = i < 0 ? null : _handovers[i];
    final next = Handover(id: old?.id ?? 'h${_handovers.length}', date: date, evening: evening, kitchenId: 'k1', riderId: riderId, riderName: _riders.firstWhere((r) => r.id == riderId).name, given: given, back: back, status: boxStatus(old, given, back));
    i < 0 ? _handovers.insert(0, next) : _handovers[i] = next;
  }

  @override
  Future<void> saveKitchen({required String name, required String contact, required String phone, required String about, required String cuisine}) async =>
      _kitchen = KitchenProfile(id: _kitchen.id, profileId: _kitchen.profileId, name: name, contact: contact, phone: phone, about: about, cuisine: cuisine, area: _kitchen.area);
  @override
  Future<List<KitchenMeal>> meals() async => _onSale;
  @override
  Future<void> saveMeal(KitchenMeal d) async => _onSale = [for (final x in _onSale) x.id == d.id ? d : x];
  @override
  Future<List<KitchenPhoto>> photos() async => List.of(_photos);
  @override
  Future<void> addPhoto(Uint8List bytes, String type) async => _photos.add(KitchenPhoto('p${_photos.length + 1}', const ImageRef.asset('assets/food/dosa.jpg'), false));
  @override
  Future<void> removePhoto(KitchenPhoto p) async => _photos.removeWhere((x) => x.id == p.id);
  @override
  Future<List<SlotHours>> hours() async => _hours;
  @override
  Future<void> saveHours(List<SlotHours> h) async => _hours = h;

  static Never _no(String why) => throw ApiException(why, kind: ApiFailure.rejected, code: 'REFUSED');

  /// The checks the database makes on every person.
  void _checkPerson(String? id, String name, String phone) {
    final d = mobileDigits(phone);
    if (Check.name(name) != null) _no('Enter the full name, using letters only.');
    if (d == null) _no('Enter a valid 10-digit mobile number.');
    if ([for (final c in _customers) (c.id, c.phone), for (final r in _riders) (r.id, r.phone)].any((x) => x.$1 != id && mobileDigits(x.$2) == d)) _no('This mobile number already has a TIFBOX account.');
  }

  @override
  Future<List<KitchenCustomer>> customers() async => List.of(_customers)..sort((a, b) => a.name.compareTo(b.name));
  @override
  Future<void> addCustomer({required String name, required String phone, String? address, String? pincode}) async {
    await _wait();
    _checkPerson(null, name, phone);
    _customers.add(KitchenCustomer(id: 'c${_customers.length + 1}', name: tidy(name), phone: mobileDigits(phone), added: true));
  }

  @override
  Future<void> updateCustomer(String id, {required String name, required String phone}) async {
    await _wait();
    _checkPerson(id, name, phone);
    final i = _customers.indexWhere((c) => c.id == id);
    _customers[i] = _customers[i].copyWith(name: tidy(name), phone: mobileDigits(phone));
  }

  @override
  Future<void> saveRider({String? id, required String name, required String phone, required String vehicle, String? licence}) async {
    await _wait();
    _checkPerson(id, name, phone);
    final i = _riders.indexWhere((r) => r.id == id);
    final r = Rider(id: id ?? 'r${_riders.length + 1}', name: tidy(name), phone: mobileDigits(phone), ours: true, mine: true, vehicle: vehicle, licence: licence, active: i < 0 || _riders[i].active);
    i < 0 ? _riders.add(r) : _riders[i] = r;
  }

  @override
  Future<int> setRiderActive(String id, bool active) async {
    await _wait();
    final i = _riders.indexWhere((r) => r.id == id), r = _riders[i];
    if (r.onDuty) _no('This rider is on duty. Ask them to end duty and hand in the cash first.');
    _riders[i] = Rider(id: r.id, name: r.name, phone: r.phone, ours: r.ours, mine: r.mine, vehicle: r.vehicle, licence: r.licence, active: active);
    final open = _meals.where((m) => !active && m.riderId == id && m.stage.isOpen).toList();
    for (final m in open) {
      _set(m.id, (x) => x.copyWith(noRider: true));
    }
    return open.length;
  }

  /// Meals a pause has moved, with the day each came from.
  final _moved = <String, List<StaffMeal>>{};

  @override
  Future<HoldResult> placeHold({required String id, required DateTime from, required DateTime until, required Set<MealSlot> slots, List<String>? plans, required String reason}) async {
    await _wait();
    if (_holds.any((h) => h.id == id)) return (meals: 0, customers: 0);
    if (from.isBefore(_t)) _no('Choose today or a later day.');
    if (until.difference(from).inDays > 30) _no('A hold can last 31 days at most.');
    if (plans == null) {
      final clash = _holds.where((h) => !h.over && h.everyone && h.slots.intersection(slots).isNotEmpty && !h.from.isAfter(until) && !h.until.isBefore(from)).firstOrNull;
      if (clash != null) _no('All meals are already on hold for ${clash.days}. Choose other days.');
    }
    final who = [for (final c in _customers) if (c.running.any((p) => plans?.contains(p.id) ?? true)) c];
    if (who.isEmpty && plans != null) _no('There is nothing to hold for these customers on those days.');
    final days = (until.difference(from).inHours / 24).round() + 1;
    for (final c in who) {
      _customers[_customers.indexOf(c)] = c.copyWith(plans: [
        for (final p in c.plans)
          if (p.running && (plans?.contains(p.id) ?? true)) p.copyWith(ends: DateTime(p.ends.year, p.ends.month, p.ends.day + days), addedDays: p.addedDays + days, holdFrom: from, holdUntil: until) else p,
      ]);
    }
    final names = {for (final c in who) c.name};
    final hit = _moved[id] = [
      for (final m in _meals)
        if (!m.date.isBefore(from) && !m.date.isAfter(until) && slots.contains(m.slot) && (m.stage == MealStage.scheduled || m.stage == MealStage.accepted) && (plans == null || names.contains(m.customer))) m,
    ];
    _meals.removeWhere((m) => hit.any((h) => h.id == m.id));
    _holds.insert(0, KitchenHold(id: id, from: from, until: until, planned: until, slots: {...slots}, everyone: plans == null, reason: tidy(reason), placed: indiaNow(), by: _kitchen.contact, meals: hit.length, customers: names.toList()));
    return (meals: hit.length, customers: names.length);
  }

  @override
  Future<HoldResult> resumeHold(String id, DateTime from) async {
    await _wait();
    final i = _holds.indexWhere((h) => h.id == id), h = _holds[i];
    if (h.resumedAt != null) _no('This hold was already ended.');
    final back = _moved[id]?.where((m) => !m.date.isBefore(from)).toList() ?? [];
    _meals.addAll(back);
    final days = (h.until.difference(from).inHours / 24).round() + 1;
    for (final (n, c) in _customers.indexed.toList()) {
      _customers[n] = c.copyWith(plans: [
        for (final p in c.plans)
          if (p.holdFrom == h.from && h.customers.contains(c.name)) p.copyWith(ends: DateTime(p.ends.year, p.ends.month, p.ends.day - days), addedDays: p.addedDays - days, holdUntil: DateTime(from.year, from.month, from.day - 1), noHold: !from.isAfter(h.from)) else p,
      ]);
    }
    _holds[i] = KitchenHold(id: h.id, from: h.from, until: DateTime(from.year, from.month, from.day - 1), planned: h.planned, slots: h.slots, everyone: h.everyone, reason: h.reason, placed: h.placed, by: h.by, meals: h.meals, customers: h.customers, resumedAt: indiaNow(), resumedBy: _kitchen.contact);
    return (meals: back.length, customers: h.customers.length);
  }

  @override
  Future<Earnings> earnings(DateTime from, DateTime to) async => Earnings(orders: 6, share: 4871, unpriced: 0, delivered: 23, received: 1099, payouts: [Payout(2400, _day(-3), reference: 'UTR-DEMO-1', note: 'Last week')]);
}

/// The next status of a box count. A changed number of boxes given has to be
/// confirmed by the rider again.
String boxStatus(Handover? old, int given, int back) => given > 0 && back >= given
    ? 'closed'
    : old == null || old.given != given
        ? 'open'
        : old.back != back || old.closed
            ? 'return_pending'
            : old.status;
