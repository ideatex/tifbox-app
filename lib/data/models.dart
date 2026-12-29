import 'package:flutter/material.dart';

import '../core/icons.dart';

/// The one code demo sign-in accepts. The demo sends no SMS. Live sign-in never
/// reads this: Supabase checks the code there.
const demoOtp = '123456';

/// Offer code that works in demo builds.
const demoCoupon = 'DEMO50';

/// When a meal is delivered. TIFBOX kitchens serve lunch and dinner, the slots
/// in [offered]. [breakfast] stays only to show old records as what they were.
enum MealSlot {
  breakfast('Breakfast', 'B', TIcons.sunrise, '7:30–9:30 AM'),
  lunch('Lunch', 'L', TIcons.sun, '12:00–2:30 PM'),
  dinner('Dinner', 'D', TIcons.moon, '7:30–9:45 PM');

  /// What can be ordered. Choices, filters and timings list these.
  static const offered = [lunch, dinner];

  const MealSlot(this.label, this.short, this.icon, this.window);
  final String label;
  final String short;
  final IconData icon;
  final String window;
}

enum ThaliType {
  student('Student Thali', 'Value', TIcons.student),
  office('Office Thali', 'Bestseller', TIcons.briefcase),
  healthy('Healthy Thali', 'Low Oil', TIcons.leaf);

  const ThaliType(this.label, this.tag, this.icon);

  /// The value stored in Supabase (`meal_type` enum).
  String get code => name.toUpperCase();
  static ThaliType? fromCode(String? c) {
    final u = (c ?? '').toUpperCase();
    for (final t in values) {
      if (u.startsWith(t.code)) return t;
    }
    return null;
  }

  final String label;
  final String tag;
  final IconData icon;
}

enum Diet {
  pureVeg('Pure Veg'),
  both('Veg & Non-Veg'),
  nonVeg('Non-Veg');

  const Diet(this.label);
  final String label;
}

/// Where an image comes from. [art] picks a typical dish for a meal without
/// its own photo; [none] shows the TIFBOX tile for a kitchen without photos.
class ImageRef {
  const ImageRef.asset(this.path) : url = null, art = null;
  const ImageRef.network(this.url) : path = null, art = null;
  const ImageRef.art(this.art) : path = null, url = null;
  const ImageRef.none() : path = null, url = null, art = null;

  final String? path;
  final String? url;
  final int? art; // which stand-in dish
}

class Meal {
  const Meal({
    required this.id,
    required this.type,
    required this.name,
    required this.description,
    required this.price,
    required this.slots,
    required this.image,
    this.veg = true,
    this.kcal,
  });

  final String id;
  final ThaliType type;
  final String name;
  final String description;
  final int price;
  final Set<MealSlot> slots;
  final ImageRef image;
  final bool veg;
  final int? kcal;
}

class Review {
  const Review({required this.name, required this.rating, required this.context, required this.ago, required this.text, this.kitchen});
  final String name;
  final double rating;
  final String context; // "Office Thali · Weekly Two Time"
  final String ago;
  final String text;
  final String? kitchen;
}

class Kitchen {
  const Kitchen({
    required this.id,
    required this.name,
    required this.cuisine,
    required this.diet,
    required this.rating,
    required this.reviewCount,
    required this.distanceKm,
    required this.area,
    required this.about,
    required this.slots,
    required this.images,
    required this.meals,
    required this.startingPrice,
    this.offer,
    this.freeDelivery = false,
    this.verified = true,
    this.fssai = true,
    this.vendorName,
    this.available = true,
    this.lat,
    this.lng,
    this.phone = '+919876543210',
    this.timings = const {
      MealSlot.lunch: '12:00–2:30 PM',
      MealSlot.dinner: '7:30–9:45 PM',
    },
  });

  final String id;
  final String name;
  final String cuisine;
  final Diet diet;
  final double rating;
  final int reviewCount;
  final double distanceKm;
  final String area;
  final String about;
  final Set<MealSlot> slots;
  final List<ImageRef> images;
  final List<Meal> meals;
  final int startingPrice;
  final String? offer;
  final bool freeDelivery;
  final bool verified;
  final bool fssai;

  /// The person or business behind the kitchen, when it differs from [name].
  final String? vendorName;

  /// False when the kitchen takes no orders right now (no slot switched on).
  final bool available;

  /// Roughly where the kitchen is, for the map. These are people's homes, so
  /// the position is rounded to about 100 m.
  final double? lat;
  final double? lng;
  final String phone;
  final Map<MealSlot, String> timings;

  /// "Lunch & Dinner", "Lunch" or "Dinner".
  String get slotNames => MealSlot.offered.where(slots.contains).map((s) => s.label).join(' & ');
  String get slotShort => MealSlot.offered.where(slots.contains).map((s) => s.short).join(' · ');
  String get distance => '${distanceKm.toStringAsFixed(1)} km';
}

/// The eight delivery stages, shared by the customer and partner apps.
enum OrderStage {
  placed('Order Placed', TIcons.receipt),
  accepted('Vendor Accepted', TIcons.store),
  preparing('Preparing', TIcons.cooking),
  ready('Order Ready', TIcons.handover),
  handedOver('Handed Over', TIcons.handshake),
  pickedUp('Order Picked Up', TIcons.bike),
  delivered('Delivered', TIcons.home),
  returned('Tiffin Returned', TIcons.recycle);

  const OrderStage(this.label, this.icon);
  final String label;
  final IconData icon;
}

class OrderLine {
  const OrderLine({required this.slot, required this.meal, required this.qty, required this.time});
  final MealSlot slot;
  final Meal meal;
  final int qty;
  final String time; // "12:30 PM"
  int get total => meal.price * qty;
}

class SlotTracking {
  const SlotTracking({required this.slot, required this.stage, required this.times, required this.window, this.partner, this.eta});
  final MealSlot slot;
  final OrderStage stage; // current stage
  final Map<OrderStage, String> times; // done or estimated timestamps
  final String window;
  final String? partner;
  final String? eta;
}

/// Where one of the two daily meals goes and who cooks it.
class SlotDelivery {
  const SlotDelivery({required this.slot, this.kitchen, required this.address});
  final MealSlot slot;

  /// Null while TIFBOX looks for a kitchen.
  final Kitchen? kitchen;
  final Address address;
  String get kitchenName => kitchen?.name ?? 'Finding a kitchen';
}

/// Orders and plans whose lunch and dinner are kept apart.
mixin TwoDeliveries {
  Kitchen get kitchen;

  /// Empty when every meal comes from [kitchen] to one address.
  List<SlotDelivery> get deliveries;
  SlotDelivery? deliveryOf(MealSlot s) => deliveries.where((d) => d.slot == s).firstOrNull;
  bool get twoAddresses => deliveries.map((d) => d.address.full).toSet().length > 1;

  /// "Annapurna Rasoi", or both names when two kitchens cook.
  String get kitchenNames => deliveries.isEmpty ? kitchen.name : deliveries.map((d) => d.kitchenName).toSet().join(' & ');
}

enum OrderState { live, scheduled, completed, cancelled }

/// Cash on Delivery only: an order is paid once the delivery partner has
/// recorded the cash, never before.
/// [checking]: the customer sent a UPI payment and the kitchen looks for it.
enum PayState { due, checking, partial, paid }

class Order with TwoDeliveries {
  const Order({
    required this.id,
    required this.kitchen,
    required this.lines,
    required this.placedAt,
    required this.state,
    required this.total,
    required this.address,
    required this.tracking,
    this.discount = 0,
    this.walletUsed = 0,
    this.planTitle,
    this.dateLabel = 'Today',
    this.reference,
    this.pay = PayState.due,
    this.upi = false,
    this.rateMealId,
    this.deliveries = const [],
  });

  @override
  final List<SlotDelivery> deliveries;

  /// The delivered meal a rating is stored against.
  final String? rateMealId;

  /// Short reference shown to people. [id] is the database key.
  final String? reference;
  String get ref => reference ?? id;
  final PayState pay;

  /// Paid to the kitchen by UPI, not in cash at the door.
  final bool upi;
  bool get waitsForUpi => upi && pay == PayState.due && (state == OrderState.live || state == OrderState.scheduled);
  String get payLabel => total == 0 ? 'Wallet' : upi ? 'UPI' : 'COD';

  final String id;
  @override
  final Kitchen kitchen;
  final List<OrderLine> lines;
  final String placedAt;
  final OrderState state;
  final int total;
  final int discount;

  /// Wallet credit already taken off [total].
  final int walletUsed;
  final Address address;
  final List<SlotTracking> tracking;
  final String? planTitle;
  final String dateLabel;

  String get slotsLabel => lines.map((l) => l.slot.label).toSet().join(' & ');
  String get mealsLabel => lines.map((l) => l.meal.type.label).toSet().join(', ');
}

enum SubStatus { active, onHold, expired }

/// One delivery day of a plan.
class PlanDay {
  const PlanDay(this.date, {this.held = false});
  final DateTime date;
  final bool held;
}

class Subscription with TwoDeliveries {
  const Subscription({
    required this.id,
    required this.title,
    required this.kitchen,
    required this.meal,
    required this.used,
    required this.total,
    required this.validUntil,
    required this.status,
    required this.slots,
    this.resumesOn,
    this.address,
    this.upcoming,
    this.reference,
    this.kitchenBreak,
    this.deliveries = const [],
  });

  @override
  final List<SlotDelivery> deliveries;

  /// Days on which the kitchen itself pauses this plan. Those meals have moved
  /// to the end of it, so [validUntil] is already the new last day.
  final ({String days, String? reason, bool now, String kitchen})? kitchenBreak;

  final String? reference;
  String get ref => reference ?? id;

  /// Where this plan is delivered.
  final String? address;

  /// Next deliveries, soonest first; null when the source has no day detail.
  final List<PlanDay>? upcoming;
  bool get hasHold => status == SubStatus.onHold || (upcoming?.any((d) => d.held) ?? false);

  final String id;
  final String title;
  @override
  final Kitchen kitchen;
  final String meal;
  final int used;
  final int total;
  final String validUntil;
  final SubStatus status;
  final Map<MealSlot, String> slots;
  final String? resumesOn;

  int get left => total - used;
}

enum NotifKind { order, offer, tiffin, plan, payment, general }

class AppNotification {
  const AppNotification({required this.id, required this.kind, required this.title, required this.body, required this.ago, this.read = false, this.orderId});
  final String id;
  final NotifKind kind;
  final String title;
  final String body;
  final String ago;
  final bool read;
  final String? orderId;

  AppNotification get asRead => AppNotification(id: id, kind: kind, title: title, body: body, ago: ago, read: true, orderId: orderId);

  IconData get icon => switch (kind) {
        NotifKind.order => TIcons.bike,
        NotifKind.offer => TIcons.tag,
        NotifKind.tiffin => TIcons.checkCircle,
        NotifKind.plan => TIcons.tiffin,
        NotifKind.payment => TIcons.cash,
        NotifKind.general => TIcons.info,
      };
}

class Address {
  const Address({required this.id, required this.label, required this.line, this.phone = '', this.isDefault = false, this.landmark, this.locality, this.city, this.pincode, this.lat, this.lng});
  final String id;
  final String label;

  /// Flat, building and street, as the customer typed it.
  final String line;
  final String phone;
  final bool isDefault;
  final String? landmark;
  final String? locality;
  final String? city;
  final String? pincode;
  final double? lat;
  final double? lng;

  /// Kitchens can only be matched to an address with a known position.
  bool get hasPin => lat != null && lng != null;

  /// Everything a delivery partner needs, without repeating a part that the
  /// customer already typed into [line].
  String get full {
    final parts = [line.trim()];
    for (final p in [landmark, locality, city, pincode]) {
      final v = p?.trim() ?? '';
      if (v.isNotEmpty && !parts.join(', ').toLowerCase().contains(v.toLowerCase())) parts.add(v);
    }
    return parts.where((p) => p.isNotEmpty).join(', ');
  }

  Address copyWith({String? id, String? label, String? line, String? phone, bool? isDefault, String? landmark, String? locality, String? city, String? pincode, double? lat, double? lng}) => Address(
        id: id ?? this.id,
        label: label ?? this.label,
        line: line ?? this.line,
        phone: phone ?? this.phone,
        isDefault: isDefault ?? this.isDefault,
        landmark: landmark ?? this.landmark,
        locality: locality ?? this.locality,
        city: city ?? this.city,
        pincode: pincode ?? this.pincode,
        lat: lat ?? this.lat,
        lng: lng ?? this.lng,
      );

  IconData get icon => switch (label) {
        'Home' => TIcons.home,
        'Office' || 'Work' => TIcons.briefcase,
        _ => TIcons.mapPin,
      };
}
