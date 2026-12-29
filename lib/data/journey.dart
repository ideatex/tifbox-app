import 'dart:convert';
import 'dart:math';

import 'models.dart';

/// The steps between signing in and a confirmed order, in order.
enum JourneyStep {
  location('Location'),
  kitchen('Kitchen'),
  category('Meal'),
  plan('Plan'),
  payment('Payment');

  const JourneyStep(this.label);
  final String label;
}

/// A thali type one kitchen offers. Comes from the kitchen's own meals.
class MealCategory {
  const MealCategory({required this.type, this.title, this.description, this.includes, this.image, this.veg = true, this.kcal, required this.slots, required this.planCount, this.fromPerMeal});

  /// A meal tapped on a kitchen page or in search. Its plans are not counted
  /// yet: the plan step asks the server whether it is still on sale.
  MealCategory.of(Kitchen k, Meal m)
      : this(type: m.type, title: m.name, description: m.description.isEmpty ? null : m.description, image: m.image, veg: m.veg, kcal: m.kcal, slots: k.slots, planCount: 1);
  final ThaliType type;
  final String? title;
  final String? description;
  final String? includes;
  final ImageRef? image;
  final bool veg;
  final int? kcal;
  final Set<MealSlot> slots;

  /// Active plans for this type at the customer's address; none means it
  /// cannot be ordered right now.
  final int planCount;
  final int? fromPerMeal;

  String get name => title ?? type.label;
  bool get available => planCount > 0;
}

enum PlanKind { trial, weekly, monthly }

/// A plan with the exact price the server will charge for this kitchen, meal
/// type and address.
class PlanQuote {
  const PlanQuote({required this.id, required this.kind, required this.mealsPerDay, required this.meals, required this.validityDays, required this.price, this.description});
  final String id;
  final PlanKind kind;
  final int mealsPerDay;
  final int meals;
  final int validityDays;
  final num price;
  final String? description;

  String get title => switch (kind) {
        PlanKind.trial => 'Trial Plan',
        PlanKind.weekly => 'Weekly ${mealsPerDay == 2 ? 'Two' : 'One'} Time',
        PlanKind.monthly => 'Monthly ${mealsPerDay == 2 ? 'Two' : 'One'} Time',
      };
  int get perMeal => (price / meals).ceil();
  int get deliveryDays => (meals / mealsPerDay).ceil();
  String get mealsLabel => '$meals ${meals == 1 ? 'meal' : 'meals'}';
  String get validity => '$validityDays ${validityDays == 1 ? 'day' : 'days'}';
  String get frequency => mealsPerDay == 2 ? '2 meals a day' : '1 meal a day';

  /// What the customer gets, stated from the plan's own numbers.
  List<String> get points => [
        if (kind == PlanKind.trial) 'One meal, no commitment' else '$mealsLabel over $deliveryDays delivery days',
        mealsPerDay == 2 ? 'Lunch and dinner every day' : 'Pick one slot',
        'Free delivery',
        if (kind != PlanKind.trial) 'Hold meals when you are away',
      ];
}

/// Days on which a kitchen does not cook. Both ends count.
class KitchenBreak {
  const KitchenBreak(this.from, this.until, this.slots);
  final DateTime from;
  final DateTime until;
  final Set<MealSlot> slots;
  bool covers(DateTime day, MealSlot slot) => !day.isBefore(from) && !day.isAfter(until) && slots.contains(slot);

  String get label => from == until ? monthDay(from) : '${monthDay(from)} to ${monthDay(until)}';
}

/// How the customer pays for an order.
enum PayBy { cash, upi }

/// What one kitchen adds to the rules: its own cut-offs, the weekdays on which
/// it delivers, its closed days, and what time it is for the server.
class KitchenRules {
  const KitchenRules({this.cutoffs = const {}, this.weekdays = const {}, this.breaks = const [], this.clock = Duration.zero, this.upi = false});

  /// This kitchen takes UPI payments, and TIFBOX has them switched on.
  final bool upi;

  /// Minutes after midnight, Indian time.
  final Map<MealSlot, int> cutoffs;

  /// 1 is Monday. A slot that is not listed is delivered every day.
  final Map<MealSlot, Set<int>> weekdays;
  final List<KitchenBreak> breaks;

  /// How far this phone's clock is behind the server's.
  final Duration clock;
}

/// Whether a meal can be ordered for a day, and if not, why.
enum DayState { open, past, cutoff, weekday, closed, tooFar }

/// Ordering rules set by the TIFBOX admin, and what the kitchen adds to them.
class BookingRules {
  const BookingRules({this.morningCutoff = 9 * 60, this.eveningCutoff = 17 * 60, this.maxHoldDays = 2, this.codEnabled = true, this.paused = false, this.kitchen = const KitchenRules(), this.other});

  final KitchenRules kitchen;

  /// The rules of the second kitchen, for the one delivery it cooks.
  final (MealSlot, BookingRules)? other;

  /// One UPI payment goes to one kitchen, so it is not offered for two.
  List<PayBy> ways({required bool twoKitchens}) => [if (codEnabled) PayBy.cash, if (kitchen.upi && !twoKitchens) PayBy.upi];

  List<KitchenBreak> get breaks => kitchen.breaks;
  BookingRules of(KitchenRules k) => BookingRules(morningCutoff: morningCutoff, eveningCutoff: eveningCutoff, maxHoldDays: maxHoldDays, codEnabled: codEnabled, paused: paused, kitchen: k);
  BookingRules withOther(MealSlot slot, BookingRules r) => BookingRules(morningCutoff: morningCutoff, eveningCutoff: eveningCutoff, maxHoldDays: maxHoldDays, codEnabled: codEnabled, paused: paused, kitchen: kitchen, other: (slot, r));

  /// The time in India as the server sees it.
  DateTime get now => indiaNow(kitchen.clock);

  /// Orders are taken this many days ahead.
  static const daysAhead = 60;

  /// Minutes after midnight, Indian time.
  final int morningCutoff;
  final int eveningCutoff;
  final int maxHoldDays;
  final bool codEnabled;
  final bool paused;

  int cutoffFor(MealSlot slot) => other?.$1 == slot ? other!.$2.cutoffFor(slot) : kitchen.cutoffs[slot] ?? (slot == MealSlot.dinner ? eveningCutoff : morningCutoff);
  Set<int>? weekdaysFor(MealSlot slot) => other?.$1 == slot ? other!.$2.weekdaysFor(slot) : kitchen.weekdays[slot];

  /// Whether [slot] can still be ordered for [day], at Indian time [now].
  DayState check(MealSlot slot, DateTime day, DateTime now) {
    if (other case (final s, final r) when s == slot) return r.check(slot, day, now);
    final d = dateOnly(day), t = dateOnly(now);
    if (d.isBefore(t)) return DayState.past;
    if (d.isAfter(DateTime(t.year, t.month, t.day + daysAhead))) return DayState.tooFar;
    if (weekdaysFor(slot)?.contains(d.weekday) == false) return DayState.weekday;
    if (breaks.any((b) => b.covers(d, slot))) return DayState.closed;
    if (d == t && now.hour * 60 + now.minute >= cutoffFor(slot)) return DayState.cutoff;
    return DayState.open;
  }

  bool isOpen(MealSlot slot, DateTime day, DateTime now) => check(slot, day, now) == DayState.open;

  /// The days from [from] on which every one of [slots] can be ordered.
  Iterable<DateTime> openDays(Set<MealSlot> slots, {DateTime? from}) sync* {
    final n = now, t = dateOnly(from ?? n);
    for (var i = 0; i <= daysAhead; i++) {
      final d = DateTime(t.year, t.month, t.day + i);
      if (slots.isNotEmpty && slots.every((s) => isOpen(s, d, n))) yield d;
    }
  }

  DateTime? nextDay(Set<MealSlot> slots) => openDays(slots).firstOrNull;

  static int minutes(String? hhmm, int fallback) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(hhmm ?? '');
    return m == null ? fallback : int.parse(m[1]!) * 60 + int.parse(m[2]!);
  }
}

/// The current time in India, whatever the phone's time zone is.
DateTime indiaNow([Duration correction = Duration.zero]) {
  final u = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30) + correction);
  return DateTime(u.year, u.month, u.day, u.hour, u.minute);
}

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
String isoDate(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
String monthDay(DateTime d) => '${_months[d.month - 1]} ${d.day}';
String weekday(DateTime d) => _days[d.weekday - 1];

/// "Today", "Tomorrow" or "Mon, Dec 28".
String friendlyDate(DateTime d, {DateTime? now}) {
  final n = dateOnly(d).difference(dateOnly(now ?? indiaNow())).inHours;
  return switch ((n / 24).round()) { 0 => 'Today', 1 => 'Tomorrow', -1 => 'Yesterday', _ => '${weekday(d)}, ${monthDay(d)}' };
}

/// The delivery of a two-meal plan that goes to a second address, and the
/// kitchen that cooks it. That can be the first kitchen or another one.
class OtherDelivery {
  const OtherDelivery({required this.slot, required this.address, required this.kitchen});
  final MealSlot slot;
  final Address address;
  final Kitchen kitchen;

  Map<String, Object?> toJson() => {'slot': slot.name, 'address': address.id, 'kitchen': kitchen.id};
}

/// A kitchen that really delivers one meal of a plan to an address.
class DeliveryKitchen {
  const DeliveryKitchen({required this.kitchen, this.meal, this.types = const [], this.next, this.onStart = true});

  /// With its distance from that address.
  final Kitchen kitchen;

  /// Its name for the meal that was chosen.
  final String? meal;
  final List<ThaliType> types;

  /// The first day it can deliver, and whether the chosen start date works.
  final DateTime? next;
  final bool onStart;
}

/// A date the customer had chosen that is not possible any more.
typedef MissedDay = ({DateTime day, MealSlot slot, DayState why});

/// Everything the customer has chosen so far. These are only choices: nothing
/// is an order until [AppState.placeJourney] succeeds. The delivery address
/// lives in `AppState.deliveryAddress`, which the rest of the app shares.
class Journey {
  JourneyStep step = JourneyStep.location;
  Kitchen? kitchen;
  MealCategory? category;
  PlanQuote? plan;
  final Set<MealSlot> slots = {};
  DateTime? start;

  /// Set when one of the two daily meals goes to a second address.
  OtherDelivery? other;

  /// The chosen date closed in the meantime. The plan step tells the customer
  /// and asks for another one; nothing is ever moved by itself.
  MissedDay? missed;

  Kitchen kitchenFor(MealSlot s) => other?.slot == s ? other!.kitchen : kitchen!;
  bool get twoKitchens => other != null && other!.kitchen.id != kitchen?.id;

  /// A checked offer code and what it takes off [plan]. The server works both
  /// out again when the order is placed.
  ({String code, num off})? coupon;
  bool useWallet = false;
  PayBy payBy = PayBy.cash;

  num get payable => (plan?.price ?? 0) - (coupon?.off ?? 0);

  /// Sent with the order and saved before the first attempt. Every retry uses
  /// the same id, so the server can never create the order twice.
  String? requestId;

  /// A request whose answer never arrived, made before the customer changed
  /// something. It is looked up before a new order is sent.
  String? uncertainId;

  bool get slotsChosen => plan != null && slots.length == plan!.mealsPerDay;
  bool get scheduled => slotsChosen && start != null;
  bool get started => kitchen != null || uncertainId != null || requestId != null;

  void clear() {
    step = JourneyStep.location;
    kitchen = null;
    category = null;
    plan = null;
    slots.clear();
    start = null;
    other = null;
    missed = null;
    coupon = null;
    useWallet = false;
    payBy = PayBy.cash;
    requestId = null;
    uncertainId = null;
  }

  Map<String, Object?> toJson() => {
        'step': step.name,
        'kitchen': kitchen?.id,
        'category': category?.type.name,
        'plan': plan?.id,
        'slots': [for (final s in slots) s.name],
        'start': start == null ? null : isoDate(start!),
        'other': other?.toJson(),
        'requestId': requestId,
        'uncertainId': uncertainId,
      };
}

/// What was saved on the phone, before it is checked against live data.
class SavedJourney {
  SavedJourney._(this._j);
  final Map<String, dynamic> _j;

  static SavedJourney? parse(String? raw) {
    if (raw == null) return null;
    try {
      return SavedJourney._(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  JourneyStep get step => JourneyStep.values.asNameMap()[_j['step']] ?? JourneyStep.location;
  String? get kitchenId => _j['kitchen'] as String?;
  ThaliType? get category => ThaliType.values.asNameMap()[_j['category']];
  String? get planId => _j['plan'] as String?;
  Set<MealSlot> get slots => {for (final s in MealSlot.offered) if ((_j['slots'] as List? ?? const []).contains(s.name)) s};
  DateTime? get start => DateTime.tryParse(_j['start'] as String? ?? '');
  ({MealSlot slot, String address, String kitchen})? get other => switch (_j['other']) {
        {'slot': final String s, 'address': final String a, 'kitchen': final String k} when MealSlot.values.asNameMap()[s] != null => (slot: MealSlot.values.byName(s), address: a, kitchen: k),
        _ => null,
      };
  String? get requestId => _j['requestId'] as String?;
  String? get uncertainId => _j['uncertainId'] as String?;
  String? get addressId => _j['address'] as String?;
  double? get radiusKm => (_j['radius'] as num?)?.toDouble();
}

/// A confirmed order, as the server recorded it.
class PlacedOrder {
  const PlacedOrder({required this.id, required this.total, this.earlier = false});
  final String id;
  final num total;

  /// True when this is a previous attempt that had gone through after all.
  final bool earlier;
  String get ref => orderRef(id);
}

/// Where a UPI payment stands.
enum UpiState { waiting, checking, refused, paid, late, ended }

/// The UPI payment of one order, as the server sees it.
class UpiPayment {
  const UpiPayment({required this.state, required this.amount, this.upiId, required this.payee, required this.note, this.until, this.reference, this.reason, this.cash = false});
  final UpiState state;
  final num amount;

  /// The kitchen's own UPI ID. Null when the kitchen removed it.
  final String? upiId;
  final String payee;
  final String note;

  /// The payment has to reach the kitchen before this time in India.
  final DateTime? until;
  final String? reference;

  /// Why the kitchen could not find the payment.
  final String? reason;

  /// Cash on delivery is possible instead.
  final bool cash;

  bool get canSend => state == UpiState.waiting || state == UpiState.refused;

  /// Opens a UPI app with everything filled in.
  Uri? get link => upiId == null ? null : Uri.parse('upi://pay?${[for (final e in {'pa': upiId!, 'pn': payee, 'am': amount.toStringAsFixed(2), 'cu': 'INR', 'tn': note}.entries) '${e.key}=${Uri.encodeComponent(e.value).replaceAll('%40', '@')}'].join('&')}');
}

/// The short reference the TIFBOX team also sees for an order.
String orderRef(String id) => (id.length > 8 ? id.substring(0, 8) : id).toUpperCase();

/// Random (version 4) UUID.
String newRequestId() {
  final r = Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}
