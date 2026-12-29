// Data and actions of the rider (delivery partner) app.
import 'package:flutter/widgets.dart';

import '../core/errors.dart';
import '../core/tokens.dart' show rupees;
import '../data/journey.dart';
import '../data/models.dart';
import '../staff/staff_meal.dart';
import '../staff/staff_state.dart';

class DutySession {
  const DutySession({required this.id, required this.start, this.startKm, this.handedIn = 0, this.open = true});
  final String id;
  final DateTime start;
  final num? startKm;
  final num handedIn;
  final bool open;
}

class Cash {
  const Cash(this.amount, this.at, this.mealId);
  final num amount;
  final DateTime at;
  final String mealId;
}

/// One look at the database: two weeks back to tomorrow.
class PartnerData {
  const PartnerData({required this.name, this.phone, this.vehicle, this.areas = const [], this.onDuty = false, this.sessions = const [], this.meals = const [], this.cash = const [], this.handovers = const []});
  final String name;
  final String? phone;
  final String? vehicle;
  final List<String> areas;

  /// What the admin panel shows. An admin can change it too.
  final bool onDuty;
  final List<DutySession> sessions;
  final List<StaffMeal> meals;
  final List<Cash> cash;
  final List<Handover> handovers;
}

abstract class PartnerApi extends StaffApi<PartnerData> {
  Future<void> startDuty({num? km});
  Future<void> endDuty({num? km, required num expected, required num handedIn, String? reason});
  Future<void> pickUp(StaffMeal m);

  /// Records [cash] first, then the delivery. Refuses when the amount due is
  /// no longer the one on screen, so a repeated tap cannot record cash twice.
  Future<void> deliver(StaffMeal m, num cash);
  Future<void> fail(StaffMeal m, String reason);
  Future<void> boxBack(StaffMeal m);
  Future<void> confirmReceived(Handover h);
  Future<void> confirmReturned(Handover h, int count);
}

class PartnerState extends StaffState<PartnerData, PartnerApi> {
  /// Sample data unless a live [api] is given.
  factory PartnerState([PartnerApi? api]) {
    if (api != null) return PartnerState._(api);
    final demo = DemoPartnerApi();
    return PartnerState._(demo, demo.data);
  }
  PartnerState._(super.api, [PartnerData? d]) : super(initial: d);

  static DateTime get today => dateOnly(indiaNow());

  /// Newly assigned meals since the last refresh, for a message on screen.
  int newlyAssigned = 0;

  List<StaffMeal> get todays => data.meals.where((m) => m.date == today && m.stage != MealStage.held).toList();
  List<StaffMeal> get toPickUp => todays.where((m) => m.stage.index < MealStage.onTheWay.index).toList();
  List<StaffMeal> get onTheWay => data.meals.where((m) => m.stage == MealStage.onTheWay && !m.date.isAfter(today)).toList();
  List<StaffMeal> get done => todays.where((m) => m.stage.isDone).toList();
  List<StaffMeal> get failed => todays.where((m) => m.stage == MealStage.cancelled).toList();
  List<StaffMeal> get active => [...onTheWay, ...toPickUp];
  List<StaffMeal> get tomorrow => data.meals.where((m) => m.date.isAfter(today) && m.stage.isOpen).toList();

  /// Meals already handed out come first, then the ones the kitchen packed.
  StaffMeal? get next => onTheWay.firstOrNull ?? toPickUp.where((m) => m.stage == MealStage.packed).firstOrNull ?? toPickUp.firstOrNull;

  /// Meals whose empty box is still with the customer, newest first.
  List<StaffMeal> get boxesOut => data.meals.where((m) => m.stage == MealStage.delivered).toList().reversed.toList();

  /// Boxes to take back when delivering [m]: from that customer's earlier meals.
  List<StaffMeal> boxesToCollect(StaffMeal m) => boxesOut.where((b) => b.userId == m.userId && b.id != m.id).toList();

  /// Null when an admin has given the meal to someone else meanwhile.
  StaffMeal? byId(String id) => data.meals.where((m) => m.id == id).firstOrNull;

  DutySession? get duty => data.sessions.where((s) => s.open).firstOrNull;
  bool get onDuty => data.onDuty || duty != null;

  num cashOn(DateTime day) => data.cash.where((c) => dateOnly(c.at) == day).fold(0, (a, c) => a + c.amount);

  /// Cash collected since today began, or since a duty that started before
  /// midnight, less what was already handed in.
  num get cashInHand {
    final start = duty?.start;
    final from = start != null && start.isBefore(today) ? start : today;
    final got = data.cash.where((c) => !c.at.isBefore(from)).fold<num>(0, (a, c) => a + c.amount);
    final given = data.sessions.where((s) => !s.start.isBefore(from)).fold<num>(0, (a, s) => a + s.handedIn);
    return got > given ? got - given : 0;
  }

  /// The kitchen's name, from a meal this rider carries for it.
  String kitchenOf(Handover h) => data.meals.where((m) => m.kitchenId == h.kitchenId).firstOrNull?.kitchen ?? 'Kitchen';

  @override
  void arrived(PartnerData old, PartnerData next) {
    final known = {for (final m in old.meals) m.id};
    final fresh = next.meals.where((m) => !known.contains(m.id) && !m.date.isBefore(today) && m.stage.isOpen).length;
    if (fresh > 0) {
      newlyAssigned = fresh;
    }
  }
}

/// Sample data that behaves like the database, for demos and tests.
class DemoPartnerApi implements PartnerApi {
  DemoPartnerApi() : _meals = demoRiderMeals();

  final List<StaffMeal> _meals;
  final List<Cash> _cash = [];
  final List<DutySession> _sessions = [DutySession(id: 's1', start: PartnerState.today.add(const Duration(hours: 9)), startKm: 12040)];
  bool _onDuty = true;
  final List<Handover> _handovers = [
    Handover(id: 'h1', date: PartnerState.today, evening: false, kitchenId: 'k1', riderId: 'me', given: 3, back: 0, status: 'open'),
    Handover(id: 'h0', date: PartnerState.today.subtract(const Duration(days: 1)), evening: true, kitchenId: 'k1', riderId: 'me', given: 4, back: 1, status: 'return_pending'),
  ];

  PartnerData get data => PartnerData(
        name: 'Ramesh Kumar', phone: '+91 98000 11122', vehicle: 'Scooter', areas: const ['Malviya Nagar', 'Jagatpura'], onDuty: _onDuty, //
        sessions: List.of(_sessions), meals: List.of(_meals), cash: List.of(_cash), handovers: List.of(_handovers),
      );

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
  Future<PartnerData> load() async => data;

  @override
  Future<void> startDuty({num? km}) async {
    await _wait();
    _onDuty = true;
    _sessions.insert(0, DutySession(id: 's${_sessions.length + 1}', start: indiaNow(), startKm: km));
  }

  @override
  Future<void> endDuty({num? km, required num expected, required num handedIn, String? reason}) async {
    await _wait();
    _onDuty = false;
    final i = _sessions.indexWhere((s) => s.open);
    if (i >= 0) _sessions[i] = DutySession(id: _sessions[i].id, start: _sessions[i].start, startKm: _sessions[i].startKm, handedIn: handedIn, open: false);
  }

  @override
  Future<void> pickUp(StaffMeal m) async => _set(m.id, (x) => x.copyWith(stage: MealStage.onTheWay));

  @override
  Future<void> deliver(StaffMeal m, num cash) async {
    if (cash > 0) _cash.add(Cash(cash, indiaNow(), m.id));
    _set(m.id, (x) => x.copyWith(stage: MealStage.delivered, due: x.due - cash, deliveredAt: indiaNow()));
  }

  @override
  Future<void> fail(StaffMeal m, String reason) async => _set(m.id, (x) => x.copyWith(stage: MealStage.cancelled));
  @override
  Future<void> boxBack(StaffMeal m) async => _set(m.id, (x) => x.copyWith(stage: MealStage.boxBack));

  @override
  Future<void> confirmReceived(Handover h) async => _handovers[_handovers.indexWhere((x) => x.id == h.id)] = h.copyWith(status: 'received_confirmed');
  @override
  Future<void> confirmReturned(Handover h, int count) async => _handovers[_handovers.indexWhere((x) => x.id == h.id)] = h.copyWith(back: count, status: count >= h.given ? 'closed' : 'return_pending');
}

List<StaffMeal> demoRiderMeals() {
  final today = PartnerState.today;
  StaffMeal m(String id, String order, int day, MealSlot slot, MealStage stage, String who, String address, String dish, num due, {int qty = 1, double lat = 26.8530, double lng = 75.8050}) => StaffMeal(
        id: id, orderId: order, userId: who, date: today.add(Duration(days: day)), slot: slot, stage: stage, customer: who, customerPhone: '+919800001001', address: address, dish: dish, qty: qty, due: due, //
        riderId: 'me', kitchen: "Amma's Spice Kitchen", kitchenPhone: '+919800001002', kitchenAddress: 'JLN Marg, Malviya Nagar, Jaipur', kitchenId: 'k1', kitchenLat: 26.8570, kitchenLng: 75.8110, lat: lat, lng: lng,
        deliveredAt: stage.isDone ? today.add(Duration(days: day, hours: 13, minutes: 5)) : null,
      );
  return [
    m('p1', 'tfb-8401', -2, MealSlot.lunch, MealStage.boxBack, 'Sneha Rao', 'Flat 302, Prestige Tower, Mansarovar', 'Healthy Thali', 0),
    m('p2', 'tfb-8492', -1, MealSlot.lunch, MealStage.delivered, 'Aarav Sharma', '42 Gaurav Path, Sector 5, Malviya Nagar', 'Office Thali', 0),
    m('d1', 'tfb-8492', 0, MealSlot.lunch, MealStage.onTheWay, 'Aarav Sharma', '42 Gaurav Path, Sector 5, Malviya Nagar, near the park gate', 'Office Thali', 216),
    m('d2', 'tfb-8496', 0, MealSlot.lunch, MealStage.packed, 'Sneha Rao', 'Flat 302, Prestige Tower, Mansarovar', 'Healthy Thali', 298, qty: 2, lat: 26.8610, lng: 75.7690),
    m('d3', 'tfb-8501', 0, MealSlot.lunch, MealStage.cooking, 'Vikram Joshi', '18, 5th Cross, Jagatpura', 'Student Thali', 0, lat: 26.8230, lng: 75.8330),
    m('d4', 'tfb-8503', 0, MealSlot.dinner, MealStage.accepted, 'Aarav Sharma', '42 Gaurav Path, Sector 5, Malviya Nagar', 'Office Thali', 0),
    m('d5', 'tfb-8492', 1, MealSlot.lunch, MealStage.scheduled, 'Aarav Sharma', '42 Gaurav Path, Sector 5, Malviya Nagar', 'Office Thali', 0),
  ];
}

class PartnerScope extends InheritedNotifier<PartnerState> {
  const PartnerScope({super.key, required PartnerState state, required super.child}) : super(notifier: state);
  static PartnerState of(BuildContext c) => c.dependOnInheritedWidgetOfExactType<PartnerScope>()!.notifier!;
  static PartnerState read(BuildContext c) => c.getInheritedWidgetOfExactType<PartnerScope>()!.notifier!;
}

extension PartnerContext on BuildContext {
  PartnerState get partner => PartnerScope.of(this);
  PartnerState get partnerRead => PartnerScope.read(this);
}

/// "₹216 cash" or "Nothing to collect".
String dueText(StaffMeal m) => m.due > 0 ? '${rupees(m.due)} cash' : 'No cash';
