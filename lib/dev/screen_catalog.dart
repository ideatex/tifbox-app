// Dev-only: open any screen directly on web with `?screen=<name>`, e.g.
// http://localhost:8080/?screen=checkout. Used for design QA and review
// screenshots. Not reachable in mobile builds.
import 'package:flutter/foundation.dart';

import '../core/ui.dart';
import '../customer/screens/auth_screens.dart';
import '../customer/screens/checkout_screens.dart';
import '../customer/screens/kitchen_detail_screen.dart';
import '../customer/screens/kitchen_screens.dart';
import '../customer/screens/menu_screen.dart';
import '../customer/screens/notification_screens.dart';
import '../customer/screens/onboarding_screens.dart';
import '../customer/screens/order_screens.dart';
import '../customer/screens/profile_screens.dart';
import '../customer/screens/shell.dart';
import '../customer/screens/subscription_screens.dart';
import '../data/app_state.dart';
import '../data/mock_data.dart';
import '../customer/widgets/filter_bar.dart';
import '../data/models.dart';
import '../design_system/gallery.dart';
import '../partner/partner_app.dart';
import '../partner/partner_state.dart';

void _seedCart(AppState s) {
  final k = kitchenById('amma');
  s.startCart(k);
  s.toggleSlot(MealSlot.dinner);
  s.setMealQty(k.meals[1], 1);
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

/// Every screen in the catalog (customer 1–39, partner P1–P9).
const devScreenNames = [
  'splash', 'welcome', 'onboarding', 'location', 'map', 'login', 'register', 'otp', 'forgot', 'reset', //
  'home', 'home-cart', 'home-feed', 'kitchens', 'kitchens-cart', 'sort', 'search', 'search-results', 'search-empty', 'filter', 'change-location', 'detail', 'detail-cart', 'reviews', 'menu', 'meal-sheet', 'plan', 'cart', 'cart-promo', //
  'address', 'checkout', 'cod', 'order-failed', 'success', 'plan-success', 'orders', 'order-details', 'tracking', 'history', //
  'subscriptions', 'subscription-details', 'hold', 'notifications', 'notification-details', //
  'profile', 'addresses', 'my-reviews', 'help', 'settings', 'design-system', //
  'p-login', 'p-dashboard', 'p-today', 'p-assigned', 'p-pickup', 'p-delivery', 'p-cod', 'p-history', 'p-profile',
];

/// Builds a catalog screen by name, preparing the state it needs.
Widget? buildDevScreen(String name, AppState s, PartnerState p) {
  s.loggedIn = true;
  p.loggedIn = true;
  if (const {'menu', 'meal-sheet', 'plan', 'cart', 'address', 'checkout', 'cod', 'order-failed', 'plan-success', 'home-cart', 'kitchens-cart', 'detail-cart', 'cart-promo'}.contains(name)) _seedCart(s);
  if (name == 'plan-success') {
    s.setPlan(PlanKind.weekly);
    s.placeOrder();
  }
  if (name == 'plan') s.setPlan(PlanKind.weekly);
  if (name == 'checkout' || name == 'cod' || name == 'cart-promo') s.applyPromo('TIFBOX20');
  final order = s.orders.first;
  return switch (name) {
    'splash' => const SplashScreen(),
    'welcome' => const WelcomeScreen(),
    'onboarding' => const OnboardingScreen(),
    'location' => const LocationPermissionScreen(),
    'map' => const SelectLocationScreen(fromGps: true),
    'login' => const LoginScreen(),
    'register' => const RegisterScreen(),
    'otp' => const OtpScreen(phone: '+91 98765 43210'),
    'forgot' => const ForgotPasswordScreen(),
    'reset' => const ResetPasswordScreen(),
    'home' || 'home-cart' => const CustomerShell(),
    'home-feed' => const _Scrolled(CustomerShell(), 1190),
    'sort' => _AutoSheet(base: const KitchenListingScreen(), open: (c) => showSortSheet(c, 'Nearest First')),
    'kitchens' || 'kitchens-cart' => const KitchenListingScreen(),
    'search' => const SearchScreen(),
    'search-results' => const SearchScreen(initialQuery: 'thali'),
    'search-empty' => const SearchScreen(initialQuery: 'pizza'),
    'filter' => _AutoSheet(base: const KitchenListingScreen(), open: (c) => showFilterSheet(c, const KitchenFilter())),
    'change-location' => const ChangeLocationScreen(),
    'detail-cart' => const _Scrolled(KitchenDetailScreen(kitchenId: 'amma'), 420),
    'detail' => const KitchenDetailScreen(kitchenId: 'amma'),
    'reviews' => ReviewsScreen(kitchen: kitchenById('amma')),
    'menu' => const MenuScreen(),
    'meal-sheet' => _AutoSheet(base: const MenuScreen(), open: (c) => showMealSheet(c, kitchenById('amma').meals[1])),
    'plan' => const PlanScreen(),
    'cart' || 'cart-promo' => const CartScreen(),
    'address' => const DeliveryAddressScreen(),
    'checkout' => const CheckoutScreen(),
    'cod' => _AutoSheet(base: const CheckoutScreen(), open: (c) => showCodConfirmation(c, s.cart.total)),
    'order-failed' => _AutoSheet(base: const CheckoutScreen(), open: (c) => showOrderFailedSheet(c, const ApiException('offline', kind: ApiFailure.offline))),
    'success' => OrderSuccessScreen(order: order),
    'plan-success' => OrderSuccessScreen(order: order),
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
    'p-today' => const PartnerShell(initialTab: 1),
    'p-assigned' => const PartnerShell(initialTab: 2),
    'p-history' => const PartnerShell(initialTab: 3),
    'p-profile' => const PartnerShell(initialTab: 4),
    'p-pickup' => const PickupDetailsScreen(id: 'd2'),
    'p-delivery' => const DeliveryDetailsScreen(id: 'd1'),
    'p-cod' => const CodCollectionScreen(id: 'd1'),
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
