// End-to-end customer and partner journeys, driven through the real screens
// (tap, type, swipe, system back) and checked against app state.
//
// Scope: the app's own screens and state over the demo Api. The Supabase calls
// are covered by live_api_test.dart, the database functions by
// supabase/tests/customer_journey_test.sql.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tifbox/core/widgets/buttons.dart';
import 'package:tifbox/core/widgets/controls.dart';
import 'package:tifbox/core/widgets/layout.dart';
import 'package:tifbox/core/widgets/map.dart';
import 'package:tifbox/core/widgets/slide_confirm.dart';
import 'package:tifbox/customer/screens/auth_screens.dart';
import 'package:tifbox/customer/screens/kitchen_detail_screen.dart';
import 'package:tifbox/customer/screens/kitchen_screens.dart';
import 'package:tifbox/customer/screens/order_screens.dart' show TrackingScreen;
import 'package:tifbox/customer/screens/journey_screen.dart';
import 'package:tifbox/customer/screens/profile_screens.dart';
import 'package:tifbox/customer/screens/shell.dart';
import 'package:tifbox/customer/screens/start_screens.dart';
import 'package:tifbox/customer/screens/upi_payment_screen.dart';
import 'package:tifbox/customer/widgets/kitchen_cards.dart';
import 'package:tifbox/customer/widgets/location_picker.dart';
import 'package:tifbox/core/tokens.dart';
import 'package:tifbox/data/app_state.dart';
import 'package:tifbox/data/mock_data.dart' show demoCategories, demoPlans, kitchenById;
import 'package:tifbox/data/models.dart';
import 'package:tifbox/data/places.dart';
import 'package:tifbox/dev/screen_catalog.dart';
import 'package:tifbox/main.dart';
import 'package:tifbox/partner/partner_app.dart';
import 'package:tifbox/kitchen/kitchen_app.dart';
import 'package:tifbox/kitchen/kitchen_holds.dart';
import 'package:tifbox/kitchen/kitchen_people.dart';
import 'package:tifbox/kitchen/kitchen_setup.dart';
import 'package:tifbox/kitchen/kitchen_state.dart';
import 'package:tifbox/partner/partner_state.dart';
import 'package:tifbox/staff/staff_meal.dart';
import 'package:tifbox/staff/staff_ui.dart';

import 'support.dart';

late AppState app;
late PartnerState partner;

Future<void> launch(WidgetTester t, Widget home, {bool loggedIn = true, DemoScenario scenario = DemoScenario.normal, Api Function(AppState)? api}) async {
  t.view.physicalSize = const Size(390, 844);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  app = AppState(api: api)
    ..loggedIn = loggedIn
    ..scenario = scenario;
  partner = PartnerState()..loggedIn = loggedIn;
  await t.pumpWidget(TifboxApp(state: app, partner: partner, home: home));
  await settle(t);
}

/// Pumps in 100 ms steps (pumpAndSettle never settles: shimmer, pulse dots
/// animate forever).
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

JourneyStep get step => app.journey.step;

/// The kitchen is closed on the day after tomorrow.
class _ClosedDay extends Api {
  _ClosedDay(super.state);
  static DateTime get day => dateOnly(indiaNow().add(const Duration(days: 2)));
  @override
  Future<KitchenRules> kitchenRules(Kitchen k) async => KitchenRules(breaks: [KitchenBreak(day, day, const {MealSlot.lunch, MealSlot.dinner})]);
}

class _MealOff extends Api {
  _MealOff(super.state);
  @override
  Future<List<MealCategory>> mealCategories(Kitchen k) async => [for (final c in demoCategories(k)) if (c.type != ThaliType.office) c];
}

/// Kitchen → meal → plan, from step 2, stopping on the plan step.
Future<void> choosePlan(WidgetTester t, String plan) async {
  await tapText(t, 'Select kitchen');
  await tapText(t, 'Continue', ms: 1500);
  expect(step, JourneyStep.category);
  await tap(t, find.text('Office Thali'));
  await tapText(t, 'Continue', ms: 1500);
  expect(step, JourneyStep.plan);
  await tapText(t, plan, ms: 1200);
}

/// Puts the app on the payment step with everything chosen.
void fillJourney() {
  final k = kitchenById('amma');
  app.pickKitchen(k);
  app.pickCategory(demoCategories(k)[1]);
  app.pickPlan(demoPlans(k, ThaliType.office)[2]);
  app.pickStart(indiaNow().add(const Duration(days: 1)));
  app.goToStep(JourneyStep.payment);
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
    /// Types a number and asks for the code.
    Future<void> askCode(WidgetTester t, String number) async {
      await t.enterText(find.byType(TextFormField).first, number);
      await tapText(t, 'Send code', ms: 1800);
    }

    testWidgets('sign-in is a mobile number and nothing else', (t) async {
      await launch(t, const LoginScreen(), loggedIn: false);
      expect(find.byType(TextFormField), findsOneWidget);
      expect(find.textContaining(RegExp('password|email|username', caseSensitive: false)), findsNothing);
      await tapText(t, 'Send code');
      expect(find.text('Enter the mobile number'), findsOneWidget);
      for (final bad in ['12345', '5876543210', '1111111111']) {
        await askCode(t, bad);
        expect(find.text('Enter a valid 10-digit mobile number'), findsOneWidget, reason: bad);
      }
      expect(find.byType(OtpScreen), findsNothing);
      await unmount(t);
    });

    testWidgets('a returning customer signs in with a pasted number and the code, without giving a name again', (t) async {
      await launch(t, const LoginScreen(), loggedIn: false);
      await askCode(t, '+91 98765 43210');
      expect(find.byType(OtpScreen), findsOneWidget);
      await t.enterText(find.byType(TextField).first, '482913');
      await settle(t, 1500);
      expect(app.loggedIn, isFalse);
      expect(find.textContaining('You have 4 tries left'), findsOneWidget);
      await tapText(t, 'Fill in', ms: 3500);
      expect(app.loggedIn, isTrue);
      expect(app.userName, 'Aarav Sharma');
      expect(find.byType(NameScreen), findsNothing);
      expect(find.byType(JourneyScreen), findsOneWidget);
      expect(step, JourneyStep.location);
      await unmount(t);
    });

    testWidgets('a new number must give a real name before anything else, once', (t) async {
      await launch(t, const LoginScreen(), loggedIn: false);
      await askCode(t, '9811122233');
      await t.enterText(find.byType(TextField).first, demoOtp);
      await settle(t, 3500);
      expect(find.byType(NameScreen), findsOneWidget);
      expect(find.byTooltip('Back'), findsNothing);
      await tapText(t, 'Save and continue');
      expect(find.text('Enter the full name'), findsOneWidget);
      await t.enterText(find.byType(TextFormField).first, 'R2D2');
      await tapText(t, 'Save and continue');
      expect(find.text('Use letters only'), findsOneWidget);
      await t.enterText(find.byType(TextFormField).first, '  Priya   Menon ');
      await tapText(t, 'Save and continue', ms: 2500);
      expect(app.userName, 'Priya Menon');
      expect(app.phone, '+91 98111 22233');
      expect(find.byType(JourneyScreen), findsOneWidget);
      // The same number again is the same account.
      unawaited(app.logout().then((_) => app.api.verifyOtp('9811122233', demoOtp)));
      await settle(t, 3000);
      expect(app.needsName, isFalse);
      await unmount(t);
    });

    testWidgets('five wrong codes close the code; a new one can be asked for after a minute', (t) async {
      await launch(t, const LoginScreen(), loggedIn: false);
      await askCode(t, '9811122244');
      expect(find.textContaining('Send again in'), findsOneWidget);
      for (var i = 0; i < 5; i++) {
        await t.enterText(find.byType(TextField).first, '00000$i');
        await settle(t, 1200);
      }
      expect(find.text('Too many wrong codes. Please ask for a new one.'), findsOneWidget);
      await t.enterText(find.byType(TextField).first, demoOtp);
      await settle(t, 2500);
      expect(app.loggedIn, isFalse, reason: 'the right code no longer works either');
      await unmount(t);
    });

    testWidgets('logout asks for confirmation and returns to sign-in', (t) async {
      await launch(t, const CustomerShell(initialTab: 4));
      await tapText(t, 'Log Out');
      await tap(t, find.descendant(of: find.byType(Dialog), matching: find.text('Log Out')), ms: 1500);
      expect(app.loggedIn, isFalse);
      expect(find.byType(LoginScreen), findsOneWidget);
      await unmount(t);
    });
  });

  group('Order journey', () {
    testWidgets('loader → splash → sign-in when signed out', (t) async {
      await launch(t, const LoaderScreen(), loggedIn: false);
      await settle(t, 2500);
      expect(find.byType(LoginScreen), findsOneWidget);
      await unmount(t);
    });

    testWidgets('location → kitchen → meal → plan → payment → success → my orders', (t) async {
      await launch(t, const JourneyScreen());
      final (orders, subs) = (app.orders.length, app.subscriptions.length);
      expect(step, JourneyStep.location);
      expect(find.textContaining(RegExp(r'^STEP \d')), findsNothing);
      expect(find.textContaining('kitchens within 5 km'), findsWidgets);
      await tapText(t, 'Continue', ms: 1800);
      expect(step, JourneyStep.kitchen);
      await choosePlan(t, 'Weekly Two Time');
      expect(app.journey.slots, {MealSlot.lunch, MealSlot.dinner});

      // The button leads to what is missing, then explains it.
      await tapText(t, 'Choose a start date');
      expect(find.text('Tomorrow').hitTestable(), findsOneWidget);
      expect(find.text('Pick a date'), findsNothing);
      await tapText(t, 'Choose a start date');
      expect(find.text('Pick a date'), findsOneWidget);
      expect(step, JourneyStep.plan);
      await tapText(t, 'Tomorrow');
      await tapText(t, 'Continue', ms: 1500);
      expect(step, JourneyStep.payment);
      expect(find.text('Cash on Delivery'), findsWidgets);
      final price = app.journey.plan!.price;

      await tapText(t, 'Place order', ms: 2500);
      expect(find.text('Order placed!'), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
      expect((app.orders.length, app.subscriptions.length), (orders + 1, subs + 1));
      expect(app.orders.first.total, price);
      expect(app.orders.first.pay, PayState.due);
      expect(find.textContaining(app.orders.first.ref), findsWidgets);

      await tapText(t, 'View my orders', ms: 1800);
      expect(navIndex(t), 1);
      await unmount(t);
    });

    testWidgets('UPI: order, pay, send the number and screenshot, get a refusal, send again', (t) async {
      await launch(t, const JourneyScreen());
      fillJourney();
      await settle(t, 1000);
      await tapText(t, 'UPI');
      expect(app.journey.payBy, PayBy.upi);
      await tapText(t, 'Place order', ms: 2500);
      expect(find.text('One step left'), findsOneWidget);
      final id = app.orders.first.id;
      expect(app.orders.first.waitsForUpi, isTrue);
      await tapText(t, 'Pay ${rupees(app.orders.first.total)} by UPI', ms: 1500);
      expect(find.text('demo.kitchen@upi'), findsOneWidget);
      await tapText(t, 'Send to the kitchen');
      expect(find.text('Enter all 12 digits'), findsOneWidget);
      expect(find.text('Choose the screenshot of your payment'), findsOneWidget);
      expect(app.orders.first.pay, PayState.due, reason: 'nothing was sent');

      app.demoRefusal = 'The amount is not right';
      Future<({Uint8List bytes, String type})?> pick(BuildContext c, {required String title, String? subtitle, bool camera = true}) async => (bytes: Uint8List.fromList([0xFF, 0xD8, 0, 0, 0]), type: 'image/jpeg');
      await unmount(t);
      await t.pumpWidget(TifboxApp(state: app, partner: partner, home: UpiPaymentScreen(orderId: id, pick: pick)));
      await settle(t, 1500);
      expect(find.textContaining('The amount is not right'), findsOneWidget);
      await t.enterText(find.byType(TextFormField), '1234 5678 90123');
      await tapText(t, 'Add the screenshot');
      expect(find.text('Screenshot added'), findsOneWidget);
      await tapText(t, 'Send to the kitchen', ms: 2500);
      expect(find.text('The kitchen is checking your payment'), findsOneWidget);
      expect(app.orders.first.pay, PayState.checking);
      await unmount(t);
    });

    testWidgets('UPI: cash at the door instead, and never for two kitchens', (t) async {
      await launch(t, const JourneyScreen());
      fillJourney();
      app.payBy(PayBy.upi);
      app.recordDemoOrder('upi');
      await unmount(t);
      await t.pumpWidget(TifboxApp(state: app, partner: partner, home: const UpiPaymentScreen(orderId: 'upi')));
      await settle(t, 1500);
      await tapText(t, 'Pay in cash at the door instead');
      await tapText(t, 'Pay in cash', ms: 2500);
      expect((app.orders.first.upi, app.orders.first.payLabel), (false, 'COD'));
      await unmount(t);

      app.pickOther(OtherDelivery(slot: MealSlot.dinner, address: app.addresses.last, kitchen: kitchenById('meera')));
      app.goToStep(JourneyStep.payment);
      await t.pumpWidget(TifboxApp(state: app, partner: partner, home: const JourneyScreen()));
      await settle(t, 1500);
      expect(find.text('Pay the delivery partner in cash.'), findsOneWidget);
      expect(find.text('UPI is not possible when two kitchens cook for you.'), findsOneWidget);
      await unmount(t);
    });

    testWidgets('an offer code and wallet credit lower the cash to pay', (t) async {
      await launch(t, const JourneyScreen());
      fillJourney();
      app.goToStep(JourneyStep.payment);
      await settle(t, 1000);
      final price = app.journey.plan!.price;
      await t.ensureVisible(find.text('Apply code'));
      await t.enterText(find.byType(TextField).first, 'WRONG');
      await tapText(t, 'Apply code', ms: 1000);
      expect(find.textContaining("We don't know that code"), findsOneWidget);
      await t.enterText(find.byType(TextField).first, 'demo50');
      await tapText(t, 'Apply code', ms: 1000);
      expect(find.text('Offer DEMO50'), findsOneWidget);
      await tapText(t, 'Use wallet credit');
      expect(app.cashDue, price - 50 - 120);
      await tapText(t, 'Place order', ms: 2500);
      expect(app.orders.first.total, price - 170);
      expect((app.orders.first.discount, app.orders.first.walletUsed, app.walletBalance), (50, 120, 0));
      await unmount(t);
    });

    testWidgets('one-time plan: slot is required, custom date works, success opens My Subscriptions', (t) async {
      await launch(t, const JourneyScreen());
      await tapText(t, 'Continue', ms: 1800);
      await choosePlan(t, 'Monthly One Time');
      await tapText(t, 'Custom');
      final day = dateOnly(indiaNow());
      final third = DateTime(day.year, day.month, day.day + 3);
      await tap(t, find.bySemanticsLabel(friendlyDate(third)));
      expect(app.journey.start, third);
      await tapText(t, 'Choose a time slot');
      await tapText(t, 'Choose a time slot');
      expect(find.text('Pick a time slot'), findsOneWidget);
      await tapText(t, 'Dinner');
      await tapText(t, 'Continue', ms: 1500);
      await tapText(t, 'Place order', ms: 2500);
      await tapText(t, 'View my subscriptions', ms: 1800);
      expect(navIndex(t), 2);
      expect(find.text('Monthly One Time'), findsWidgets);
      await unmount(t);
    });

    testWidgets('system back walks the steps and keeps choices; payment can change any of them', (t) async {
      await launch(t, const JourneyScreen());
      fillJourney();
      await settle(t);
      for (final s in [JourneyStep.plan, JourneyStep.category, JourneyStep.kitchen, JourneyStep.location]) {
        await t.binding.handlePopRoute();
        await settle(t, 1000);
        expect(step, s);
      }
      expect(app.journey.scheduled, isTrue);
      app.goToStep(JourneyStep.payment);
      await settle(t);
      await tap(t, find.bySemanticsLabel('Change Kitchen'));
      expect(step, JourneyStep.kitchen);
      expect(find.text('Selected'), findsOneWidget, reason: 'the choice is still shown');
      await unmount(t);
    });

    testWidgets('payment: network failure explains itself, and the retry places one order', (t) async {
      await launch(t, const JourneyScreen());
      fillJourney();
      await settle(t);
      final n = app.orders.length;
      app.scenario = DemoScenario.error;
      await tapText(t, 'Place order', ms: 1500);
      expect(find.text("We couldn't confirm your order"), findsOneWidget);
      final id = app.journey.requestId;
      expect(id, isNotNull);
      app.scenario = DemoScenario.normal;
      await tapText(t, 'Try again', ms: 2500);
      expect(find.text('Order placed!'), findsOneWidget);
      expect(app.orders.length, n + 1);
      expect(app.orders.first.id, id);
      await unmount(t);
    });

    testWidgets('payment: a quick double tap places one order', (t) async {
      await launch(t, const JourneyScreen());
      fillJourney();
      await settle(t);
      final n = app.orders.length;
      final at = t.getCenter(find.text('Place order'));
      await t.tapAt(at);
      await t.tapAt(at);
      await settle(t, 2500);
      expect(app.orders.length, n + 1);
      await unmount(t);
    });

    testWidgets('payment: asks for a mobile number when the account has none', (t) async {
      await launch(t, const CustomerShell());
      app.phone = '';
      fillJourney();
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(TifboxApp(state: app, partner: partner, home: const JourneyScreen()));
      await settle(t);
      await tapText(t, 'Place order');
      expect(find.text('Enter the mobile number'), findsOneWidget);
      await t.enterText(find.byType(TextFormField).first, '9876501234');
      await tapText(t, 'Place order', ms: 3000);
      expect(find.text('Order placed!'), findsOneWidget);
      expect(app.phone, '+91 98765 01234');
      await unmount(t);
    });

    testWidgets('schedule: a day on which the kitchen is closed cannot be the start', (t) async {
      await launch(t, const CustomerShell(), api: _ClosedDay.new);
      fillJourney();
      app.goToStep(JourneyStep.plan);
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(TifboxApp(state: app, partner: partner, home: const JourneyScreen()));
      await settle(t);
      await tapText(t, 'Custom');
      expect(find.textContaining('does not deliver on ${monthDay(_ClosedDay.day)}'), findsOneWidget);
      expect(find.bySemanticsLabel(friendlyDate(_ClosedDay.day)), findsNothing, reason: 'only dates that can be ordered are offered');
      expect(find.bySemanticsLabel(friendlyDate(DateTime(_ClosedDay.day.year, _ClosedDay.day.month, _ClosedDay.day.day + 1))), findsOneWidget);
      await unmount(t);
    });

    /// The plan step with a two-meal plan and, when [day] is given, a date.
    Future<void> planStep(WidgetTester t, {int plan = 2, int? day, MealSlot? slot, void Function()? before}) async {
      await launch(t, const CustomerShell());
      before?.call();
      final k = kitchenById('amma');
      app.pickKitchen(k);
      app.pickCategory(demoCategories(k)[1]);
      app.pickPlan(demoPlans(k, ThaliType.office)[plan]);
      if (slot != null) app.pickSlot(slot);
      if (day != null) app.pickStart(dateOnly(indiaNow()).add(Duration(days: day, hours: 1)));
      app.journey.step = JourneyStep.plan;
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(TifboxApp(state: app, partner: partner, home: const JourneyScreen()));
      await settle(t);
    }

    Address office() => app.addresses.firstWhere((a) => a.id == 'office');
    DateTime inDays(int n) => dateOnly(dateOnly(indiaNow()).add(Duration(days: n, hours: 1)));
    const closedDinner = BookingRules(morningCutoff: 24 * 60, eveningCutoff: 0);

    testWidgets('two meals, one address: nothing extra to fill in', (t) async {
      await planStep(t, day: 1);
      await reveal(t, find.text('Same address for both'));
      expect(find.text('Lunch to Home'), findsOneWidget);
      expect(find.text('Dinner to Home'), findsOneWidget);
      await tapText(t, 'Continue', ms: 1500);
      await tapText(t, 'Place order', ms: 2500);
      expect(app.orders.first.deliveries, isEmpty);
      expect(app.orders.first.kitchenNames, app.orders.first.kitchen.name);
      await unmount(t);
    });

    testWidgets('one meal a day has no second address', (t) async {
      await planStep(t, plan: 1);
      expect(find.text('Same address for both'), findsNothing);
      await unmount(t);
    });

    testWidgets('second address that the first kitchen reaches: no kitchen is asked for', (t) async {
      await planStep(t, day: 1);
      await tapText(t, 'Same address for both');
      expect(find.text('Second address'), findsOneWidget);
      expect(find.text('Your lunch still goes to Home.'), findsOneWidget);
      expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('Home')), findsNothing, reason: 'the first address is not offered again');
      await tapText(t, 'Office', ms: 1800);
      expect(find.byType(BottomSheet), findsNothing);
      final o = app.journey.other!;
      expect((o.slot, o.address.id, o.kitchen.id), (MealSlot.dinner, 'office', 'amma'));
      expect(app.journey.start, inDays(1), reason: 'the date stays');
      await reveal(t, find.text('Dinner to Office'));
      await tapText(t, 'Continue', ms: 1500);
      expect(find.text('Lunch to'), findsOneWidget);
      expect(find.text('Dinner to'), findsOneWidget);
      await tapText(t, 'Place order', ms: 2500);
      expect(find.text('To Office'), findsOneWidget);
      final placed = app.orders.first;
      expect({for (final d in placed.deliveries) d.slot: d.address.label}, {MealSlot.lunch: 'Home', MealSlot.dinner: 'Office'});
      expect((placed.kitchenNames, placed.twoAddresses), (placed.kitchen.name, true));
      await unmount(t);
    });

    testWidgets('out of range: only kitchens that go there are offered, and the choice is confirmed', (t) async {
      await planStep(t, day: 1, before: () => app.demoReach = {'office': {'meera', 'annapurna', 'elena'}});
      await tapText(t, 'Same address for both');
      await tapText(t, 'Office', ms: 1800);
      final main = kitchenById('amma').name, meera = kitchenById('meera').name;
      expect(find.text('Choose a kitchen for dinner'), findsOneWidget);
      expect(find.text('$main does not deliver to Office'), findsOneWidget);
      expect(find.text('2 kitchens deliver to Office'), findsOneWidget, reason: 'one of the three cooks no dinner');
      expect(app.journey.other, isNull, reason: 'nothing changes before the customer confirms');
      final next = find.widgetWithText(TButton, 'Select a kitchen');
      expect(t.widget<TButton>(next).onPressed, isNull);
      await tapText(t, meera);
      await tapText(t, 'Confirm and continue');
      expect((app.journey.kitchen!.id, app.journey.other!.kitchen.id, app.journey.twoKitchens), ('amma', 'meera', true));
      await tapText(t, 'Continue', ms: 1500);
      expect(find.text('$main & $meera'), findsOneWidget);
      expect(find.textContaining('Cooked by $meera'), findsOneWidget);
      final price = app.journey.plan!.price;
      await tapText(t, 'Place order', ms: 2500);
      final o = app.orders.first;
      expect((o.total, app.subscriptions.first.total), (price, 14), reason: 'one price and one plan');
      expect({for (final d in o.deliveries) d.slot: d.kitchen!.id}, {MealSlot.lunch: 'amma', MealSlot.dinner: 'meera'});
      await unmount(t);
    });

    testWidgets('lunch can be the one that goes elsewhere, and the choice can be undone', (t) async {
      await planStep(t, before: () => app.demoReach = {'office': {'meera'}});
      await tapText(t, 'Same address for both');
      await t.tap(find.descendant(of: find.byType(BottomSheet), matching: find.text('Lunch')));
      await settle(t);
      expect(find.text('Your dinner still goes to Home.'), findsOneWidget);
      await tapText(t, 'Office', ms: 1800);
      await tapText(t, kitchenById('meera').name);
      await tapText(t, 'Confirm and continue');
      expect(app.journey.other!.slot, MealSlot.lunch);
      expect(app.addressFor(MealSlot.dinner).id, 'home');
      await tapText(t, 'Same address for both');
      expect(app.journey.other, isNull);
      await unmount(t);
    });

    testWidgets('no kitchen goes there: it says so, and another address can be tried', (t) async {
      await planStep(t, before: () => app.demoReach = {'office': {}});
      await tapText(t, 'Same address for both');
      await tapText(t, 'Office', ms: 1800);
      expect(find.text('No kitchen for Office'), findsOneWidget);
      expect(find.text('Add a new address'), findsOneWidget);
      expect(app.journey.other, isNull);
      await unmount(t);
    });

    testWidgets('saved second delivery is checked again, and lost loudly', (t) async {
      await planStep(t, day: 1);
      app.pickOther(OtherDelivery(slot: MealSlot.dinner, address: office(), kitchen: kitchenById('meera')));
      app.goToStep(JourneyStep.payment);
      app.demoReach = {'office': {'annapurna'}};
      unawaited(app.recheckJourney());
      await settle(t, 4000);
      expect(step, JourneyStep.plan);
      expect(app.journey.other, isNull);
      expect(find.textContaining('no longer delivers to Office'), findsOneWidget);
      await unmount(t);
    });

    testWidgets('dinner after its cut-off: the alert, and the next available date only when asked', (t) async {
      await planStep(t, plan: 1, slot: MealSlot.dinner, before: () => app.demoRules = closedDinner);
      await tapText(t, 'Today');
      expect(find.text('The order cut-off time for this meal has passed. Please select the next available delivery date or choose another preferred date.'), findsOneWidget);
      expect(find.text('Next available: Tomorrow.', findRichText: true), findsNothing);
      expect(find.textContaining('Next available: Tomorrow.'), findsOneWidget);
      expect((app.journey.start, app.journey.slots.single), (null, MealSlot.dinner), reason: 'nothing moved');
      await tapText(t, 'Select Next Available Date');
      expect((app.journey.start, app.journey.slots.single), (inDays(1), MealSlot.dinner));
      await unmount(t);
    });

    testWidgets('a meal that is closed for the chosen date is never swapped for the other one', (t) async {
      await planStep(t, plan: 1, day: 0, before: () => app.demoRules = closedDinner);
      await tapText(t, 'Dinner');
      expect(find.text('Dinner for today is closed'), findsOneWidget);
      expect((app.journey.start, app.journey.slots.isEmpty), (inDays(0), true));
      await tapText(t, 'Choose Another Date');
      expect((app.journey.start, app.journey.slots.single), (null, MealSlot.dinner));
      await tap(t, find.bySemanticsLabel(friendlyDate(inDays(4))));
      expect(app.journey.start, inDays(4));
      await tapText(t, 'Continue', ms: 1500);
      expect(step, JourneyStep.payment);
      await tapText(t, 'Place order', ms: 2500);
      expect((app.orders.first.dateLabel, app.orders.first.slotsLabel), (friendlyDate(inDays(4)), 'Dinner'), reason: 'exactly the date and meal that were chosen');
      await unmount(t);
    });

    testWidgets('the cut-off passes while paying: no order, and the customer chooses again', (t) async {
      await planStep(t, plan: 1, day: 0, slot: MealSlot.dinner);
      await tapText(t, 'Continue', ms: 1500);
      expect(step, JourneyStep.payment);
      final n = app.orders.length;
      app.demoRules = closedDinner;
      app.recent.put('rules', closedDinner);
      await tapText(t, 'Place order', ms: 2500);
      expect((step, app.orders.length), (JourneyStep.plan, n));
      expect(find.text('Dinner for today is closed'), findsOneWidget);
      expect((app.journey.start, app.journey.slots.single), (null, MealSlot.dinner));
      await tapText(t, 'Select Next Available Date');
      await tapText(t, 'Continue', ms: 1500);
      await tapText(t, 'Place order', ms: 2500);
      expect((app.orders.length, app.orders.first.dateLabel), (n + 1, 'Tomorrow'));
      await unmount(t);
    });

    testWidgets('the second kitchen has its own cut-off and days off', (t) async {
      await planStep(t, day: 0, before: () {
        app.demoReach = {'office': {'meera'}};
        app.demoKitchenRules = {'meera': KitchenRules(cutoffs: const {MealSlot.dinner: 0}, weekdays: {MealSlot.dinner: {for (var d = 1; d <= 7; d++) if (d != inDays(1).weekday) d}})};
      });
      await tapText(t, 'Same address for both');
      await tapText(t, 'Office', ms: 1800);
      await tapText(t, kitchenById('meera').name);
      await tapText(t, 'Confirm and continue');
      expect(find.text('Dinner for today is closed'), findsOneWidget);
      expect(find.textContaining('Next available: ${friendlyDate(inDays(2))}.'), findsOneWidget, reason: 'tomorrow is its day off');
      await tapText(t, 'Select Next Available Date');
      expect(app.journey.start, inDays(2));
      await tapText(t, 'Tomorrow');
      expect(find.text('No dinner tomorrow'), findsOneWidget);
      await unmount(t);
    });

    testWidgets('location: detect, complete the address, continue', (t) async {
      await launch(t, const JourneyScreen());
      final n = app.addresses.length;
      await tapText(t, 'Detect current location', ms: 1800);
      expect(find.text('Add address'), findsOneWidget);
      await tapText(t, 'Save address');
      expect(find.text('Enter the flat, building and street'), findsOneWidget);
      await t.enterText(find.descendant(of: find.byType(BottomSheet), matching: find.byType(TextFormField)).first, 'Flat 4B, Maple Residency');
      await tapText(t, 'Save address', ms: 1800);
      expect(app.addresses.length, n + 1);
      expect(app.deliveryAddress!.line, 'Flat 4B, Maple Residency');
      expect(app.deliveryAddress!.hasPin, isTrue);
      await tapText(t, 'Continue', ms: 1500);
      expect(step, JourneyStep.kitchen);
      await unmount(t);
    });

    testWidgets('location: refused permission points to typing the area instead', (t) async {
      await launch(t, const JourneyScreen());
      (app.places as DemoPlaces).problem = LocationProblem.denied;
      await tapText(t, 'Detect current location', ms: 1500);
      expect(find.textContaining('Location permission was not given'), findsOneWidget);
      await unmount(t);
    });

    testWidgets('location: no kitchen in range blocks Continue and offers a wider search', (t) async {
      await launch(t, const JourneyScreen(), scenario: DemoScenario.empty);
      expect(find.text('No kitchen reaches this address yet'), findsOneWidget);
      await tapText(t, 'Continue');
      expect(step, JourneyStep.location);
      app.scenario = DemoScenario.normal;
      await tapText(t, 'Look within 10 km', ms: 1500);
      expect(app.radiusKm, 10);
      await tapText(t, 'Continue', ms: 1500);
      expect(step, JourneyStep.kitchen);
      await unmount(t);
    });

    testWidgets('kitchen search narrows the list and recovers from no match', (t) async {
      await launch(t, const CustomerShell());
      await tapText(t, 'Order now', ms: 1800);
      expect(step, JourneyStep.kitchen);
      await t.enterText(find.byType(TextField).first, 'zzz');
      await settle(t, 400);
      expect(find.text('No kitchen matches'), findsOneWidget);
      await tapText(t, 'Show all kitchens');
      expect(find.byType(SelectKitchenCard), findsWidgets);
      await unmount(t);
    });

    testWidgets('ordering from a kitchen page starts at its meals', (t) async {
      await launch(t, const CustomerShell());
      await tap(t, find.byType(KitchenCard), ms: 1800);
      final before = Set<String>.of(app.favorites);
      await tap(t, find.byType(FavoriteButton).first);
      expect(app.favorites, isNot(equals(before)));
      await tapText(t, 'Order from this kitchen', ms: 1800);
      expect(step, JourneyStep.category);
      expect(app.journey.kitchen, isNotNull);
      await tap(t, find.byTooltip('Close'));
      expect(find.byType(KitchenDetailScreen), findsOneWidget);
      await unmount(t);
    });

    testWidgets('tapping a meal on a kitchen page goes straight to its plans, through to the order', (t) async {
      await launch(t, const CustomerShell());
      await tap(t, find.byType(KitchenCard), ms: 1800);
      Finder meal(String name) => find.descendant(of: find.byType(MealCard), matching: find.text(name));
      await tap(t, meal('Office Thali'), ms: 1800);
      expect((step, app.journey.category!.type), (JourneyStep.plan, ThaliType.office));
      expect(find.text('Choose your meal'), findsNothing);
      expect(find.text('Choose your plan'), findsOneWidget);

      // Back returns to the kitchen page, by either way, and another meal can be tapped.
      await tap(t, find.byTooltip('Go back'), ms: 1500);
      expect(find.byType(JourneyScreen), findsNothing);
      expect(find.byType(KitchenDetailScreen), findsOneWidget);
      await tap(t, meal('Healthy Thali'), ms: 1800);
      expect((step, app.journey.category!.type), (JourneyStep.plan, ThaliType.healthy));
      await t.binding.handlePopRoute();
      await settle(t);
      expect(find.byType(JourneyScreen), findsNothing);

      // A plan already picked for a meal is kept when that meal is tapped again.
      await tap(t, meal('Healthy Thali'), ms: 1800);
      await tapText(t, 'Weekly Two Time', ms: 1200);
      await tapText(t, 'Tomorrow');
      await tap(t, find.byTooltip('Close'), ms: 1500);
      await tap(t, meal('Healthy Thali'), ms: 1800);
      expect(app.journey.plan?.title, 'Weekly Two Time');
      await tapText(t, 'Continue', ms: 1500);
      expect(step, JourneyStep.payment);
      await tapText(t, 'Place order', ms: 2500);
      expect(find.text('Order placed!'), findsOneWidget);
      expect(app.orders.first.lines.first.meal.type, ThaliType.healthy);
      await unmount(t);
    });

    testWidgets('a meal switched off since the page loaded offers no plans, and Back leads to the others', (t) async {
      await launch(t, const CustomerShell(), api: _MealOff.new);
      await tap(t, find.byType(KitchenCard), ms: 1800);
      await tap(t, find.descendant(of: find.byType(MealCard), matching: find.text('Office Thali')), ms: 1800);
      expect(find.text('No plans for this meal'), findsOneWidget);
      await tapText(t, 'Choose another meal', ms: 1500);
      expect(find.byType(JourneyScreen), findsNothing);
      expect(find.byType(KitchenDetailScreen), findsOneWidget);
      await unmount(t);
    });

    testWidgets('the meal can still be changed from the plan step', (t) async {
      await launch(t, const CustomerShell());
      await tap(t, find.byType(KitchenCard), ms: 1800);
      await tap(t, find.byType(MealCard), ms: 1800);
      await tapText(t, 'Change', ms: 1500);
      expect(step, JourneyStep.category);
      await tapText(t, 'Office Thali');
      await tapText(t, 'Continue', ms: 1500);
      expect((step, app.journey.category!.type), (JourneyStep.plan, ThaliType.office));
      await tap(t, find.byTooltip('Go back'), ms: 1500);
      expect(step, JourneyStep.category, reason: 'now the meal step was really visited');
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

      await tapText(t, 'Reorder', ms: 1800);
      expect(find.text('Choose your meal'), findsOneWidget, reason: 'the customer may want a different meal this time');
      expect(find.byType(JourneyScreen), findsOneWidget);
      expect(app.journey.kitchen, isNotNull);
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
      Finder field() => find.descendant(of: find.byType(BottomSheet), matching: find.byType(TextFormField)).first;
      await tapText(t, 'Add new address');
      await tapText(t, 'Save address');
      expect(find.text('Enter the flat, building and street'), findsOneWidget);
      expect(find.textContaining('Set the location first'), findsOneWidget);
      await t.enterText(field(), 'Flat 2B, Lake View Apts');
      await t.enterText(find.descendant(of: find.byType(LocationPicker), matching: find.byType(TextField)), 'Vaishali');
      await settle(t, 200);
      await tap(t, find.bySemanticsLabel('Search this area'), ms: 1500);
      await tap(t, find.descendant(of: find.byType(LocationPicker), matching: find.byType(TListTile)).at(1));
      await tapText(t, 'Hostel');
      await tapText(t, 'Save address', ms: 1200);
      expect(app.addresses.length, n + 1);
      expect(app.addresses.last.label, 'Hostel');
      expect(app.addresses.last.hasPin, isTrue);

      await tap(t, find.text('Delete').last);
      await tap(t, find.descendant(of: find.byType(Dialog), matching: find.text('Delete')));
      expect(app.addresses.length, n);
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

  group('Links', () {
    test('only known TIFBOX places are accepted', () {
      AppLink? at(String u) => AppLink.parse(Uri.parse(u));
      expect(at('https://tifbox.in/open/orders'), AppLink.orders);
      expect(at('https://www.tifbox.in/open'), AppLink.home);
      expect(at('/open/plans'), AppLink.plans);
      expect(at('tifbox://alerts'), AppLink.alerts);
      for (final bad in ['https://evil.test/open/orders', 'https://tifbox.in/admin', '/', 'tifbox://admin', 'https://tifbox.in/open/../admin']) {
        expect(at(bad), isNull, reason: bad);
      }
    });

    testWidgets('a link while the app is open closes other pages and switches tab', (t) async {
      await launch(t, const CustomerShell());
      Navigator.of(t.element(find.byType(CustomerShell))).push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen()));
      await settle(t, 800);
      await t.binding.handlePushRoute('/open/plans');
      await settle(t, 1200);
      expect(find.byType(SettingsScreen), findsNothing);
      expect(navIndex(t), 2);
      expect(app.pendingLink, isNull);
      await t.binding.handlePushRoute('tifbox://help');
      await settle(t, 1200);
      expect(find.byType(HelpSupportScreen), findsOneWidget);
      await unmount(t);
    });

    testWidgets('write to us sends a message and shows the reference', (t) async {
      await launch(t, const HelpSupportScreen());
      await tapText(t, 'Write to us', ms: 800);
      await tapText(t, 'Send message');
      expect(find.text('Please write a few more words'), findsOneWidget);
      await t.enterText(find.byType(TextField).last, 'My lunch arrived late today');
      await tapText(t, 'Send message', ms: 1200);
      expect(find.textContaining('DEMO1234'), findsOneWidget);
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
    testWidgets('search: grouped results, meal result starts an order, query is remembered', (t) async {
      await launch(t, const SearchScreen());
      await t.enterText(find.byType(TextField).first, 'Thali');
      await t.testTextInput.receiveAction(TextInputAction.search);
      await settle(t);
      expect(find.text('MEALS'), findsOneWidget);
      expect(app.recentSearches.first, 'Thali');

      await tap(t, find.byType(TCard), ms: 1800);
      expect((step, app.journey.category != null), (JourneyStep.plan, true));
      expect(find.text('Choose your plan'), findsOneWidget);
      await unmount(t);
    });

    testWidgets('map pin: dragging the map moves the address, and Confirm returns it', (t) async {
      Address? got;
      const start = Address(id: '', label: 'Home', line: 'Gaurav Path, Malviya Nagar', lat: 26.8530, lng: 75.8050);
      await launch(t, Builder(builder: (c) => Scaffold(body: TButton('Open map', onPressed: () async => got = await c.push<Address>(const MapPinScreen(start: start))))));
      await tapText(t, 'Open map');
      expect(find.text('Move the map to place the pin'), findsOneWidget);
      await t.drag(find.byType(TMap), const Offset(0, -160));
      await settle(t);
      await tapText(t, 'Confirm this spot');
      await settle(t);
      expect(got!.lat, lessThan(start.lat! - .0005), reason: 'the map moved up, so the pin points further south');
      expect(got!.lng, closeTo(start.lng!, .0005));
      await unmount(t);
    });

    testWidgets('tracking shows the kitchen and home on the map', (t) async {
      await launch(t, const TrackingScreen(orderId: 'TFB-8492'));
      expect(t.widget<TMap>(find.byType(TMap)).pins, hasLength(2));
      expect(find.text('© OpenStreetMap'), findsOneWidget);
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
      expect(find.text('BROWSE BY TYPE'), findsOneWidget);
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

    testWidgets('reduced motion: screens render still (no looping shimmer) and work', (t) async {
      t.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await launch(t, const CustomerShell());
      await t.pump(const Duration(milliseconds: 100));
      expect(t.binding.hasScheduledFrame, isFalse, reason: 'nothing animates while idle');
      await tapText(t, 'Order now', ms: 1800);
      expect(find.byType(JourneyScreen), findsOneWidget);
      await unmount(t);
    });
  });

  group('Rider', () {
    testWidgets('signs in with a code, refuses a wrong one', (t) async {
      await launch(t, const PartnerRoot(), loggedIn: false);
      await tapText(t, 'Sign in with a code');
      expect(find.textContaining('Enter your 10-digit mobile number first'), findsOneWidget);
      await t.enterText(find.byType(TextFormField).first, '9800011122');
      await tapText(t, 'Sign in with a code');
      await t.enterText(find.byType(EditableText).first, '000000');
      await settle(t);
      expect(partner.loggedIn, isFalse);
      await t.enterText(find.byType(EditableText).first, demoOtp);
      await settle(t);
      expect(find.byType(PartnerShell), findsOneWidget);
      await unmount(t);
    });

    testWidgets('pickup needs both checks before the slider works', (t) async {
      await launch(t, const PickupDetailsScreen(id: 'd2'));
      await slide(t);
      expect(partner.byId('d2')!.stage, MealStage.packed);
      for (var i = 0; i < 2; i++) {
        await tap(t, find.byType(TCheckTile).at(i), ms: 200);
      }
      await slide(t);
      expect(partner.byId('d2')!.stage, MealStage.onTheWay);
      expect(find.byType(DeliveryDetailsScreen), findsOneWidget);
      await unmount(t);
    });

    testWidgets('cash: short is refused, exact completes and takes the old box back', (t) async {
      await launch(t, const DeliveryDetailsScreen(id: 'd1'));
      final due = partner.byId('d1')!.due;
      await tapText(t, "I've arrived");
      await tapText(t, 'Collect ${rupees(due)} cash', ms: 1200);
      expect(find.byType(CodCollectionScreen), findsOneWidget);
      final field = find.byType(TextField).first;
      await t.enterText(field, '${due - 50}');
      await settle(t, 300);
      await slide(t, ms: 1500);
      expect(partner.byId('d1')!.stage, MealStage.onTheWay, reason: 'cannot complete with less cash than due');

      await t.enterText(field, '$due');
      await settle(t, 300);
      await slide(t, ms: 2500);
      expect(partner.byId('d1')!.stage, MealStage.delivered);
      expect(partner.byId('p2')!.stage, MealStage.boxBack);
      expect(find.text('Delivered!'), findsOneWidget);
      expect(partner.cashInHand, due);
      await unmount(t);
    });

    testWidgets('cash: the rest can stay due', (t) async {
      await launch(t, const DeliveryDetailsScreen(id: 'd1'));
      final due = partner.byId('d1')!.due;
      await tapText(t, "I've arrived");
      await tapText(t, 'Collect ${rupees(due)} cash', ms: 1200);
      await t.enterText(find.byType(TextField).first, '100');
      await settle(t, 300);
      await tapText(t, 'Customer pays the rest later');
      await slide(t, ms: 2500);
      expect(partner.byId('d1')!.stage, MealStage.delivered);
      expect(partner.byId('d1')!.due, due - 100);
      await unmount(t);
    });

    testWidgets('ending duty asks why the cash differs', (t) async {
      await launch(t, const PartnerShell());
      await partner.act(() => partner.api.deliver(partner.byId('d1')!, 216));
      await tapText(t, 'On duty');
      await tapText(t, 'End duty');
      expect(find.textContaining('Enter 0 if there was none'), findsOneWidget);
      await t.enterText(find.byType(TextField).first, '200');
      await settle(t, 300);
      await tapText(t, 'End duty');
      expect(find.text('Please say why the amount is different.'), findsOneWidget);
      await t.enterText(find.byType(TextField).at(1), 'Gave change');
      await tapText(t, 'End duty');
      expect(partner.onDuty, isFalse);
      expect(partner.cashInHand, 16);
      await unmount(t);
    });

    testWidgets('not delivered needs a reason and a yes', (t) async {
      await launch(t, const DeliveryDetailsScreen(id: 'd1'));
      await tapText(t, 'Could not deliver');
      await tapText(t, 'Address not found');
      expect(partner.byId('d1')!.stage, MealStage.onTheWay);
      await tapText(t, 'Yes, not delivered');
      expect(partner.byId('d1')!.stage, MealStage.cancelled);
      await unmount(t);
    });
  });

  group('Kitchen', () {
    late KitchenState kitchen;
    Future<void> open(WidgetTester t, Widget home) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      kitchen = KitchenState()..loggedIn = true;
      await t.pumpWidget(TifboxApp(state: AppState(), partner: PartnerState(), kitchen: kitchen, home: home));
      await settle(t);
    }

    testWidgets('accepts one order and rejects the other', (t) async {
      await open(t, const KitchenShell(initialTab: 1));
      await tapText(t, 'Accept');
      expect(kitchen.data.orders.length, 1);
      expect(kitchen.on(KitchenState.today.add(const Duration(days: 1))).any((m) => m.customer == 'Kavya Nair'), isTrue);
      await tapText(t, 'Reject');
      await tapText(t, 'Kitchen is closed');
      expect(kitchen.data.orders.length, 1);
      await tapText(t, 'Reject order');
      expect(kitchen.data.orders, isEmpty);
      await unmount(t);
    });

    testWidgets('checks a UPI payment before the order can be accepted', (t) async {
      await open(t, const KitchenShell(initialTab: 1));
      await tapText(t, 'Accept'); // the cash order
      final o = kitchen.data.orders.single;
      expect(o.canAccept, isFalse);
      await tapText(t, 'Accept');
      expect(kitchen.data.orders, hasLength(1), reason: 'not before the money is there');
      expect(find.text('512345678901'), findsOneWidget);
      await tapText(t, 'Received');
      expect(kitchen.data.orders.single.canAccept, isFalse, reason: 'asks first');
      await tapText(t, 'Yes, it arrived');
      expect(kitchen.data.orders.single.canAccept, isTrue);
      await tapText(t, 'Accept', ms: 1500);
      expect(kitchen.data.orders, isEmpty);
      await unmount(t);
    });

    testWidgets('a payment that is not found goes back to the customer with the reason', (t) async {
      await open(t, const KitchenShell(initialTab: 1));
      await tapText(t, 'Accept');
      await tapText(t, 'Not found');
      await tapText(t, 'The amount is not right', ms: 1500);
      expect((kitchen.data.orders.single.payment!.toCheck, kitchen.data.orders.single.canAccept), (false, false));
      expect(find.text('Waiting for the payment'), findsOneWidget);
      await unmount(t);
    });

    testWidgets('the UPI id is checked, and changing it asks first', (t) async {
      await open(t, const KitchenShell());
      unawaited(t.element(find.byType(KitchenShell)).push<void>(const KitchenUpiScreen()));
      await settle(t, 1500);
      await t.enterText(find.byType(TextFormField).first, 'not an id');
      await tapText(t, 'Save');
      expect(find.text('Enter a valid UPI ID, such as name@bank'), findsOneWidget);
      await t.enterText(find.byType(TextFormField).first, 'New.Id@ybl');
      await tapText(t, 'Save');
      expect((await kitchen.api.upi()).id, 'ammas.kitchen@okaxis');
      await tapText(t, 'Change it');
      expect((await kitchen.api.upi()).id, 'new.id@ybl');
      await unmount(t);
    });

    testWidgets('cooks, packs, picks a rider and hands over', (t) async {
      await open(t, const KitchenShell(initialTab: 2));
      await tapText(t, 'Start cooking: all 2');
      await tapText(t, 'Yes, all');
      expect(kitchen.byId('m5')!.stage, MealStage.cooking);
      expect(kitchen.byId('m6')!.stage, MealStage.cooking);
      await tapText(t, 'Packed: all 3');
      await tapText(t, 'Yes, all');
      await tapText(t, 'Choose rider');
      await tapText(t, 'Imran Khan');
      expect(kitchen.byId('m3')!.riderId, 'r2');
      await tapText(t, 'Given to Imran');
      await tapText(t, 'Yes, handed over');
      expect(kitchen.byId('m3')!.stage, MealStage.onTheWay);
      expect(kitchen.byId('m2')!.stage, MealStage.packed);
      await unmount(t);
    });

    testWidgets('counts boxes', (t) async {
      await open(t, const KitchenShell(initialTab: 3));
      await tapText(t, 'Add count');
      await tapText(t, 'Save');
      final h = kitchen.data.handovers.firstWhere((h) => h.date == KitchenState.today);
      expect((h.given, h.status), (5, 'open'));
      await unmount(t);
    });

    testWidgets('switches a meal off and changes hours', (t) async {
      await open(t, const KitchenMealsScreen());
      await tap(t, find.byType(Switch).first);
      await tapText(t, 'Switch off');
      expect((await kitchen.api.meals()).first.active, isFalse);
      await unmount(t);
      await open(t, const KitchenHoursScreen());
      expect(find.byType(Switch), findsNWidgets(2));
      expect(find.text('Breakfast'), findsNothing);
      await tap(t, find.byType(Switch).first);
      await tapText(t, 'Save hours');
      final h = await kitchen.api.hours();
      expect([for (final x in h) (x.slot, x.active)], [(MealSlot.lunch, false), (MealSlot.dinner, true)]);
      await unmount(t);
    });

    testWidgets('adds a customer: checks every field, refuses a number that is taken', (t) async {
      await open(t, const KitchenCustomersScreen());
      await tapText(t, 'Add customer');
      Finder field(int i) => find.descendant(of: find.byType(CustomerFormScreen), matching: find.byType(TextFormField)).at(i);
      Finder save() => find.descendant(of: find.byType(CustomerFormScreen), matching: find.byType(BusyButton));
      await tap(t, save());
      expect(find.text('Enter the full name'), findsOneWidget);
      expect(find.text('Enter the mobile number'), findsOneWidget);
      await t.enterText(field(0), 'Gita Devi');
      await t.enterText(field(1), '9800001001');
      await tap(t, save());
      expect(find.textContaining('already has a TIFBOX account'), findsOneWidget);
      await t.enterText(field(1), '+91 98111 00002');
      await tap(t, save(), ms: 1500);
      expect(find.byType(CustomerFormScreen), findsNothing);
      await reveal(t, find.text('Gita Devi'));
      expect(find.text('Gita Devi'), findsWidgets);
      await unmount(t);
    });

    testWidgets('adds a rider and switches them off and on', (t) async {
      await open(t, const KitchenRidersScreen());
      await tapText(t, 'Add rider');
      Finder field(int i) => find.descendant(of: find.byType(RiderFormScreen), matching: find.byType(TextFormField)).at(i);
      Finder save() => find.descendant(of: find.byType(RiderFormScreen), matching: find.descendant(of: find.byType(StickyBar), matching: find.byType(BusyButton)));
      await t.enterText(field(0), 'Ravi Kumar');
      await t.enterText(field(1), '9811100003');
      await tap(t, save());
      expect(find.text('Choose the vehicle'), findsOneWidget);
      await tapText(t, 'Bike');
      await tap(t, save(), ms: 1500);
      expect(find.byType(RiderFormScreen), findsNothing);
      final r = kitchen.data.riders.singleWhere((r) => r.name == 'Ravi Kumar');
      expect((r.mine, r.vehicle), (true, 'Bike'));
      await tapText(t, 'Ravi Kumar');
      await tapText(t, 'Switch off this rider');
      await tapText(t, 'Switch off', ms: 1500);
      expect(kitchen.data.offRiders.map((r) => r.name), contains('Ravi Kumar'));
      await unmount(t);
    });

    testWidgets('holds deliveries and starts again: meals move, nobody loses one', (t) async {
      await open(t, const KitchenHoldsScreen());
      final before = {for (final c in await kitchen.api.customers()) for (final p in c.running) p.id: p};
      await tapText(t, 'Hold deliveries');
      Finder save() => find.descendant(of: find.byType(HoldFormScreen), matching: find.byType(BusyButton));
      await tap(t, save());
      expect(find.text('Choose or type a reason'), findsOneWidget);
      await tapText(t, 'Festival');
      await tap(t, save());
      expect(find.byType(HoldFormScreen), findsOneWidget);
      await tap(t, find.descendant(of: find.byType(Dialog), matching: find.text('Hold deliveries')), ms: 1500);
      expect(find.byType(HoldFormScreen), findsNothing);
      final tomorrow = KitchenState.today.add(const Duration(days: 1));
      expect((kitchen.hold!.from, kitchen.hold!.until, kitchen.hold!.reason, kitchen.hold!.everyone), (tomorrow, tomorrow, 'Festival', true));
      final held = {for (final c in await kitchen.api.customers()) for (final p in c.running) p.id: p};
      expect({for (final p in held.values) p.id: p.left}, {for (final p in before.values) p.id: p.left});
      expect(held['s1']!.addedDays, before['s1']!.addedDays + 1);
      expect(held['s1']!.onHold, isTrue);

      // The same days cannot be held twice.
      await tapText(t, 'Hold deliveries');
      await tapText(t, 'Festival');
      await tap(t, save());
      await tap(t, find.descendant(of: find.byType(Dialog), matching: find.text('Hold deliveries')), ms: 1500);
      expect(find.byType(HoldFormScreen), findsOneWidget);
      expect(find.textContaining('already on hold'), findsOneWidget);
      await tap(t, find.byTooltip('Back'));

      await tapText(t, 'Change or take back');
      await tapText(t, 'Takes back the whole hold', ms: 1500);
      if (find.byType(Dialog).evaluate().isNotEmpty) await tap(t, find.descendant(of: find.byType(Dialog), matching: find.byType(TButton)).last, ms: 1500);
      expect(kitchen.hold, isNull);
      expect({for (final c in await kitchen.api.customers()) for (final p in c.running) p.id: p.addedDays}['s1'], before['s1']!.addedDays);
      await unmount(t);
    });
  });

  test('box counts move through the same steps as on the website', () {
    Handover h(String s, int g, int b) => Handover(id: '', date: DateTime(2026), evening: false, kitchenId: '', riderId: '', given: g, back: b, status: s);
    expect(boxStatus(null, 5, 0), 'open');
    expect(boxStatus(h('received_confirmed', 5, 0), 5, 0), 'received_confirmed');
    expect(boxStatus(h('received_confirmed', 5, 0), 6, 0), 'open');
    expect(boxStatus(h('received_confirmed', 5, 0), 5, 2), 'return_pending');
    expect(boxStatus(h('return_pending', 5, 2), 5, 5), 'closed');
    expect(boxStatus(h('closed', 5, 5), 5, 4), 'return_pending');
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
