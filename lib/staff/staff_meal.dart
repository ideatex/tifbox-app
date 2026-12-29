// What the rider and kitchen apps share about one meal, and how a database
// row becomes one.
import '../core/widgets/badges.dart' show Tone;
import '../data/journey.dart';
import '../data/live_api.dart';
import '../data/models.dart';

/// The steps of one meal. The database holds several spellings of each, from
/// different versions of the website; [MealStage.from] knows them all.
enum MealStage {
  scheduled('Not started', Tone.neutral, 'scheduled'),
  accepted('Accepted', Tone.neutral, 'ACCEPTED'),
  cooking('Cooking', Tone.warning, 'PREPARING'),
  packed('Packed', Tone.info, 'READY_FOR_DISPATCH'),
  onTheWay('On the way', Tone.brand, 'OUT_FOR_DELIVERY'),
  delivered('Delivered', Tone.success, 'DELIVERED'),
  boxBack('Box returned', Tone.success, 'RETURNED'),
  held('On hold', Tone.neutral, 'held'),
  cancelled('Cancelled', Tone.error, 'CANCELLED');

  const MealStage(this.label, this.tone, this.code);
  final String label;
  final Tone tone;

  /// What `panel_set_meal_status` calls this step.
  final String code;

  static MealStage from(String? status) => switch ((status ?? '').toLowerCase()) {
        'accepted' => accepted,
        'preparing' => cooking,
        'prepared' || 'ready_to_deliver' || 'ready_for_dispatch' => packed,
        'picked_up' || 'out_for_delivery' => onTheWay,
        'delivered' => delivered,
        'returned' || 'box_collected' || 'box_returned' || 'completed' => boxBack,
        'held' => held,
        'cancelled' || 'refunded' || 'rejected' => cancelled,
        _ => scheduled,
      };

  /// Still has to reach the customer.
  bool get isOpen => index < delivered.index;
  bool get isDone => this == delivered || this == boxBack;
}

class StaffMeal {
  const StaffMeal({
    required this.id,
    required this.orderId,
    required this.userId,
    required this.date,
    required this.slot,
    required this.stage,
    required this.customer,
    this.customerPhone,
    this.address = '',
    this.lat,
    this.lng,
    this.dish = 'Tiffin',
    this.plan = '',
    this.qty = 1,
    this.due = 0,
    this.riderId,
    this.kitchen = 'Kitchen',
    this.kitchenPhone,
    this.kitchenAddress = '',
    this.kitchenId,
    this.kitchenLat,
    this.kitchenLng,
    this.window,
    this.orderAccepted = true,
    this.deliveredAt,
  });

  final String id;
  final String orderId;
  final String userId;
  final DateTime date;
  final MealSlot slot;
  final MealStage stage;
  final String customer;
  final String? customerPhone;
  final String address;
  final double? lat;
  final double? lng;
  final String dish;
  final String plan;
  final int qty;

  /// Cash still to collect from this customer, in rupees.
  final num due;
  final String? riderId;
  final String kitchen;
  final String? kitchenPhone;
  final String kitchenAddress;
  final String? kitchenId;
  final double? kitchenLat;
  final double? kitchenLng;

  /// The kitchen's own delivery hours for this slot.
  final String? window;

  /// False while the kitchen has not answered the order yet.
  final bool orderAccepted;
  final DateTime? deliveredAt;

  String get ref => '#${orderRef(orderId)}';
  String get title => qty > 1 ? '$dish × $qty' : dish;
  String get when => '${slot.label} · ${window ?? slot.window}';

  double? get km => lat == null || lng == null || kitchenLat == null || kitchenLng == null ? null : LiveApi.distanceKm(kitchenLat!, kitchenLng!, lat!, lng!);

  /// What to search for in the phone's map app. A pin is exact, so it wins.
  String get mapQuery => lat != null && lng != null ? '$lat,$lng' : address;
  String get kitchenMapQuery => kitchenLat != null && kitchenLng != null ? '$kitchenLat,$kitchenLng' : '$kitchen $kitchenAddress';

  StaffMeal copyWith({MealStage? stage, num? due, DateTime? deliveredAt, bool? orderAccepted, String? riderId, bool noRider = false}) => StaffMeal(
        id: id, orderId: orderId, userId: userId, date: date, slot: slot, stage: stage ?? this.stage, customer: customer, customerPhone: customerPhone, address: address, lat: lat, lng: lng, //
        dish: dish, plan: plan, qty: qty, due: due ?? this.due, riderId: noRider ? null : riderId ?? this.riderId, kitchen: kitchen, kitchenPhone: kitchenPhone, kitchenAddress: kitchenAddress,
        kitchenId: kitchenId, kitchenLat: kitchenLat, kitchenLng: kitchenLng, window: window, orderAccepted: orderAccepted ?? this.orderAccepted, deliveredAt: deliveredAt ?? this.deliveredAt,
      );

  /// Columns for `meals_ledger`. Row Level Security limits the rows to the
  /// meals this rider or kitchen works on.
  static const columns = 'id,order_id,user_id,delivery_date,slot,status,delivery_partner_id,pending_amount,delivered_at,'
      'customer:people!user_id(full_name,phone),'
      'address:addresses!address_id(details,landmark,locality,city,pincode,latitude,longitude),'
      'vendor:vendors!vendor_id(id,name,kitchen_name,phone,vendor_slots(slot_name,start_time,end_time)),'
      'location:vendor_locations!vendor_location_id(address_line1,locality,city,geo_lat,geo_lng),'
      'order:orders!order_id(amount,quantity,payment_method,payment_status,accepted_at,meal_type,customer_address,customer_lat,customer_lng,plan:plans!plan_id(name),deliveries:order_deliveries(slot,accepted_at))';

  static StaffMeal fromRow(Map<String, dynamic> r) {
    final o = _map(r['order']), c = _map(r['customer']), a = _map(r['address']), v = _map(r['vendor']), l = _map(r['location']);
    final slot = LiveApi.slotFrom(r['slot'] as String?) ?? MealSlot.lunch;
    final stage = MealStage.from(r['status'] as String?);
    final hours = (v['vendor_slots'] as List? ?? const []).cast<Map<String, dynamic>>().where((s) => LiveApi.slotFrom(s['slot_name'] as String?) == slot && s['start_time'] != null && s['end_time'] != null).firstOrNull;
    // An order with two kitchens is answered by each of them for its own meals.
    final part = (o['deliveries'] as List? ?? const []).cast<Map<String, dynamic>>().where((d) => LiveApi.slotFrom(d['slot'] as String?) == slot).firstOrNull;
    final saved = Address(
      id: '', label: '', line: text(a['details']) ?? '', landmark: text(a['landmark']), locality: text(a['locality']), city: text(a['city']), pincode: text(a['pincode']), //
    ).full;
    return StaffMeal(
      id: r['id'] as String,
      orderId: r['order_id'] as String? ?? r['id'] as String,
      userId: r['user_id'] as String? ?? '',
      date: DateTime.parse(r['delivery_date'] as String),
      slot: slot,
      stage: stage,
      customer: text(c['full_name']) ?? 'Customer',
      customerPhone: text(c['phone']),
      address: saved.isNotEmpty ? saved : text(o['customer_address']) ?? '',
      lat: number(a['latitude'] ?? o['customer_lat'])?.toDouble(),
      lng: number(a['longitude'] ?? o['customer_lng'])?.toDouble(),
      dish: ThaliType.fromCode(o['meal_type'] as String?)?.label ?? 'Tiffin',
      plan: text(_map(o['plan'])['name']) ?? '',
      qty: number(o['quantity'])?.round() ?? 1,
      due: cashDue(r, o),
      riderId: r['delivery_partner_id'] as String?,
      kitchen: text(v['kitchen_name']) ?? text(v['name']) ?? 'Kitchen',
      kitchenPhone: text(v['phone']),
      kitchenId: v['id'] as String?,
      kitchenAddress: [text(l['address_line1']), text(l['locality']), text(l['city'])].nonNulls.join(', '),
      kitchenLat: number(l['geo_lat'])?.toDouble(),
      kitchenLng: number(l['geo_lng'])?.toDouble(),
      window: hours == null ? null : '${LiveApi.clockText(hours['start_time'] as String)} – ${LiveApi.clockText(hours['end_time'] as String)}',
      orderAccepted: o.isEmpty || (part ?? o)['accepted_at'] != null || (stage != MealStage.scheduled && stage != MealStage.cancelled && stage != MealStage.held),
      deliveredAt: india(r['delivered_at']),
    );
  }

  /// The rule the database uses in `submit_cash_collection`: a part payment
  /// leaves the rest on the open meals; before that a cash order owes it all.
  static num cashDue(Map<String, dynamic> meal, Map<String, dynamic> order) {
    final paid = order['payment_status'] as String?;
    if (paid == 'PAID' || paid == 'PAY_LATER') return 0;
    final left = number(meal['pending_amount']) ?? 0;
    if (left > 0) return left;
    return paid == 'PENDING' && (order['payment_method'] as String?)?.toLowerCase() == 'cod' ? number(order['amount']) ?? 0 : 0;
  }
}

/// A count of boxes a kitchen gave to a rider for one half of a day.
class Handover {
  const Handover({required this.id, required this.date, required this.evening, required this.kitchenId, required this.riderId, this.riderName, required this.given, required this.back, required this.status});
  final String id;
  final DateTime date;
  final bool evening;
  final String kitchenId;
  final String riderId;
  final String? riderName;
  final int given;
  final int back;

  /// open → received_confirmed → return_pending → closed
  final String status;

  bool get waitsForRider => status == 'open' && given > 0;
  bool get closed => status == 'closed';
  String get half => evening ? 'Dinner' : 'Lunch';

  Handover copyWith({int? given, int? back, String? status}) =>
      Handover(id: id, date: date, evening: evening, kitchenId: kitchenId, riderId: riderId, riderName: riderName, given: given ?? this.given, back: back ?? this.back, status: status ?? this.status);

  static Handover fromRow(Map<String, dynamic> r) => Handover(
        id: r['id'] as String,
        date: DateTime.parse(r['date'] as String),
        evening: r['slot'] == 'evening',
        kitchenId: r['vendor_id'] as String? ?? '',
        riderId: r['delivery_partner_id'] as String? ?? '',
        riderName: text(_map(r['rider'])['full_name']),
        given: number(r['received_count'])?.round() ?? 0,
        back: number(r['returned_count'])?.round() ?? 0,
        status: r['status'] as String? ?? 'open',
      );
}

Map<String, dynamic> _map(Object? v) => v is Map<String, dynamic> ? v : const {};
num? number(Object? v) => v is num ? v : num.tryParse('${v ?? ''}');
String? text(Object? v) {
  final s = v is String ? v.trim() : '';
  return s.isEmpty ? null : s;
}

/// A database time as the clock shows it in India.
DateTime? india(Object? v) {
  final t = DateTime.tryParse('${v ?? ''}')?.toUtc().add(const Duration(hours: 5, minutes: 30));
  return t == null ? null : DateTime(t.year, t.month, t.day, t.hour, t.minute, t.second);
}

/// The start of a day in India, as the database wants it.
String indiaMidnight(DateTime d) => '${isoDate(d)}T00:00:00+05:30';
String clock(DateTime t) => LiveApi.clockText('${t.hour}:${t.minute.toString().padLeft(2, '0')}');

