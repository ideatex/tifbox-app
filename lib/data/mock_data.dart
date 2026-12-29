// Demo content taken from the TIFBOX website screens. Replace with API data.
import 'journey.dart';
import 'models.dart';

String _inDays(int n) => monthDay(indiaNow().add(Duration(days: n)));

ImageRef _p(String name) => ImageRef.asset('assets/food/$name.jpg');

List<Meal> _meals(String k, {int student = 99, int office = 135, int healthy = 149, Set<MealSlot>? slots}) {
  final s = slots ?? MealSlot.offered.toSet();
  return [
    Meal(
      id: '$k-student',
      type: ThaliType.student,
      name: 'Student Thali',
      description: '3 Phulkas, Dal Tadka, Seasonal Sabzi, Steamed Rice & Pickle',
      price: student,
      slots: s,
      image: _p('papad_thali'),
      kcal: 620,
    ),
    Meal(
      id: '$k-office',
      type: ThaliType.office,
      name: 'Office Thali',
      description: '4 Ghee Phulkas, Paneer Curry, Dal Fry, Jeera Rice, Curd & Sweet',
      price: office,
      slots: s,
      image: _p('thali_north'),
      kcal: 780,
    ),
    Meal(
      id: '$k-healthy',
      type: ThaliType.healthy,
      name: 'Healthy Thali',
      description: '2 Multigrain Rotis, Sprouts Bowl, Millet Khichdi & Buttermilk',
      price: healthy,
      slots: s,
      image: _p('salad_bowl'),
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
    area: 'JLN Marg, Malviya Nagar',
    about: 'Run by Meenakshi Amma for 12 years, every tiffin is cooked fresh in small batches with cold-pressed oils, stone-ground spices, and zero preservatives.',
    slots: MealSlot.offered.toSet(),
    images: [_p('idli_vada'), _p('dosa'), _p('leaf_meal'), _p('papad_thali')],
    lat: 26.8591,
    lng: 75.8038,
    meals: _meals('amma'),
    startingPrice: 99,
    offer: '20% OFF MEAL PRICES',
  ),
  Kitchen(
    id: 'meera',
    name: "Meera's Ghar Ka Khana",
    cuisine: 'North Indian',
    diet: Diet.both,
    rating: 4.8,
    reviewCount: 315,
    distanceKm: 2.4,
    area: 'Tonk Road, Malviya Nagar',
    about: 'Punjabi home cooking from Meera and her daughters: slow-cooked dals, tandoor-style rotis and a Sunday biryani the whole street waits for.',
    slots: {MealSlot.lunch, MealSlot.dinner},
    images: [_p('thali_north'), _p('paneer'), _p('naan_curry')],
    lat: 26.8651,
    lng: 75.8158,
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
    area: 'Sector 5',
    about: 'Puran poli on Fridays, varan bhaat every day. A Pune family kitchen serving office-goers in Malviya Nagar since 2017.',
    slots: MealSlot.offered.toSet(),
    images: [_p('papad_thali'), _p('masala'), _p('curry_rice')],
    lat: 26.8461,
    lng: 75.8088,
    meals: _meals('annapurna', student: 89, office: 125, healthy: 139),
    startingPrice: 89,
    offer: '15% OFF MEAL PRICES',
  ),
  Kitchen(
    id: 'elena',
    name: "Elena's Healthy Bowl",
    cuisine: 'Continental & Salads',
    diet: Diet.both,
    rating: 4.8,
    reviewCount: 156,
    distanceKm: 1.9,
    area: 'Jagatpura',
    about: 'Macro-balanced bowls, millet salads and grilled proteins planned by a certified nutritionist. Calorie count on every box.',
    slots: {MealSlot.lunch},
    images: [_p('salad_bowl'), _p('greens'), _p('pulao')],
    lat: 26.8411,
    lng: 75.7978,
    meals: _meals('elena', student: 129, office: 149, healthy: 169, slots: {MealSlot.lunch}),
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
    images: [_p('paneer'), _p('naan_curry'), _p('curries')],
    lat: 26.8481,
    lng: 75.8318,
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
    slots: MealSlot.offered.toSet(),
    images: [_p('chicken'), _p('leaf_meal'), _p('idli')],
    lat: 26.8391,
    lng: 75.8408,
    meals: _meals('shetty', student: 119, office: 159, healthy: 169),
    startingPrice: 119,
    freeDelivery: true,
  ),
];

Kitchen kitchenById(String id) => kitchens.firstWhere((k) => k.id == id);

/// Demo version of what Supabase returns for a kitchen: the same five plans
/// and prices as the seed data in the TIFBOX database.
List<PlanQuote> demoPlans(Kitchen k, ThaliType type) {
  final extra = switch (type) { ThaliType.student => 0, ThaliType.office => 10, ThaliType.healthy => 20 };
  final two = k.slots.containsAll({MealSlot.lunch, MealSlot.dinner});
  return [
    PlanQuote(id: 'p-trial', kind: PlanKind.trial, mealsPerDay: 1, meals: 1, validityDays: 1, price: 80 + extra),
    PlanQuote(id: 'p-week-1', kind: PlanKind.weekly, mealsPerDay: 1, meals: 7, validityDays: 7, price: 599 + extra),
    if (two) PlanQuote(id: 'p-week-2', kind: PlanKind.weekly, mealsPerDay: 2, meals: 14, validityDays: 7, price: 1099 + extra),
    PlanQuote(id: 'p-month-1', kind: PlanKind.monthly, mealsPerDay: 1, meals: 30, validityDays: 35, price: 2199 + extra),
    if (two) PlanQuote(id: 'p-month-2', kind: PlanKind.monthly, mealsPerDay: 2, meals: 60, validityDays: 35, price: 3999 + extra),
  ];
}

List<MealCategory> demoCategories(Kitchen k) => [
      for (final m in k.meals)
        MealCategory(
          type: m.type,
          title: m.name,
          description: m.description,
          image: m.image,
          veg: m.veg,
          kcal: m.kcal,
          slots: k.slots,
          planCount: demoPlans(k, m.type).length,
          fromPerMeal: demoPlans(k, m.type).map((p) => p.perMeal).reduce((a, b) => a < b ? a : b),
        ),
    ];

const reviews = <Review>[
  Review(name: 'Rohan Kulkarni', rating: 5, context: 'Office Thali · Weekly Two Time', ago: '2 days ago', text: 'Rotis stay soft till afternoon and the dal tastes just like home. Both Lunch and Dinner arrive right on schedule.'),
  Review(name: 'Ananya Iyer', rating: 5, context: 'Healthy Thali · Monthly One Time', ago: '5 days ago', text: 'Love the low-oil cooking and clean stainless-steel tiffin packaging. Super easy to hold my plan when travelling.'),
  Review(name: 'Karthik Nair', rating: 4.5, context: 'Student Thali · Trial Plan', ago: '1 week ago', text: 'Great portion size for the price. Upgraded to the Monthly Two Time plan right after the trial.'),
  Review(name: 'Priya Menon', rating: 4, context: 'Office Thali · Trial Plan', ago: '2 weeks ago', text: 'Tasty and filling. Would love a little less salt in the sabzi, but the paneer curry is excellent.'),
];

const myReviews = <Review>[
  Review(name: 'Aarav Sharma', kitchen: "Amma's Spice Kitchen", rating: 5, context: 'Office Thali · Dec 15', ago: 'Dec 15', text: 'Consistently warm, fresh, and generous portions. Love the ghee phulkas!'),
  Review(name: 'Aarav Sharma', kitchen: "Elena's Healthy Bowl", rating: 4.5, context: 'Healthy Thali · Dec 08', ago: 'Dec 08', text: 'Light on oil and super clean packaging. Great for weekday lunches.'),
];

final addresses = <Address>[
  const Address(id: 'home', label: 'Home', line: '42 Gaurav Path, Sector 5, Malviya Nagar, Jaipur 302017', phone: '+91 98765 43210', isDefault: true, lat: 26.8530, lng: 75.8050),
  const Address(id: 'office', label: 'Office', line: 'Office Tower, JLN Marg, Jaipur 302017', phone: '+91 98765 43210', lat: 26.8509, lng: 75.7693),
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
      pay: PayState.paid,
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
      pay: PayState.paid,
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
        validUntil: _inDays(5),
        status: SubStatus.active,
        slots: const {MealSlot.lunch: '12:30 PM – 1:15 PM', MealSlot.dinner: '8:00 PM – 8:45 PM'},
      ),
      Subscription(
        id: 'SUB-4377',
        title: 'Monthly One Time Plan',
        kitchen: kitchenById('elena'),
        meal: 'Healthy Thali · Lunch',
        used: 18,
        total: 30,
        validUntil: _inDays(18),
        status: SubStatus.onHold,
        resumesOn: _inDays(3),
        slots: const {MealSlot.lunch: '12:30 PM – 1:15 PM'},
      ),
    ];

const seedNotifications = <AppNotification>[
  AppNotification(id: 'n1', kind: NotifKind.order, title: 'Lunch Order Picked Up', ago: '2m ago', orderId: 'TFB-8492',
      body: 'Ramesh has picked up your Office Thali from Amma\'s Spice Kitchen. Arriving in 12 mins.'),
  AppNotification(id: 'n2', kind: NotifKind.offer, title: 'New kitchens near you', ago: '2h ago',
      body: 'Two verified home kitchens now deliver to Malviya Nagar. Try one with a trial meal.'),
  AppNotification(id: 'n3', kind: NotifKind.tiffin, title: 'Tiffin Box Returned', ago: 'Yesterday', read: true, orderId: 'TFB-8310',
      body: 'Your stainless-steel tiffin box for #TFB-8310 was collected and returned safely.'),
  AppNotification(id: 'n4', kind: NotifKind.plan, title: 'Plan resumes soon', ago: '2 days ago', read: true,
      body: 'Your Monthly One Time Plan with Elena\'s Healthy Bowl resumes in a few days. Lunch at 12:30 PM.'),
];
