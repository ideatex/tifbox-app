// Demo content taken from the TIFBOX website screens. Replace with API data.
import 'models.dart';

const _curry = ImageRef.asset('assets/images/curry_bowl.png');

List<Meal> _meals(String k, {int student = 99, int office = 135, int healthy = 149, Set<MealSlot>? slots}) {
  final s = slots ?? MealSlot.values.toSet();
  return [
    Meal(
      id: '$k-student',
      type: ThaliType.student,
      name: 'Student Thali',
      description: '3 Phulkas, Dal Tadka, Seasonal Sabzi, Steamed Rice & Pickle',
      price: student,
      slots: s,
      image: const ImageRef.art(3),
      kcal: 620,
    ),
    Meal(
      id: '$k-office',
      type: ThaliType.office,
      name: 'Office Thali',
      description: '4 Ghee Phulkas, Paneer Curry, Dal Fry, Jeera Rice, Curd & Sweet',
      price: office,
      slots: s.difference({MealSlot.breakfast}).isEmpty ? s : s.difference({MealSlot.breakfast}),
      image: _curry,
      kcal: 780,
    ),
    Meal(
      id: '$k-healthy',
      type: ThaliType.healthy,
      name: 'Healthy Thali',
      description: '2 Multigrain Rotis, Sprouts Bowl, Millet Khichdi & Buttermilk',
      price: healthy,
      slots: s,
      image: const ImageRef.art(5),
      kcal: 480,
    ),
  ];
}

final kitchens = <Kitchen>[
  Kitchen(
    id: 'amma',
    name: "Amma's Spice Kitchen",
    cuisine: 'South Indian',
    diet: Diet.pureVeg,
    rating: 4.9,
    reviewCount: 420,
    distanceKm: 1.2,
    area: '100 Feet Road, Indiranagar',
    about: 'Run by Meenakshi Amma for 12 years, every tiffin is cooked fresh in small batches with cold-pressed oils, stone-ground spices, and zero preservatives.',
    slots: MealSlot.values.toSet(),
    images: const [_curry, ImageRef.art(1), ImageRef.art(2), ImageRef.art(4)],
    meals: _meals('amma'),
    startingPrice: 99,
    offer: '20% OFF FIRST ORDER',
  ),
  Kitchen(
    id: 'meera',
    name: "Meera's Ghar Ka Khana",
    cuisine: 'North Indian',
    diet: Diet.both,
    rating: 4.8,
    reviewCount: 315,
    distanceKm: 2.4,
    area: 'CMH Road, Indiranagar',
    about: 'Punjabi home cooking from Meera and her daughters: slow-cooked dals, tandoor-style rotis and a Sunday biryani the whole street waits for.',
    slots: {MealSlot.lunch, MealSlot.dinner},
    images: const [ImageRef.art(6), _curry, ImageRef.art(7)],
    meals: _meals('meera', student: 109, office: 145, healthy: 155, slots: {MealSlot.lunch, MealSlot.dinner}),
    startingPrice: 109,
    freeDelivery: true,
  ),
  Kitchen(
    id: 'annapurna',
    name: 'Annapurna Tiffin House',
    cuisine: 'Maharashtrian',
    diet: Diet.pureVeg,
    rating: 4.7,
    reviewCount: 198,
    distanceKm: 0.8,
    area: 'HAL 2nd Stage',
    about: 'Puran poli on Fridays, varan bhaat every day. A Pune family kitchen serving office-goers in Indiranagar since 2017.',
    slots: MealSlot.values.toSet(),
    images: const [ImageRef.art(8), ImageRef.art(9), _curry],
    meals: _meals('annapurna', student: 89, office: 125, healthy: 139),
    startingPrice: 89,
    offer: '15% OFF',
  ),
  Kitchen(
    id: 'elena',
    name: "Elena's Healthy Bowl",
    cuisine: 'Continental & Salads',
    diet: Diet.both,
    rating: 4.8,
    reviewCount: 156,
    distanceKm: 1.9,
    area: 'Domlur Layout',
    about: 'Macro-balanced bowls, millet salads and grilled proteins planned by a certified nutritionist. Calorie count on every box.',
    slots: {MealSlot.breakfast, MealSlot.lunch},
    images: const [ImageRef.art(5), ImageRef.art(10), ImageRef.art(11)],
    meals: _meals('elena', student: 129, office: 149, healthy: 169, slots: {MealSlot.breakfast, MealSlot.lunch}),
    startingPrice: 129,
  ),
  Kitchen(
    id: 'kaur',
    name: "Kaur's Rasoi",
    cuisine: 'Punjabi',
    diet: Diet.both,
    rating: 4.6,
    reviewCount: 241,
    distanceKm: 3.6,
    area: 'Jeevan Bima Nagar',
    about: 'Rajma chawal, makki di roti and chicken curry like a Ludhiana dhaba, cooked with less oil for everyday eating.',
    slots: {MealSlot.lunch, MealSlot.dinner},
    images: const [ImageRef.art(12), ImageRef.art(13), _curry],
    meals: _meals('kaur', student: 99, office: 139, healthy: 149, slots: {MealSlot.lunch, MealSlot.dinner}),
    startingPrice: 99,
    offer: 'FREE DESSERT',
  ),
  Kitchen(
    id: 'shetty',
    name: 'Shetty Coastal Kitchen',
    cuisine: 'Mangalorean',
    diet: Diet.nonVeg,
    rating: 4.5,
    reviewCount: 132,
    distanceKm: 4.4,
    area: 'Old Airport Road',
    about: 'Neer dosa, fish curry and kori rotti from a Mangalorean home kitchen. Fish sourced fresh every morning.',
    slots: MealSlot.values.toSet(),
    images: const [ImageRef.art(14), ImageRef.art(2), ImageRef.art(9)],
    meals: _meals('shetty', student: 119, office: 159, healthy: 169),
    startingPrice: 119,
    freeDelivery: true,
  ),
];

Kitchen kitchenById(String id) => kitchens.firstWhere((k) => k.id == id);

/// Plan price table from the website for the ₹135 Office Thali. Other meals
/// scale linearly by price and are rounded to the nearest ₹10.
const _planTable = {
  PlanKind.weekly: [840, 1590, 2290],
  PlanKind.halfMonthly: [1750, 3350, 4850],
  PlanKind.monthly: [3300, 6200, 8990],
};

List<PlanOption> plansFor(Meal meal) {
  final r = meal.price / 135;
  int scale(int v) => ((v * r) / 10).round() * 10;
  return [
    PlanOption(kind: PlanKind.trial, timesPerDay: 1, price: scale(299)),
    for (final e in _planTable.entries)
      for (var t = 1; t <= 3; t++)
        PlanOption(kind: e.key, timesPerDay: t, price: scale(e.value[t - 1]), saveTag: e.key == PlanKind.monthly ? 'Save 18%' : null),
  ];
}

PlanOption planPrice(Meal meal, PlanKind kind, int times) {
  if (kind == PlanKind.single) return PlanOption(kind: kind, timesPerDay: times, price: meal.price * times);
  return plansFor(meal).firstWhere((p) => p.kind == kind && (kind == PlanKind.trial || p.timesPerDay == times));
}

const reviews = <Review>[
  Review(name: 'Rohan Kulkarni', rating: 5, context: 'Office Thali · Weekly Two Time', ago: '2 days ago', text: 'Rotis stay soft till afternoon and the dal tastes just like home. Both Lunch and Dinner arrive right on schedule.'),
  Review(name: 'Ananya Iyer', rating: 5, context: 'Healthy Thali · Monthly One Time', ago: '5 days ago', text: 'Love the low-oil cooking and clean stainless-steel tiffin packaging. Super easy to hold my plan when travelling.'),
  Review(name: 'Karthik Nair', rating: 4.5, context: 'Student Thali · Trial Plan', ago: '1 week ago', text: 'Great portion size for the price. Upgraded to the Monthly Two Time plan right after the 3-day trial.'),
  Review(name: 'Priya Menon', rating: 4, context: 'Office Thali · Single Order', ago: '2 weeks ago', text: 'Tasty and filling. Would love a little less salt in the sabzi, but the paneer curry is excellent.'),
];

const myReviews = <Review>[
  Review(name: 'Aarav Sharma', kitchen: "Amma's Spice Kitchen", rating: 5, context: 'Office Thali · Dec 15', ago: 'Dec 15', text: 'Consistently warm, fresh, and generous portions. Love the ghee phulkas!'),
  Review(name: 'Aarav Sharma', kitchen: "Elena's Healthy Bowl", rating: 4.5, context: 'Healthy Thali · Dec 08', ago: 'Dec 08', text: 'Light on oil and super clean packaging. Great for weekday lunches.'),
];

final addresses = <Address>[
  const Address(id: 'home', label: 'Home', line: '42 Indiranagar 12th Main, HAL 2nd Stage, Bengaluru 560038', isDefault: true),
  const Address(id: 'office', label: 'Office', line: 'WeWork Galaxy, 43 Residency Road, Bengaluru 560025'),
];

Map<OrderStage, String> _times(List<String> t) => {for (var i = 0; i < t.length; i++) OrderStage.values[i]: t[i]};

List<Order> seedOrders() {
  final amma = kitchenById('amma');
  final meera = kitchenById('meera');
  final anna = kitchenById('annapurna');
  final office = amma.meals[1];
  return [
    Order(
      id: 'TFB-8492',
      kitchen: amma,
      lines: [
        OrderLine(slot: MealSlot.lunch, meal: office, qty: 1, time: '12:30 PM'),
        OrderLine(slot: MealSlot.dinner, meal: office, qty: 1, time: '8:00 PM'),
      ],
      placedAt: '10:15 AM',
      state: OrderState.live,
      total: 216,
      discount: 54,
      address: addresses[0],
      tracking: [
        SlotTracking(
          slot: MealSlot.lunch,
          stage: OrderStage.pickedUp,
          window: '12:30 PM – 1:15 PM',
          partner: 'Ramesh',
          eta: 'Arriving in 12 mins',
          times: _times(['10:15 AM', '10:18 AM', '11:20 AM', '12:05 PM', '12:14 PM', '12:18 PM', 'Est. 12:30 PM', 'Pending']),
        ),
        SlotTracking(
          slot: MealSlot.dinner,
          stage: OrderStage.accepted,
          window: '8:00 PM – 8:45 PM',
          eta: 'Scheduled for tonight',
          times: _times(['10:15 AM', '10:18 AM', 'Est. 6:30 PM', 'Pending', 'Pending', 'Pending', 'Est. 8:15 PM', 'Pending']),
        ),
      ],
    ),
    Order(
      id: 'TFB-8475',
      kitchen: meera,
      lines: [OrderLine(slot: MealSlot.lunch, meal: meera.meals[2], qty: 1, time: '1:00 PM')],
      placedAt: 'Yesterday · 9:02 PM',
      state: OrderState.scheduled,
      dateLabel: 'Tomorrow',
      total: 155,
      address: addresses[1],
      tracking: [
        SlotTracking(slot: MealSlot.lunch, stage: OrderStage.placed, window: '1:00 PM – 1:45 PM', times: _times(['9:02 PM'])),
      ],
    ),
    Order(
      id: 'TFB-8310',
      kitchen: amma,
      lines: [OrderLine(slot: MealSlot.lunch, meal: office, qty: 1, time: '12:30 PM')],
      placedAt: 'Dec 15 · 9:40 AM',
      state: OrderState.completed,
      dateLabel: 'Dec 15',
      total: 135,
      address: addresses[0],
      tracking: [
        SlotTracking(slot: MealSlot.lunch, stage: OrderStage.returned, window: '12:30 PM – 1:15 PM', partner: 'Ramesh',
            times: _times(['9:40 AM', '9:44 AM', '11:10 AM', '12:02 PM', '12:10 PM', '12:14 PM', '12:31 PM', 'Dec 16 · 12:40 PM'])),
      ],
    ),
    Order(
      id: 'TFB-8244',
      kitchen: anna,
      lines: [OrderLine(slot: MealSlot.dinner, meal: anna.meals[0], qty: 1, time: '8:00 PM')],
      placedAt: 'Dec 11 · 5:15 PM',
      state: OrderState.completed,
      dateLabel: 'Dec 11',
      total: 89,
      address: addresses[0],
      tracking: [
        SlotTracking(slot: MealSlot.dinner, stage: OrderStage.returned, window: '8:00 PM – 8:45 PM', partner: 'Suresh',
            times: _times(['5:15 PM', '5:20 PM', '6:40 PM', '7:45 PM', '7:52 PM', '7:55 PM', '8:12 PM', 'Dec 12 · 8:20 PM'])),
      ],
    ),
  ];
}

List<Subscription> seedSubscriptions() => [
      Subscription(
        id: 'SUB-4401',
        title: 'Weekly Two Time Plan',
        kitchen: kitchenById('amma'),
        meal: 'Office Thali (Pure Veg)',
        used: 5,
        total: 14,
        validUntil: 'Dec 25',
        status: SubStatus.active,
        slots: const {MealSlot.lunch: '12:30 PM – 1:15 PM', MealSlot.dinner: '8:00 PM – 8:45 PM'},
      ),
      Subscription(
        id: 'SUB-4377',
        title: 'Monthly One Time Plan',
        kitchen: kitchenById('elena'),
        meal: 'Healthy Thali · Breakfast',
        used: 18,
        total: 30,
        validUntil: 'Jan 14',
        status: SubStatus.onHold,
        resumesOn: 'Dec 23',
        slots: const {MealSlot.breakfast: '8:00 AM – 8:30 AM'},
      ),
    ];

const seedNotifications = <AppNotification>[
  AppNotification(id: 'n1', kind: NotifKind.order, title: 'Lunch Order Picked Up', ago: '2m ago', orderId: 'TFB-8492',
      body: 'Ramesh has picked up your Office Thali from Amma\'s Spice Kitchen. Arriving in 12 mins.'),
  AppNotification(id: 'n2', kind: NotifKind.offer, title: '25% OFF Weekly Plans', ago: '2h ago',
      body: 'Renew or start a Weekly Two Time plan with code TIFBOX25 before midnight.'),
  AppNotification(id: 'n3', kind: NotifKind.tiffin, title: 'Tiffin Box Returned', ago: 'Yesterday', read: true, orderId: 'TFB-8310',
      body: 'Your stainless-steel tiffin box for #TFB-8310 was collected and returned safely.'),
  AppNotification(id: 'n4', kind: NotifKind.plan, title: 'Plan resumes on Dec 23', ago: '2 days ago', read: true,
      body: 'Your Monthly One Time Plan with Elena\'s Healthy Bowl resumes on Dec 23. Breakfast at 8:00 AM.'),
];

const promos = {
  'TIFBOX20': 0.20,
  'TIFBOX25': 0.25,
};

// ---------------------------------------------------------------- Partner app

List<Delivery> seedDeliveries() => const [
      Delivery(
        id: 'd1', orderId: 'TFB-8492', slot: MealSlot.lunch, window: '12:30 – 1:15 PM',
        customer: 'Aarav Sharma', customerPhone: '+919876543210',
        address: '42 Indiranagar 12th Main, HAL 2nd Stage', landmark: 'Opp. Cafe Coffee Day',
        kitchen: "Amma's Spice Kitchen", kitchenAddress: '100 Feet Road, Indiranagar',
        items: ['Office Thali × 1'], cod: 216, distanceKm: 1.2, status: DeliveryStatus.pickedUp,
        collectTiffin: true, notes: 'Leave with security if not answering.',
      ),
      Delivery(
        id: 'd2', orderId: 'TFB-8496', slot: MealSlot.lunch, window: '12:45 – 1:30 PM',
        customer: 'Sneha Rao', customerPhone: '+919811122233',
        address: 'Flat 302, Prestige Shantiniketan, Whitefield Rd', landmark: 'Tower B',
        kitchen: "Amma's Spice Kitchen", kitchenAddress: '100 Feet Road, Indiranagar',
        items: ['Healthy Thali × 2'], cod: 298, distanceKm: 2.1, status: DeliveryStatus.accepted,
      ),
      Delivery(
        id: 'd3', orderId: 'TFB-8501', slot: MealSlot.lunch, window: '1:00 – 1:45 PM',
        customer: 'Vikram Joshi', customerPhone: '+919822233344',
        address: '18, 5th Cross, Domlur Layout', landmark: 'Near Domlur Bus Stop',
        kitchen: "Meera's Ghar Ka Khana", kitchenAddress: 'CMH Road, Indiranagar',
        items: ['Office Thali × 1', 'Student Thali × 1'], cod: 254, distanceKm: 3.0, status: DeliveryStatus.assigned,
        collectTiffin: true,
      ),
      Delivery(
        id: 'd4', orderId: 'TFB-8503', slot: MealSlot.dinner, window: '8:00 – 8:45 PM',
        customer: 'Aarav Sharma', customerPhone: '+919876543210',
        address: '42 Indiranagar 12th Main, HAL 2nd Stage', landmark: 'Opp. Cafe Coffee Day',
        kitchen: "Amma's Spice Kitchen", kitchenAddress: '100 Feet Road, Indiranagar',
        items: ['Office Thali × 1'], cod: 0, distanceKm: 1.2, status: DeliveryStatus.assigned,
        collectTiffin: true, notes: 'Prepaid via plan · collect lunch tiffin.',
      ),
      Delivery(
        id: 'd0', orderId: 'TFB-8480', slot: MealSlot.breakfast, window: '8:00 – 8:30 AM',
        customer: 'Meghna Pillai', customerPhone: '+919833344455',
        address: '7, Defence Colony, Indiranagar', landmark: 'Blue gate',
        kitchen: "Elena's Healthy Bowl", kitchenAddress: 'Domlur Layout',
        items: ['Healthy Thali × 1'], cod: 169, distanceKm: 1.6, status: DeliveryStatus.delivered, completedAt: '8:21 AM',
      ),
    ];
