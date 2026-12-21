// End-to-end customer and partner journeys, driven through the real screens
// (tap, type, swipe, system back) and checked against app state.
//
// Scope: the app's own logic and its mock Api. There is no backend client in
// the app yet, so these tests prove UI ↔ state wiring, not server behaviour.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tifbox/core/widgets/buttons.dart';
import 'package:tifbox/core/widgets/controls.dart';
import 'package:tifbox/core/widgets/layout.dart';
import 'package:tifbox/core/widgets/slide_confirm.dart';
import 'package:tifbox/customer/screens/auth_screens.dart';
import 'package:tifbox/customer/screens/checkout_screens.dart';
import 'package:tifbox/customer/screens/kitchen_detail_screen.dart';
import 'package:tifbox/customer/screens/kitchen_screens.dart';
import 'package:tifbox/customer/screens/menu_screen.dart';
import 'package:tifbox/customer/screens/onboarding_screens.dart';
import 'package:tifbox/customer/screens/profile_screens.dart';
import 'package:tifbox/customer/screens/shell.dart';
import 'package:tifbox/customer/widgets/kitchen_cards.dart';
import 'package:tifbox/core/tokens.dart';
import 'package:tifbox/data/app_state.dart';
import 'package:tifbox/data/mock_data.dart' show kitchenById;
import 'package:tifbox/data/models.dart';
import 'package:tifbox/dev/screen_catalog.dart';
import 'package:tifbox/main.dart';
import 'package:tifbox/partner/partner_app.dart';
import 'package:tifbox/partner/partner_state.dart';

import 'support.dart';

late AppState app;
late PartnerState partner;

Future<void> launch(WidgetTester t, Widget home, {bool loggedIn = true, DemoScenario scenario = DemoScenario.normal}) async {
  t.view.physicalSize = const Size(390, 844);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  app = AppState()
    ..loggedIn = loggedIn
    ..scenario = scenario;
  partner = PartnerState()..loggedIn = loggedIn;
  await t.pumpWidget(TifboxApp(state: app, partner: partner, home: home));
  await settle(t);
}

/// Pumps in 100 ms steps (pumpAndSettle never settles: shimmer, pulse dots
/// and the promo carousel animate forever).
Future<void> settle(WidgetTester t, [int ms = 1500]) async {
  for (var i = 0; i < ms ~/ 100; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

/// Brings [f] on screen: lists build lazily, so scroll the page down until it
/// exists, then ensureVisible.
Future<void> reveal(WidgetTester t, Finder f) async {
  for (var i = 0; i < 25 && f.hitTestable().evaluate().isEmpty; i++) {
    if (f.evaluate().isNotEmpty) {
      // Centre it: aligning to an edge would tuck it under a pinned header.
      await Scrollable.ensureVisible(t.element(f.first), alignment: .5);
      await t.pump(const Duration(milliseconds: 200));
      if (f.hitTestable().evaluate().isNotEmpty) break;
    }
    await t.dragFrom(const Offset(195, 560), const Offset(0, -280));
    await t.pump(const Duration(milliseconds: 250));
  }
}

/// Scrolls [f] into view, then taps it.
Future<void> tap(WidgetTester t, Finder f, {int ms = 900}) async {
  await reveal(t, f);
  expect(f, findsWidgets, reason: 'not found: $f');
  // reveal() already centred it; scrolling again could tuck it under a header.
  if (f.hitTestable().evaluate().isEmpty) await t.ensureVisible(f.first);
  await t.pump(const Duration(milliseconds: 50));
  await t.tap(f.first, warnIfMissed: false);
  await settle(t, ms);
}

Future<void> tapText(WidgetTester t, String text, {int ms = 900}) => tap(t, find.text(text), ms: ms);

Future<void> unmount(WidgetTester t) async {
  expect(t.takeException(), isNull);
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 6));
}

Future<void> openFirstKitchenMenu(WidgetTester t) async {
  await tap(t, find.byType(KitchenCard), ms: 1800);
  await tapText(t, 'Select Meals', ms: 1500);
  expect(app.cart.kitchen, isNotNull);
}

/// Drags the slide-to-confirm knob (its left end) all the way across.
Future<void> slide(WidgetTester t, {int ms = 2000}) async {
  final r = t.getRect(find.byType(SlideToConfirm));
  await t.dragFrom(Offset(r.left + 30, r.center.dy), Offset(r.width, 0));
  await settle(t, ms);
}

int navIndex(WidgetTester t) => t.widget<TBottomNav>(find.byType(TBottomNav)).index;

void main() {
  setUpAll(loadAppFonts);

  group('Authentication', () {
    testWidgets('login validates the password, then signs in to Home', (t) async {
      await launch(t, const LoginScreen(), loggedIn: false);
      await t.enterText(find.byType(TextFormField).at(1), 'short');
      await tapText(t, 'Login to TIFBOX');
      expect(find.text('Password must be at least 8 characters'), findsOneWidget);
      expect(app.loggedIn, isFalse);

      await t.enterText(find.byType(TextFormField).at(1), 'tiffin1234');
      await tapText(t, 'Login to TIFBOX', ms: 2000);
      expect(app.loggedIn, isTrue);
      expect(find.byType(CustomerShell), findsOneWidget);
      await unmount(t);
    });

    testWidgets('register validates fields, OTP rejects a wrong code, accepts a right one', (t) async {
      await launch(t, const RegisterScreen(), loggedIn: false);
      await tapText(t, 'Create Account & Verify OTP');
      expect(find.text('Enter your name'), findsOneWidget);
      expect(find.text('Enter a valid 10-digit mobile number'), findsOneWidget);

      final fields = find.byType(TextFormField);
      await t.enterText(fields.at(0), 'Priya Menon');
      await t.enterText(fields.at(1), '9876501234');
      await t.enterText(fields.at(2), 'priya@example.com');
      await t.enterText(fields.at(3), 'tiffin1234');
      await tapText(t, 'Create Account & Verify OTP');
      expect(find.byType(OtpScreen), findsOneWidget);

      await t.enterText(find.byType(TextField).first, '000000');
      await tapText(t, 'Verify & Continue', ms: 1200);
      expect(find.textContaining('Incorrect code'), findsOneWidget);
      expect(app.loggedIn, isFalse);

      await t.enterText(find.byType(TextField).first, '482913');
      await tapText(t, 'Verify & Continue', ms: 2000);
      expect(app.loggedIn, isTrue);
      expect(find.byType(CustomerShell), findsOneWidget);
      await unmount(t);
    });

    testWidgets('logout asks for confirmation and returns to Welcome', (t) async {
      await launch(t, const CustomerShell(initialTab: 4));
      await tapText(t, 'Log Out');
      await tap(t, find.descendant(of: find.byType(Dialog), matching: find.text('Log Out')), ms: 1500);
      expect(app.loggedIn, isFalse);
      expect(find.byType(WelcomeScreen), findsOneWidget);
      await unmount(t);
    });
  });

  group('Order journey', () {
    testWidgets('home → menu → meal sheet → plan → cart + promo → address → checkout → COD → success → tracking', (t) async {
      await launch(t, const CustomerShell());
      await openFirstKitchenMenu(t);

      // Meal details sheet adds to cart.
      await tap(t, find.byType(MealCard));
      expect(find.textContaining("What's in your tiffin"), findsOneWidget);
      await tap(t, find.textContaining(RegExp(r'^(Add to|Update) cart$')));
      expect(app.cart.itemCount, greaterThan(0));
      final itemTotal = app.cart.itemTotal;

      await tap(t, find.textContaining('Choose plan'));
      await tapText(t, 'Continue to cart');
      expect(find.byType(CartScreen), findsOneWidget);

      // Invalid promo shows an error, a valid one applies.
      final promoField = find.descendant(of: find.byType(PromoCard), matching: find.byType(TextField));
      await t.enterText(promoField, 'FREEFOOD');
      await settle(t, 300);
      await tapText(t, 'Apply');
      expect(find.text('This code is not valid'), findsOneWidget);
      await t.enterText(promoField, 'tifbox20');
      await settle(t, 300);
      await tapText(t, 'Apply');
      expect(app.cart.promo, 'TIFBOX20');
      expect(find.text('TIFBOX20 applied'), findsWidgets);
      final total = app.cart.total;
      expect(total, lessThan(itemTotal));

      await tapText(t, 'Proceed to checkout');
      await tapText(t, 'Place order', ms: 1500);
      expect(find.text('Confirm Cash on Delivery'), findsOneWidget);
      await tapText(t, 'Confirm & Place Order', ms: 2500);

      expect(find.text('Order Confirmed!'), findsOneWidget);
      final o = app.orders.first;
      expect(o.placedAt, 'Just now');
      expect(o.total, total);
      expect(app.cart.isEmpty, isTrue);

      await tapText(t, 'Track Live Order', ms: 1500);
      expect(find.text('Live Tracking'), findsOneWidget);
      expect(find.text('1. Order Placed'), findsOneWidget);
      await unmount(t);
    });

    testWidgets('buying a weekly plan shows it in My Subscriptions', (t) async {
      await launch(t, const CustomerShell());
      final subsBefore = app.subscriptions.length;
      await openFirstKitchenMenu(t);
      await tap(t, find.byType(MealCard));
      await tap(t, find.textContaining(RegExp(r'^(Add to|Update) cart$')));
      await tap(t, find.textContaining('Choose plan'));
      await tapText(t, 'One Time'); // Weekly · One Time
      expect(app.cart.plan, PlanKind.weekly);
      await tapText(t, 'Continue to cart');
      await tapText(t, 'Proceed to checkout');
      await tapText(t, 'Place order', ms: 1500);
      await tapText(t, 'Confirm & Place Order', ms: 2500);
      expect(app.subscriptions.length, subsBefore + 1);

      await tapText(t, 'Back to Home', ms: 1500);
      await tap(t, find.descendant(of: find.byType(TBottomNav), matching: find.text('Plans')), ms: 1500);
      expect(find.text(app.subscriptions.first.title), findsWidgets);
      await unmount(t);
    });

    testWidgets('removing the last cart item asks first', (t) async {
      await launch(t, const CustomerShell());
      await openFirstKitchenMenu(t);
      await tap(t, find.byType(MealCard));
      await tap(t, find.textContaining(RegExp(r'^(Add to|Update) cart$')));
      await tap(t, find.textContaining('Choose plan'));
      await tapText(t, 'Continue to cart');
      await tap(t, find.bySemanticsLabel('Decrease'));
      expect(find.text('Empty your cart?'), findsOneWidget);
      await tapText(t, 'Cancel');
      expect(app.cart.isEmpty, isFalse);
      await tap(t, find.bySemanticsLabel('Decrease'));
      await tapText(t, 'Remove item');
      expect(app.cart.isEmpty, isTrue);
      expect(find.text('Your cart is empty'), findsOneWidget);
      await unmount(t);
    });

    testWidgets('kitchen detail: favourite toggles and Select Meals opens the menu', (t) async {
      await launch(t, const CustomerShell());
      await tap(t, find.byType(KitchenCard), ms: 1800);
      final before = Set<String>.of(app.favorites);
      await tap(t, find.byType(FavoriteButton).first);
      expect(app.favorites, isNot(equals(before)));
      await tapText(t, 'Select Meals', ms: 1200);
      expect(find.text('Select Meals'), findsWidgets);
      expect(app.cart.kitchen, isNotNull);
      await unmount(t);
    });
  });

  group('Orders', () {
    testWidgets('past orders: rate and reorder', (t) async {
      await launch(t, const CustomerShell(initialTab: 1));
      await tapText(t, 'Past');
      final reviews = app.myReviews.length;
      await tapText(t, 'Rate order');
      await tap(t, find.bySemanticsLabel('4 stars'));
      await tapText(t, 'Submit Review', ms: 1200);
      expect(app.myReviews.length, reviews + 1);
      expect(app.myReviews.first.rating, 4);

      await tapText(t, 'Reorder', ms: 1200);
      expect(find.byType(CartScreen), findsOneWidget);
      expect(app.cart.isEmpty, isFalse);
      await unmount(t);
    });
  });

  group('Subscriptions', () {
    testWidgets('hold a plan, then resume it', (t) async {
      await launch(t, const CustomerShell(initialTab: 2));
      final id = app.subscriptions.firstWhere((s) => s.status == SubStatus.active).id;
      await tapText(t, 'Hold');
      await tapText(t, 'Confirm Hold Dates', ms: 2500);
      expect(app.subscriptions.firstWhere((s) => s.id == id).status, SubStatus.onHold);
      final resumeButtons = find.text('Resume Now');
      expect(resumeButtons, findsWidgets);
      await tap(t, resumeButtons, ms: 900);
      await tapText(t, 'Resume plan', ms: 1200);
      final active = app.subscriptions.where((s) => s.status == SubStatus.active).map((s) => s.id);
      expect(active, isNotEmpty);
      await unmount(t);
    });
  });

  group('Profile', () {
    testWidgets('addresses: validate, add, delete', (t) async {
      await launch(t, const ManageAddressesScreen());
      final n = app.addresses.length;
      await tapText(t, 'Add new address');
      await t.enterText(find.descendant(of: find.byType(BottomSheet), matching: find.byType(TextFormField)).first, 'Short');
      await tapText(t, 'Save Address');
      expect(find.text('Enter the full address with pincode'), findsOneWidget);
      await t.enterText(find.descendant(of: find.byType(BottomSheet), matching: find.byType(TextFormField)).first, 'Flat 2B, Lake View Apts, HSR Layout, Bengaluru 560102');
      await tapText(t, 'Hostel');
      await tapText(t, 'Save Address');
      expect(app.addresses.length, n + 1);
      expect(app.addresses.last.label, 'Hostel');

      await tap(t, find.text('Delete').last);
      await tap(t, find.descendant(of: find.byType(Dialog), matching: find.text('Delete')));
      expect(app.addresses.length, n);
      await unmount(t);
    });

    testWidgets('address phone must be a valid mobile number', (t) async {
      await launch(t, const ManageAddressesScreen());
      await tapText(t, 'Add new address');
      final fields = find.descendant(of: find.byType(BottomSheet), matching: find.byType(TextFormField));
      await t.enterText(fields.at(0), 'Flat 2B, Lake View Apts, HSR Layout, Bengaluru 560102');
      await t.enterText(fields.at(1), 'abc');
      final n = app.addresses.length;
      await tapText(t, 'Save Address');
      expect(app.addresses.length, n, reason: 'an invalid phone must not be saved');
      await unmount(t);
    });

    testWidgets('notifications: mark all read', (t) async {
      await launch(t, const CustomerShell(initialTab: 3));
      expect(app.unreadCount, greaterThan(0));
      await tapText(t, 'Mark all read');
      expect(app.unreadCount, 0);
      await unmount(t);
    });
  });

  group('Navigation & resilience', () {
    testWidgets('Android back on another tab returns to Home instead of closing', (t) async {
      await launch(t, const CustomerShell(initialTab: 1));
      expect(navIndex(t), 1);
      await t.binding.handlePopRoute();
      await settle(t, 600);
      expect(navIndex(t), 0);
      await unmount(t);
    });

    testWidgets('error state recovers with Try again', (t) async {
      await launch(t, const CustomerShell(), scenario: DemoScenario.error);
      expect(find.text('Try again'), findsWidgets);
      app.scenario = DemoScenario.normal;
      await tapText(t, 'Try again', ms: 1500);
      await reveal(t, find.byType(KitchenCard));
      expect(find.byType(KitchenCard), findsWidgets);
      await unmount(t);
    });
  });

  group('UX refinements', () {
    testWidgets('switching kitchens asks before clearing the cart', (t) async {
      await launch(t, const KitchenDetailScreen(kitchenId: 'amma'));
      final meera = kitchenById('meera');
      app.startCart(meera);
      app.setLineQty(app.cart.slots.first, meera.meals.first, 2);
      await settle(t, 300);

      await tapText(t, 'Select Meals');
      expect(find.text('Start a new cart?'), findsOneWidget);
      await tapText(t, 'Cancel');
      expect(app.cart.kitchen!.id, 'meera', reason: 'cancelling keeps the old cart');
      expect(app.cart.isEmpty, isFalse);

      await tapText(t, 'Select Meals');
      await tapText(t, 'Start new cart', ms: 1200);
      expect(app.cart.kitchen!.id, 'amma');
      expect(find.byType(MenuScreen), findsOneWidget);
      await unmount(t);
    });

    testWidgets('search: grouped results, meal result opens its sheet, query is remembered', (t) async {
      await launch(t, const SearchScreen());
      await t.enterText(find.byType(TextField).first, 'Thali');
      await t.testTextInput.receiveAction(TextInputAction.search);
      await settle(t);
      expect(find.text('Meals'), findsOneWidget);
      expect(app.recentSearches.first, 'Thali');

      await tap(t, find.byType(TCard), ms: 1800);
      expect(find.byType(MenuScreen), findsOneWidget);
      expect(find.textContaining("What's in your tiffin"), findsOneWidget, reason: 'meal sheet opens on arrival');
      await unmount(t);
    });

    testWidgets('search: no results offers a way out, recent search can be removed', (t) async {
      await launch(t, const SearchScreen());
      final first = app.recentSearches.first;
      await tap(t, find.byTooltip('Remove $first from recent searches'));
      expect(app.recentSearches.contains(first), isFalse);

      await t.enterText(find.byType(TextField).first, 'zzqx');
      await t.testTextInput.receiveAction(TextInputAction.search);
      await settle(t);
      expect(find.text('No results for "zzqx"'), findsOneWidget);
      await tapText(t, 'Clear search');
      expect(find.text('Browse by type'), findsOneWidget);
      await unmount(t);
    });

    testWidgets('Home filters the feed in place and the choice carries to the kitchen list', (t) async {
      await launch(t, const CustomerShell());
      await tap(t, find.bySemanticsLabel('Filter and sort'));
      await tapText(t, 'Highest Rated');
      await tap(t, find.textContaining(RegExp(r'^Show \d+ kitchens?$')), ms: 1500);
      expect(app.kitchenFilter.sort, 'Highest Rated');
      expect(find.byType(KitchenListingScreen), findsNothing, reason: 'stays on Home');
      expect(find.bySemanticsLabel(RegExp(r'Filter and sort, \d+ active')), findsOneWidget);

      app.update(() => app.kitchenFilter = const KitchenFilter(cuisines: {'Nowhere'}));
      await settle(t, 600);
      await tapText(t, 'Clear filters');
      expect(app.kitchenFilter.activeCount, 0);
      await unmount(t);
    });

    testWidgets('ADD on a kitchen page fills the viewed slot; the cart bar follows to Home and opens the cart', (t) async {
      await launch(t, const CustomerShell());
      expect(find.text('View cart'), findsNothing, reason: 'no bar for an empty cart');
      await tap(t, find.byType(KitchenCard), ms: 1800);
      await tap(t, find.bySemanticsLabel('Add to cart'));
      expect(app.cart.itemCount, 1);
      await tap(t, find.bySemanticsLabel('Increase'));
      expect(app.cart.itemCount, 2);
      expect(app.cart.slots.length, 1);
      expect(find.text('View cart'), findsOneWidget);

      await t.binding.handlePopRoute();
      await settle(t);
      expect(find.byType(CustomerShell), findsOneWidget);
      await tapText(t, 'View cart');
      expect(find.byType(CartScreen), findsOneWidget);
      await unmount(t);
    });

    testWidgets('ADD on another kitchen asks before replacing the cart', (t) async {
      await launch(t, const KitchenDetailScreen(kitchenId: 'amma'));
      final meera = kitchenById('meera');
      app.startCart(meera);
      app.setMenuQty(MealSlot.lunch, meera.meals.first, 2);
      await settle(t, 300);
      await tap(t, find.bySemanticsLabel('Add to cart'));
      expect(find.text('Start a new cart?'), findsOneWidget);
      await tapText(t, 'Cancel');
      expect(app.cart.kitchen!.id, 'meera');
      expect(app.cart.itemCount, 2);
      await unmount(t);
    });

    testWidgets('changing the address from the cart comes back to the cart', (t) async {
      await launch(t, const CartScreen());
      final k = kitchenById('amma');
      app.startCart(k);
      app.setMenuQty(MealSlot.lunch, k.meals.first, 1);
      await settle(t, 300);
      expect(find.text('Deliver to Home'), findsOneWidget);
      await tap(t, find.descendant(of: find.byType(StickyBar), matching: find.text('Change')));
      await tapText(t, 'Office');
      await tapText(t, 'Deliver here');
      expect(find.byType(CartScreen), findsOneWidget);
      expect(find.text('Deliver to Office'), findsOneWidget);
      expect(app.deliveryAddress!.label, 'Office');
      await unmount(t);
    });

    testWidgets('order failure: sheet says nothing was charged, keeps the cart, retry succeeds', (t) async {
      await launch(t, const CheckoutScreen());
      final k = kitchenById('amma');
      app.startCart(k);
      app.setLineQty(app.cart.slots.first, k.meals.first, 1);
      app.deliveryAddress = app.addresses.first;
      await t.pumpWidget(TifboxApp(state: app, partner: partner, home: const CheckoutScreen()));
      await settle(t, 600);

      app.scenario = DemoScenario.error;
      await tapText(t, 'Place order', ms: 1200);
      await tapText(t, 'Confirm & Place Order', ms: 1500);
      expect(find.text("Order wasn't placed"), findsOneWidget);
      expect(find.text('Nothing was charged'), findsOneWidget);
      expect(app.cart.isEmpty, isFalse);
      expect(app.orders.where((o) => o.placedAt == 'Just now'), isEmpty);

      app.scenario = DemoScenario.normal;
      await tapText(t, 'Try again', ms: 2500);
      expect(find.text('Order Confirmed!'), findsOneWidget);
      await unmount(t);
    });

    testWidgets('reduced motion: screens render still (no looping shimmer) and work', (t) async {
      t.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await launch(t, const CustomerShell());
      await t.pump(const Duration(milliseconds: 100));
      expect(t.binding.hasScheduledFrame, isFalse, reason: 'nothing animates while idle');
      await openFirstKitchenMenu(t);
      expect(find.byType(MenuScreen), findsOneWidget);
      await unmount(t);
    });
  });

  group('Delivery partner', () {
    testWidgets('accept an assigned order, then reject the other', (t) async {
      await launch(t, const PartnerShell(initialTab: 2));
      final assigned = partner.assigned.length;
      expect(assigned, greaterThan(1));
      await tapText(t, 'Accept Order', ms: 1200);
      expect(partner.assigned.length, assigned - 1);
      await tapText(t, 'Reject', ms: 1200);
      if (find.byType(Dialog).evaluate().isNotEmpty) {
        await tap(t, find.descendant(of: find.byType(Dialog), matching: find.text('Reject')), ms: 1200);
      }
      expect(partner.assigned.length, assigned - 2);
      await unmount(t);
    });

    testWidgets('pickup needs every checklist item before the slider works', (t) async {
      await launch(t, const PickupDetailsScreen(id: 'd2'));
      await slide(t);
      expect(partner.byId('d2').status, isNot(DeliveryStatus.pickedUp));
      final boxes = find.byType(TCheckTile);
      for (var i = 0; i < boxes.evaluate().length; i++) {
        await tap(t, boxes.at(i), ms: 200);
      }
      await slide(t);
      expect(partner.byId('d2').status, DeliveryStatus.pickedUp);
      await unmount(t);
    });

    testWidgets('COD collection: short cash is refused, exact cash completes delivery', (t) async {
      await launch(t, const DeliveryDetailsScreen(id: 'd1'));
      final d = partner.byId('d1');
      await tapText(t, "I've Arrived");
      await tapText(t, 'Collect ${rupees(d.cod)} Cash', ms: 1200);
      expect(find.byType(CodCollectionScreen), findsOneWidget);
      final field = find.byType(TextField).first;
      await t.enterText(field, '${d.cod - 50}');
      await settle(t, 300);
      await slide(t, ms: 1500);
      expect(partner.byId('d1').status, isNot(DeliveryStatus.delivered), reason: 'cannot complete with less cash than due');

      await t.enterText(field, '${d.cod}');
      await settle(t, 300);
      await slide(t, ms: 2500);
      expect(partner.byId('d1').status, DeliveryStatus.delivered);
      expect(find.byType(CodCollectionScreen), findsNothing);
      expect(partner.codCollected, greaterThanOrEqualTo(d.cod));
      await unmount(t);
    });
  });

  testWidgets('Style gallery: every tab renders top to bottom', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final s = AppState();
    final p = PartnerState();
    await t.pumpWidget(TifboxApp(state: s, partner: p, home: buildDevScreen('design-system', s, p)!));
    await settle(t, 600);
    for (final tab in ['Foundations', 'Controls', 'Content', 'Feedback', 'Motion']) {
      await t.tap(find.widgetWithText(Tab, tab), warnIfMissed: false);
      await settle(t, 700);
      for (var i = 0; i < 12; i++) {
        await t.drag(find.byType(ListView).first, const Offset(0, -350), warnIfMissed: false);
        await t.pump(const Duration(milliseconds: 200));
        expect(t.takeException(), isNull, reason: '$tab, scroll $i');
      }
      if (tab == 'Content') expect(find.text('Bottom navigation'), findsWidgets);
    }
    await unmount(t);
  });
}
