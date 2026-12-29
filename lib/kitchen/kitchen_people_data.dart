// Customers, riders and pauses, as the kitchen app sees them.
import '../data/journey.dart';
import '../data/models.dart';

/// One plan of a customer with this kitchen.
class CustomerPlan {
  const CustomerPlan({required this.id, required this.title, required this.meal, required this.total, required this.left, required this.ends, this.next, this.running = true, this.skipped = 0, this.addedDays = 0, this.holdFrom, this.holdUntil});
  final String id;
  final String title;
  final String meal;
  final int total;
  final int left;

  /// The last day of the plan, already with the days the kitchen was closed.
  final DateTime ends;
  final DateTime? next;
  final bool running;

  /// Meals to come that the customer has paused.
  final int skipped;

  /// Days added because the kitchen was closed.
  final int addedDays;
  final DateTime? holdFrom;
  final DateTime? holdUntil;
  bool get onHold => holdFrom != null && holdUntil != null;
  String get holdDays => KitchenBreak(holdFrom!, holdUntil!, const {}).label;

  CustomerPlan copyWith({DateTime? ends, int? addedDays, DateTime? holdFrom, DateTime? holdUntil, bool noHold = false}) => CustomerPlan(
        id: id, title: title, meal: meal, total: total, left: left, next: next, running: running, skipped: skipped, //
        ends: ends ?? this.ends, addedDays: addedDays ?? this.addedDays, holdFrom: noHold ? null : holdFrom ?? this.holdFrom, holdUntil: noHold ? null : holdUntil ?? this.holdUntil,
      );
}

class KitchenCustomer {
  const KitchenCustomer({required this.id, required this.name, this.phone, this.area, this.added = false, this.signedIn = false, this.plans = const []});
  final String id;
  final String name;
  final String? phone;
  final String? area;

  /// This kitchen made the account.
  final bool added;
  final bool signedIn;
  final List<CustomerPlan> plans;

  /// Until the customer signs in, the kitchen may correct what it typed.
  bool get canEdit => added && !signedIn;
  List<CustomerPlan> get running => plans.where((p) => p.running).toList();
  KitchenCustomer copyWith({String? name, String? phone, List<CustomerPlan>? plans}) => KitchenCustomer(id: id, name: name ?? this.name, phone: phone ?? this.phone, area: area, added: added, signedIn: signedIn, plans: plans ?? this.plans);
}

/// Days on which the kitchen does not deliver.
class KitchenHold {
  const KitchenHold({required this.id, required this.from, required this.until, required this.planned, required this.slots, required this.everyone, required this.reason, required this.placed, this.by, this.resumedAt, this.resumedBy, this.meals = 0, this.customers = const []});
  final String id;
  final DateTime from;

  /// The last day that counts, and the last day as first planned.
  final DateTime until;
  final DateTime planned;
  final Set<MealSlot> slots;

  /// For all customers, also those who order later.
  final bool everyone;
  final String reason;
  final DateTime placed;
  final String? by;
  final DateTime? resumedAt;
  final String? resumedBy;

  /// Meals it has moved.
  final int meals;
  final List<String> customers;

  bool get takenBack => until.isBefore(from);
  bool get over => takenBack || until.isBefore(dateOnly(indiaNow()));
  bool get now => !over && !from.isAfter(dateOnly(indiaNow()));
  String get days => KitchenBreak(from, takenBack ? planned : until, const {}).label;
  String get slotText => slots.length == 2 ? 'Lunch and dinner' : '${slots.first.label} only';

  /// The earliest day deliveries can start again: customers hear it the day
  /// before. Null when the hold is over by then.
  DateTime? get canResume {
    if (over || resumedAt != null) return null;
    final t = dateOnly(indiaNow()), tomorrow = DateTime(t.year, t.month, t.day + 1);
    final d = from.isAfter(tomorrow) ? from : tomorrow;
    return d.isAfter(until) ? null : d;
  }
}

/// What a hold or an early start did.
typedef HoldResult = ({int meals, int customers});
