import 'package:flutter/material.dart';

enum MealSlot {
  breakfast('Breakfast', 'B', Icons.wb_twilight_rounded, '7:30–9:30 AM'),
  lunch('Lunch', 'L', Icons.wb_sunny_rounded, '12:00–2:30 PM'),
  dinner('Dinner', 'D', Icons.nights_stay_rounded, '7:30–9:45 PM');

  const MealSlot(this.label, this.short, this.icon, this.window);
  final String label;
  final String short;
  final IconData icon;
  final String window;
}

enum ThaliType {
  student('Student Thali', 'Value', Icons.school_rounded),
  office('Office Thali', 'Bestseller', Icons.work_rounded),
  healthy('Healthy Thali', 'Low Oil', Icons.eco_rounded);

  const ThaliType(this.label, this.tag, this.icon);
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

/// Where an image comes from. Kitchen photos arrive as URLs from the API; the
/// design falls back to a branded "food art" tile while loading or offline.
class ImageRef {
  const ImageRef.asset(this.path) : url = null, art = null;
  const ImageRef.network(this.url) : path = null, art = null;
  const ImageRef.art(this.art) : path = null, url = null;

  final String? path;
  final String? url;
  final int? art; // seed for the branded fallback art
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
    this.phone = '+919876543210',
    this.timings = const {
      MealSlot.breakfast: '7:30–9:30 AM',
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
  final String phone;
  final Map<MealSlot, String> timings;

  /// "Lunch & Dinner", or "All meals" when every slot is served.
  String get slotNames => slots.length == MealSlot.values.length ? 'All meals' : MealSlot.values.where(slots.contains).map((s) => s.label).join(' & ');
  String get slotShort => MealSlot.values.where(slots.contains).map((s) => s.short).join(' · ');
  String get distance => '${distanceKm.toStringAsFixed(1)} km';
}

enum PlanKind {
  single('Single Order', 'Just this order, delivered today', 1),
  trial('Trial Plan', 'Valid 3 days · 1 meal/day', 3),
  weekly('Weekly', '7 days validity', 7),
  halfMonthly('Half Monthly', '15 days validity', 15),
  monthly('Monthly', '30 days validity', 30);

  const PlanKind(this.label, this.subtitle, this.days);
  final String label;
  final String subtitle;
  final int days;
}

class PlanOption {
  const PlanOption({required this.kind, required this.timesPerDay, required this.price, this.saveTag});
  final PlanKind kind;
  final int timesPerDay; // One/Two/Three Time
  final int price;
  final String? saveTag;

  int get meals => kind == PlanKind.trial ? 3 : kind.days * timesPerDay;
  String get timesLabel => const ['One Time', 'Two Time', 'Three Time'][timesPerDay - 1];
  String get title => switch (kind) {
        PlanKind.single => 'Single Order',
        PlanKind.trial => '3-Day Starter Tiffin',
        _ => '${kind.label} $timesLabel Plan',
      };

  @override
  bool operator ==(Object other) => other is PlanOption && other.kind == kind && other.timesPerDay == timesPerDay;
  @override
  int get hashCode => Object.hash(kind, timesPerDay);
}

/// The eight delivery stages, shared by the customer and partner apps.
enum OrderStage {
  placed('Order Placed', Icons.receipt_long_rounded),
  accepted('Vendor Accepted', Icons.storefront_rounded),
  preparing('Preparing', Icons.soup_kitchen_rounded),
  ready('Order Ready', Icons.takeout_dining_rounded),
  handedOver('Handed Over', Icons.handshake_rounded),
  pickedUp('Order Picked Up', Icons.two_wheeler_rounded),
  delivered('Delivered', Icons.home_rounded),
  returned('Tiffin Returned', Icons.recycling_rounded);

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

enum OrderState { live, scheduled, completed, cancelled }

class Order {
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
    this.planTitle,
    this.dateLabel = 'Today',
  });

  final String id;
  final Kitchen kitchen;
  final List<OrderLine> lines;
  final String placedAt;
  final OrderState state;
  final int total;
  final int discount;
  final Address address;
  final List<SlotTracking> tracking;
  final String? planTitle;
  final String dateLabel;

  String get slotsLabel => lines.map((l) => l.slot.label).toSet().join(' & ');
  String get mealsLabel => lines.map((l) => l.meal.type.label).toSet().join(', ');
}

enum SubStatus { active, onHold, expired }

class Subscription {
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
  });
  final String id;
  final String title;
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

enum NotifKind { order, offer, tiffin, plan }

class AppNotification {
  const AppNotification({required this.id, required this.kind, required this.title, required this.body, required this.ago, this.read = false, this.orderId});
  final String id;
  final NotifKind kind;
  final String title;
  final String body;
  final String ago;
  final bool read;
  final String? orderId;

  IconData get icon => switch (kind) {
        NotifKind.order => Icons.two_wheeler_rounded,
        NotifKind.offer => Icons.local_offer_rounded,
        NotifKind.tiffin => Icons.check_circle_rounded,
        NotifKind.plan => Icons.bento_rounded,
      };
}

class Address {
  const Address({required this.id, required this.label, required this.line, this.phone = '+91 98765 43210', this.isDefault = false});
  final String id;
  final String label;
  final String line;
  final String phone;
  final bool isDefault;

  IconData get icon => switch (label) {
        'Home' => Icons.home_rounded,
        'Office' => Icons.work_rounded,
        _ => Icons.location_on_rounded,
      };
}

// ---------------------------------------------------------------- Partner app

enum DeliveryStatus {
  assigned('New', Icons.notifications_active_rounded),
  accepted('To Pickup', Icons.storefront_rounded),
  pickedUp('On the way', Icons.two_wheeler_rounded),
  delivered('Delivered', Icons.check_circle_rounded);

  const DeliveryStatus(this.label, this.icon);
  final String label;
  final IconData icon;
}

class Delivery {
  const Delivery({
    required this.id,
    required this.orderId,
    required this.slot,
    required this.window,
    required this.customer,
    required this.customerPhone,
    required this.address,
    required this.landmark,
    required this.kitchen,
    required this.kitchenAddress,
    required this.items,
    required this.cod,
    required this.distanceKm,
    required this.status,
    this.collectTiffin = false,
    this.notes,
    this.earning = 35,
    this.completedAt,
  });

  final String id;
  final String orderId;
  final MealSlot slot;
  final String window;
  final String customer;
  final String customerPhone;
  final String address;
  final String landmark;
  final String kitchen;
  final String kitchenAddress;
  final List<String> items;
  final int cod;
  final double distanceKm;
  final DeliveryStatus status;
  final bool collectTiffin;
  final String? notes;
  final int earning;
  final String? completedAt;

  Delivery copyWith({DeliveryStatus? status, String? completedAt}) => Delivery(
        id: id,
        orderId: orderId,
        slot: slot,
        window: window,
        customer: customer,
        customerPhone: customerPhone,
        address: address,
        landmark: landmark,
        kitchen: kitchen,
        kitchenAddress: kitchenAddress,
        items: items,
        cod: cod,
        distanceKm: distanceKm,
        status: status ?? this.status,
        collectTiffin: collectTiffin,
        notes: notes,
        earning: earning,
        completedAt: completedAt ?? this.completedAt,
      );
}
