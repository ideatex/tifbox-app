// Dev-only: open any screen directly on web with `?screen=<name>`, e.g.
// http://localhost:8080/?screen=step-payment. Used for design QA and review
// screenshots. Not reachable in mobile builds.
import 'package:flutter/foundation.dart';

import '../core/ui.dart';
import '../customer/screens/auth_screens.dart';
import '../customer/screens/kitchen_detail_screen.dart';
import '../customer/screens/kitchen_screens.dart';
import '../customer/screens/notification_screens.dart';
import '../customer/screens/journey_screen.dart';
import '../customer/screens/order_screens.dart';
import '../customer/screens/profile_screens.dart';
import '../customer/screens/shell.dart';
import '../customer/screens/start_screens.dart';
import '../customer/screens/subscription_screens.dart';
import '../customer/screens/upi_payment_screen.dart';
import '../data/app_state.dart';
import '../data/mock_data.dart';
import '../customer/widgets/filter_bar.dart';
import '../data/models.dart';
import '../customer/widgets/delivery_choice.dart';
import '../customer/widgets/location_picker.dart';
import '../design_system/gallery.dart';
import '../kitchen/kitchen_app.dart';
import '../kitchen/kitchen_holds.dart';
import '../kitchen/kitchen_people.dart';
import '../kitchen/kitchen_setup.dart';
import '../kitchen/kitchen_state.dart' show CustomerPlan, KitchenCustomer;
import '../partner/partner_app.dart';
import '../partner/partner_state.dart';

/// Fills in the journey up to and including the steps before [step].
void _seedJourney(AppState s, JourneyStep step, {int plan = 4}) {
  final k = kitchenById('amma');
  s.journey.clear();
  if (step.index > JourneyStep.kitchen.index) s.journey.kitchen = k;
  if (step.index > JourneyStep.category.index) s.journey.category = demoCategories(k)[1];
  if (step.index > JourneyStep.plan.index) {
    s.pickPlan(demoPlans(k, ThaliType.office)[plan]);
    s.pickStart(indiaNow().add(const Duration(days: 1)));
  }
  s.journey.step = step;
}

/// Returns the screen named in the URL, preparing any state it needs.
Widget? devScreenFromUrl(AppState s, PartnerState p) {
  if (!kIsWeb) return null;
  final name = Uri.base.queryParameters['screen'];
  final sc = Uri.base.queryParameters['state'];
  if (name == null) return null;
  if (sc != null) s.scenario = DemoScenario.values.firstWhere((e) => e.name == sc, orElse: () => DemoScenario.normal);
  return buildDevScreen(name, s, p);
}

final sampleCustomer = KitchenCustomer(id: 'x', name: 'Aarav Sharma', phone: '9800001001', area: 'Malviya Nagar', signedIn: true, plans: [CustomerPlan(id: 's1', title: 'Monthly Premium', meal: 'Office Thali', total: 30, left: 21, ends: DateTime(2027, 1, 28), next: DateTime(2027, 1, 4), addedDays: 3, holdFrom: DateTime(2027, 1, 1), holdUntil: DateTime(2027, 1, 3))]);

/// Every screen in the catalog (customer 1–39, rider p-, kitchen k-).
const devScreenNames = [
  'loader', 'splash', 'setup-needed', 'login', 'otp', 'name', //
  'step-location', 'step-kitchen', 'step-meal', 'step-plan', 'step-schedule', 'step-schedule-one', 'step-two-addresses', 'second-address', 'second-kitchen', 'date-closed', 'step-payment', 'step-payment-two', 'placed-two', 'order-two', 'subscription-two', 'step-notice', 'address-form', 'map-pin', 'placed', 'placed-earlier', 'step-payment-upi', 'placed-upi', 'upi-pay', 'upi-refused', 'upi-checking', 'upi-paid', 'order-upi', //
  'home', 'home-continue', 'home-feed', 'kitchens', 'sort', 'search', 'search-results', 'search-empty', 'filter', 'change-location', 'detail', 'detail-meals', 'reviews', //
  'orders', 'order-details', 'tracking', 'history', //
  'subscriptions', 'subscription-details', 'hold', 'notifications', 'notification-details', //
  'profile', 'addresses', 'my-reviews', 'help', 'settings', 'design-system', //
  'p-login', 'p-dashboard', 'p-deliveries', 'p-boxes', 'p-pickup', 'p-delivery', 'p-cod', 'p-history', 'p-profile', //
  'k-login', 'k-home', 'k-orders', 'k-cooking', 'k-boxes', 'k-more', 'k-details', 'k-meals', 'k-photos', 'k-hours', 'k-earnings', 'k-upi', //
  'k-customers', 'k-customer', 'k-customer-add', 'k-riders', 'k-rider-add', 'k-holds', 'k-hold-add', 'k-hold-some',
];

/// Builds a catalog screen by name, preparing the state it needs.
Widget? buildDevScreen(String name, AppState s, PartnerState p) {
  s.loggedIn = true;
  p.loggedIn = true;
  switch (name) {
    case 'step-kitchen' || 'step-meal' || 'step-plan' || 'step-payment':
      _seedJourney(s, JourneyStep.values.byName(const {'step-kitchen': 'kitchen', 'step-meal': 'category', 'step-plan': 'plan', 'step-payment': 'payment'}[name]!));
    case 'step-schedule' || 'step-schedule-one' || 'home-continue':
      _seedJourney(s, JourneyStep.payment, plan: name == 'step-schedule-one' ? 3 : 4);
      s.journey.step = JourneyStep.plan;
    case 'step-two-addresses' || 'second-address' || 'second-kitchen' || 'date-closed' || 'step-payment-two' || 'placed-two' || 'order-two' || 'subscription-two':
      _seedJourney(s, JourneyStep.payment);
      s.demoReach = {'office': {'meera', 'annapurna', 'kaur'}};
      if (name.contains('two')) s.pickOther(OtherDelivery(slot: MealSlot.dinner, address: s.addresses.last, kitchen: kitchenById('meera')));
      if (name.startsWith('placed') || name.startsWith('order') || name.startsWith('subscription')) {
        if (s.orders.first.id != 'two') s.recordDemoOrder('two');
      } else if (name != 'step-payment-two') {
        s.journey.step = JourneyStep.plan;
      }
    case 'step-payment-upi' || 'placed-upi' || 'upi-pay' || 'upi-refused' || 'upi-checking' || 'upi-paid' || 'order-upi':
      _seedJourney(s, JourneyStep.payment);
      s.journey.payBy = PayBy.upi;
      if (name != 'step-payment-upi') {
        s.orders.removeWhere((o) => o.id == 'upi');
        s.recordDemoOrder('upi');
        s.demoRefusal = name == 'upi-refused' ? 'The money has not arrived in our account.' : null;
        if (name == 'upi-checking' || name == 'upi-paid') s.demoPay('upi', name == 'upi-paid' ? PayState.paid : PayState.checking);
      }
    case 'step-notice':
      _seedJourney(s, JourneyStep.kitchen);
      s.journeyNotice = 'That kitchen does not deliver to this address right now. Please pick another.';
  }
  final order = s.orders.first;
  return switch (name) {
    'loader' => const LoaderScreen(),
    'splash' => const SplashScreen(),
    'setup-needed' => const SetupNeededScreen(),
    'step-location' || 'step-kitchen' || 'step-meal' || 'step-plan' || 'step-payment' || 'step-payment-upi' || 'step-notice' => const JourneyScreen(),
    'placed-upi' => OrderPlacedScreen(PlacedOrder(id: order.id, total: order.total)),
    'upi-pay' || 'upi-refused' || 'upi-checking' || 'upi-paid' => UpiPaymentScreen(orderId: order.id),
    'order-upi' => OrderDetailsScreen(orderId: order.id),
    'step-schedule' || 'step-schedule-one' => const _Scrolled(JourneyScreen(), 1900),
    'step-two-addresses' => const _Scrolled(JourneyScreen(), 1500),
    'step-payment-two' => const JourneyScreen(),
    'second-address' => _AutoSheet(base: const JourneyScreen(), open: chooseSecondDelivery),
    'second-kitchen' => _AutoSheet(base: const JourneyScreen(), open: (c) => showKitchenChoice(c, (slot: MealSlot.dinner, address: s.addresses.last, kitchens: [
          for (final id in const ['meera', 'annapurna', 'kaur'])
            DeliveryKitchen(kitchen: kitchenById(id), meal: 'Office Thali', types: ThaliType.values, next: indiaNow().add(const Duration(days: 1)), onStart: id != 'kaur'),
        ]))),
    'date-closed' => _AutoSheet(base: const JourneyScreen(), open: (c) => showDateAlert(c, (day: indiaNow(), slot: MealSlot.dinner, why: DayState.cutoff), kitchen: 'Annapurna', cutoff: 17 * 60, next: indiaNow().add(const Duration(days: 1)))),
    'placed-two' => OrderPlacedScreen(PlacedOrder(id: order.id, total: order.total)),
    'order-two' => OrderDetailsScreen(orderId: order.id),
    'subscription-two' => SubscriptionDetailsScreen(id: s.subscriptions.first.id),
    'address-form' => _AutoSheet(base: const JourneyScreen(), open: (c) => showAddressForm(c, place: const Address(id: '', label: 'Other', line: '', locality: 'Sector 5', city: 'Jaipur', pincode: '302017', lat: 26.8511, lng: 75.8038))),
    'map-pin' => const MapPinScreen(start: Address(id: '', label: 'Home', line: 'Gaurav Path, Malviya Nagar', lat: 26.8530, lng: 75.8050)),
    'placed' => OrderPlacedScreen(PlacedOrder(id: order.id, total: order.total)),
    'placed-earlier' => OrderPlacedScreen(PlacedOrder(id: order.id, total: order.total, earlier: true)),
    'login' => const LoginScreen(),
    'otp' => const OtpScreen(phone: '+91 98765 43210'),
    'name' => const NameScreen(),
    'home' || 'home-continue' => const CustomerShell(),
    'home-feed' => const _Scrolled(CustomerShell(), 900),
    'sort' => _AutoSheet(base: const KitchenListingScreen(), open: (c) => showSortSheet(c, 'Nearest First')),
    'kitchens' => const KitchenListingScreen(),
    'search' => const SearchScreen(),
    'search-results' => const SearchScreen(initialQuery: 'thali'),
    'search-empty' => const SearchScreen(initialQuery: 'pizza'),
    'filter' => _AutoSheet(base: const KitchenListingScreen(), open: (c) => showFilterSheet(c, const KitchenFilter())),
    'change-location' => const ChangeLocationScreen(),
    'detail-meals' => const _Scrolled(KitchenDetailScreen(kitchenId: 'amma'), 420),
    'detail' => const KitchenDetailScreen(kitchenId: 'amma'),
    'reviews' => ReviewsScreen(kitchen: kitchenById('amma')),
    'orders' => const CustomerShell(initialTab: 1),
    'order-details' => OrderDetailsScreen(orderId: order.id),
    'tracking' => TrackingScreen(orderId: order.id),
    'history' => const OrderHistoryScreen(),
    'subscriptions' => const CustomerShell(initialTab: 2),
    'subscription-details' => const SubscriptionDetailsScreen(id: 'SUB-4401'),
    'hold' => const HoldResumeScreen(id: 'SUB-4401'),
    'notifications' => const CustomerShell(initialTab: 3),
    'notification-details' => const NotificationDetailScreen(id: 'n1'),
    'profile' => const CustomerShell(initialTab: 4),
    'addresses' => const ManageAddressesScreen(),
    'my-reviews' => const MyReviewsScreen(),
    'help' => const HelpSupportScreen(),
    'settings' => const SettingsScreen(),
    'design-system' => const DesignSystemGallery(),
    'p-login' => () {
        p.loggedIn = false;
        return const PartnerRoot();
      }(),
    'p-dashboard' => const PartnerShell(),
    'p-deliveries' => const PartnerShell(initialTab: 1),
    'p-boxes' => const PartnerShell(initialTab: 2),
    'p-history' => const PartnerShell(initialTab: 3),
    'p-profile' => const PartnerShell(initialTab: 4),
    'p-pickup' => const PickupDetailsScreen(id: 'd2'),
    'p-delivery' => const DeliveryDetailsScreen(id: 'd1'),
    'p-cod' => const CodCollectionScreen(id: 'd1'),
    'k-login' => const KitchenRoot(),
    'k-home' => const KitchenShell(),
    'k-orders' => const KitchenShell(initialTab: 1),
    'k-cooking' => const KitchenShell(initialTab: 2),
    'k-boxes' => const KitchenShell(initialTab: 3),
    'k-more' => const KitchenShell(initialTab: 4),
    'k-details' => const KitchenDetailsScreen(),
    'k-meals' => const KitchenMealsScreen(),
    'k-photos' => const KitchenPhotosScreen(),
    'k-hours' => const KitchenHoursScreen(),
    'k-earnings' => const KitchenEarningsScreen(),
    'k-upi' => const KitchenUpiScreen(),
    'k-customers' => const KitchenCustomersScreen(),
    'k-customer' => CustomerScreen(sampleCustomer),
    'k-customer-add' => const CustomerFormScreen(),
    'k-riders' => const KitchenRidersScreen(),
    'k-rider-add' => const RiderFormScreen(),
    'k-holds' => const KitchenHoldsScreen(),
    'k-hold-add' => const HoldFormScreen(),
    'k-hold-some' => HoldFormScreen(only: sampleCustomer),
    _ => null,
  };
}

/// Opens a screen already scrolled by [offset], to preview what sits below
/// the fold.
class _Scrolled extends StatefulWidget {
  const _Scrolled(this.child, this.offset);
  final Widget child;
  final double offset;

  @override
  State<_Scrolled> createState() => _ScrolledState();
}

class _ScrolledState extends State<_Scrolled> {
  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(milliseconds: 1200), () {
      if (!mounted) return;
      ScrollPosition? pos;
      void visit(Element e) {
        if (pos != null) return;
        if (e is StatefulElement && e.state is ScrollableState && (e.state as ScrollableState).axisDirection == AxisDirection.down) {
          pos = (e.state as ScrollableState).position;
          return;
        }
        e.visitChildren(visit);
      }

      context.visitChildElements(visit);
      pos?.jumpTo(widget.offset.clamp(0, pos!.maxScrollExtent));
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _AutoSheet extends StatefulWidget {
  const _AutoSheet({required this.base, required this.open});
  final Widget base;
  final void Function(BuildContext) open;

  @override
  State<_AutoSheet> createState() => _AutoSheetState();
}

class _AutoSheetState extends State<_AutoSheet> {
  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(milliseconds: 1200), () {
      if (mounted) widget.open(context);
    });
  }

  @override
  Widget build(BuildContext context) => widget.base;
}

/// With `?frame=1` the app renders inside a 390×844 device viewport at the
/// top-left corner (Pixel-class primary artboard from the design brief).
Widget devFrame(Widget app) {
  if (!kIsWeb || Uri.base.queryParameters['frame'] == null) return app;
  return ColoredBox(
    color: TColors.outline,
    child: Align(
      alignment: Alignment.topLeft,
      child: SizedBox(
        width: 390,
        height: 844,
        child: Builder(builder: (context) {
          final mq = MediaQuery.of(context);
          return MediaQuery(data: mq.copyWith(size: const Size(390, 844), padding: const EdgeInsets.only(top: TSpace.xl), viewPadding: const EdgeInsets.only(top: TSpace.xl)), child: ClipRect(child: app));
        }),
      ),
    ),
  );
}
