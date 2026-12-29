// How the customer app behaves under the finger and over a slow network,
// measured on the real screens:
//  * pixels that anything moves when something is tapped (screen shake),
//  * widgets rebuilt by one tap,
//  * requests sent and time until content, with every answer 300 ms away.
//
// Run with --dart-define=MEASURE=true to print the numbers without checking
// them. docs/PERFORMANCE_AUDIT.md holds the results before and after.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tifbox/core/widgets/buttons.dart';
import 'package:tifbox/core/widgets/feedback.dart';
import 'package:tifbox/customer/screens/journey_screen.dart';
import 'package:tifbox/customer/screens/kitchen_detail_screen.dart';
import 'package:tifbox/customer/screens/kitchen_screens.dart';
import 'package:tifbox/customer/screens/shell.dart';
import 'package:tifbox/customer/screens/start_screens.dart';
import 'package:tifbox/data/app_state.dart';
import 'package:tifbox/data/live_api.dart';
import 'package:tifbox/data/mock_data.dart' show demoCategories, demoPlans, kitchenById;
import 'package:tifbox/data/models.dart';
import 'package:tifbox/main.dart';
import 'package:tifbox/partner/partner_state.dart';

import 'live_api_test.dart' as live;
import 'support.dart';

const measuring = bool.fromEnvironment('MEASURE');
const lag = Duration(milliseconds: 300);

void report(String what, Object value) {
  // ignore: avoid_print
  if (measuring) print('METRIC | $what | $value');
}

void check(Object? actual, Object? matcher, String reason) {
  if (!measuring) expect(actual, matcher, reason: reason);
}

/// The live app without its websocket.
class QuietLive extends LiveApi {
  QuietLive(super.state, {super.client});
  @override
  VoidCallback watchAccount(VoidCallback onChange) => () {};
}

Future<void> frames(WidgetTester t, int ms, [void Function()? each]) async {
  for (var i = 0; i < ms ~/ 20; i++) {
    await t.pump(const Duration(milliseconds: 20));
    each?.call();
  }
}

/// Where every piece of text on screen is, by element.
Map<Element, (Offset, String)> textSpots(WidgetTester t) => {
      for (final e in find.byType(RichText).hitTestable(at: Alignment.center).evaluate())
        if (e.renderObject case final RenderParagraph p when p.attached && p.hasSize) e: (p.localToGlobal(Offset.zero), p.text.toPlainText()),
    };

/// Runs [act] and returns the furthest any text that stays on screen moved,
/// at any frame of the next 700 ms.
Future<(double, String)> shake(WidgetTester t, Future<void> Function() act) async {
  final before = textSpots(t);
  var worst = 0.0, what = '';
  void look() {
    for (final MapEntry(key: e, value: (at, text)) in before.entries) {
      if (!e.mounted) continue;
      final p = e.renderObject;
      if (p is! RenderParagraph || !p.attached || p.text.toPlainText() != text) continue;
      final d = (p.localToGlobal(Offset.zero) - at).distance;
      if (d > worst) (worst, what) = (d, text);
    }
  }

  await act();
  await frames(t, 700, look);
  return (worst, what);
}

/// A slow, natural press: finger down for a moment, then up.
Future<void> press(WidgetTester t, Finder f) async {
  final g = await t.startGesture(t.getCenter(f.first));
  await t.pump(const Duration(milliseconds: 120));
  await g.up();
}

late AppState app;

Future<void> demo(WidgetTester t, Widget home, [void Function()? ready]) async {
  t.view.physicalSize = const Size(390, 844);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  app = AppState()..loggedIn = true;
  ready?.call();
  await t.pumpWidget(TifboxApp(state: app, partner: PartnerState(), home: home));
  await frames(t, 2400);
}

void at(JourneyStep s) {
  final k = kitchenById('amma');
  app.pickKitchen(k);
  if (s.index > JourneyStep.category.index) app.pickCategory(demoCategories(k)[1]);
  if (s.index > JourneyStep.plan.index) {
    app.pickPlan(demoPlans(k, ThaliType.office)[2]);
    app.pickStart(indiaNow().add(const Duration(days: 1)));
  }
  app.goToStep(s);
}

Future<void> done(WidgetTester t) async {
  expect(t.takeException(), isNull);
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 6));
}

void main() {
  setUpAll(loadAppFonts);

  group('Nothing moves when tapped', () {
    Future<void> still(WidgetTester t, String name, Finder f, {double limit = .5, bool samePage = true}) async {
      for (var i = 0; i < 12 && f.evaluate().isEmpty; i++) {
        await t.dragFrom(const Offset(195, 560), const Offset(0, -200));
        await frames(t, 300);
      }
      await t.ensureVisible(f.first);
      await frames(t, 100);
      double page() => [for (final e in find.byType(Scrollable).hitTestable().evaluate()) e.size!.height].fold(0, (a, b) => b > a ? b : a);
      final tall = page();
      final (px, text) = await shake(t, () => press(t, f));
      final lost = samePage ? (tall - page()).abs() : 0;
      if (lost > 0) report('page height lost: $name', lost);
      check(lost, 0, '$name resized the page');
      report('shift px: $name', '${px.toStringAsFixed(1)}${px > 0 ? '  ("${text.replaceAll('\n', ' ')}")' : ''}');
      check(px, lessThanOrEqualTo(limit), '$name moved "$text"');
    }

    testWidgets('Home', (t) async {
      await demo(t, const CustomerShell());
      await still(t, 'Home, bottom tab', find.text('Orders'), samePage: false);
      await t.tap(find.text('Home'));
      await frames(t, 600);
      await t.drag(find.byType(CustomScrollView).first, const Offset(0, -1150));
      await frames(t, 800);
      await still(t, 'Home, save a kitchen', find.byType(FavoriteButton).hitTestable());
      await done(t);
    });

    testWidgets('Kitchen list', (t) async {
      await demo(t, const KitchenListingScreen());
      await still(t, 'Kitchen list, save a kitchen', find.byType(FavoriteButton).hitTestable());
      await done(t);
    });

    testWidgets('Kitchen page', (t) async {
      await demo(t, const KitchenDetailScreen(kitchenId: 'amma'));
      await still(t, 'Kitchen page, save', find.byType(FavoriteButton).hitTestable());
      await done(t);
    });

    testWidgets('Location step', (t) async {
      await demo(t, const JourneyScreen());
      await still(t, 'Location, choose a radius', find.text('8 km'));
      await still(t, 'Location, choose an address', find.text('Office'));
      await done(t);
    });

    testWidgets('Kitchen step', (t) async {
      await demo(t, const JourneyScreen(), () => app.goToStep(JourneyStep.kitchen));
      await still(t, 'Kitchen step, select', find.text('Select kitchen'));
      await done(t);
    });

    testWidgets('Meal step', (t) async {
      await demo(t, const JourneyScreen(), () => at(JourneyStep.category));
      await still(t, 'Meal step, select', find.text('Office Thali'));
      await done(t);
    });

    testWidgets('Plan step', (t) async {
      await demo(t, const JourneyScreen(), () => at(JourneyStep.plan));
      await still(t, 'Plan step, select a plan', find.text('Weekly One Time'));
      await still(t, 'Plan step, choose a date', find.text('Tomorrow'));
      await still(t, 'Plan step, choose a slot', find.text('Dinner'));
      await done(t);
    });

    testWidgets('Payment step', (t) async {
      await demo(t, const JourneyScreen(), () => at(JourneyStep.payment));
      // A new line in the bill is a real change, so only the switch's own row
      // and what is above it must hold still.
      await still(t, 'Payment, wallet switch', find.text('Use wallet credit'), limit: measuring ? 0 : 40);
      await done(t);
    });
  });

  testWidgets('one tap on a heart rebuilds little', (t) async {
    await demo(t, const CustomerShell());
    for (final tab in ['Orders', 'Plans', 'Alerts', 'Profile', 'Home']) {
      await t.tap(find.text(tab).last);
      await frames(t, 900);
    }
    await t.drag(find.byType(CustomScrollView).first, const Offset(0, -1150));
    await frames(t, 800);
    var n = 0;
    debugOnRebuildDirtyWidget = (_, _) => n++;
    app.toggleFavorite('meera');
    await t.pump();
    debugOnRebuildDirtyWidget = null;
    report('widgets rebuilt by one heart', n);
    check(n, lessThan(250), 'a heart rebuilt $n widgets');
    await done(t);
  });

  testWidgets('scrolling a kitchen page and saving it never loads its reviews again', (t) async {
    late _Counting api;
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    app = AppState(api: (s) => api = _Counting(s))..loggedIn = true;
    await t.pumpWidget(TifboxApp(state: app, partner: PartnerState(), home: const KitchenDetailScreen(kitchenId: 'amma')));
    await frames(t, 2400);
    await t.drag(find.byType(CustomScrollView).first, const Offset(0, -500));
    await frames(t, 900);
    await t.tap(find.byType(FavoriteButton).hitTestable().first);
    await frames(t, 900);
    await t.drag(find.byType(CustomScrollView).first, const Offset(0, 500));
    await frames(t, 900);
    report('review loads while scrolling and saving one kitchen', api.reviewLoads);
    check(api.reviewLoads, 1, 'reviews loaded again');
    await done(t);
  });

  testWidgets('filters and hearts never replace a loaded list with placeholders', (t) async {
    await demo(t, const KitchenListingScreen());
    var blank = 0;
    void look() => blank += find.byType(SkeletonBox).evaluate().isEmpty ? 0 : 1;
    await t.tap(find.text('Pure Veg').first);
    await frames(t, 1000, look);
    await t.tap(find.byType(FavoriteButton).hitTestable().first);
    await frames(t, 1000, look);
    report('ms of placeholders after a filter and a heart', blank * 20);
    check(blank, 0, 'the list was replaced by placeholders');
    await done(t);
  });

  testWidgets('the live app: requests and time to content', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final server = live.Server();
    final slots = {for (final tab in ['orders', 'subscriptions', 'meals_ledger']) tab: account(tab)};
    for (final e in slots.entries) {
      server.on['/${e.key}'] = (r) => server.json(e.value);
    }
    final client = SupabaseClient('https://x.test', 'anon',
        httpClient: MockClient((r) async {
          await Future<void>.delayed(lag);
          return server.handle(r);
        }),
        authOptions: const AuthClientOptions(autoRefreshToken: false, authFlowType: AuthFlowType.implicit));
    app = AppState(api: (s) => QuietLive(s, client: client));
    unawaited(app.api.verifyOtp('9876543210', '482913'));
    await frames(t, 800);
    server.log.clear();

    var from = 0;
    int count(String what) {
      final l = server.log.sublist(from);
      from = server.log.length;
      report('requests: $what', '${l.length}  ${l.map((r) => '${r.method == 'GET' || r.method == 'POST' ? '' : '${r.method} '}${r.url.path.split('/').last}').toList()}');
      return l.length;
    }

    Future<int> until(Finder f, {int max = 9000}) async {
      var ms = 0;
      while (f.evaluate().isEmpty && ms < max) {
        await t.pump(const Duration(milliseconds: 20));
        ms += 20;
      }
      expect(f, findsWidgets, reason: 'never appeared: $f. On screen: ${[for (final x in t.widgetList<Text>(find.byType(Text))) x.data]}');
      return ms;
    }

    await t.pumpWidget(TifboxApp(state: app, partner: PartnerState(), home: const LoaderScreen()));
    final home = await until(find.text('Try one meal first'));
    report('ms: launch to kitchens on Home', home);
    await frames(t, 1500);
    final launch = count('launch to Home');

    var waits = 0;
    for (final tab in ['Orders', 'Plans', 'Alerts', 'Profile']) {
      await t.tap(find.text(tab).last);
      await frames(t, 1500, () => waits += find.byType(SkeletonBox).hitTestable().evaluate().isEmpty ? 0 : 20);
    }
    report('ms of placeholders in the tabs', waits);
    final tabs = count('visiting the other four tabs');

    await t.tap(find.text('Home').last);
    await frames(t, 600);
    final nav = t.state<NavigatorState>(find.byType(Navigator).first);
    unawaited(nav.push(MaterialPageRoute<void>(builder: (_) => const KitchenDetailScreen(kitchenId: live.vid))));
    await t.pump();
    report('ms: Home to kitchen page', await until(find.text('Order from this kitchen')));
    await frames(t, 1500);
    await t.drag(find.byType(CustomScrollView).last, const Offset(0, -420));
    await frames(t, 900);
    await t.tap(find.byType(FavoriteButton).hitTestable().last);
    await frames(t, 900);
    final page = count('kitchen page, scroll, save');

    await t.tap(find.text('Office Special').hitTestable().first);
    await t.pump();
    final plans = await until(find.text('Weekly Two Time'));
    report('ms: meal tap to plans', plans);
    await frames(t, 900);
    count('meal tap to plans');
    app.goToStep(JourneyStep.category);
    await t.pump();
    report('ms: back to the meals', await until(find.text('Choose your meal')));
    await frames(t, 900);
    app.goToStep(JourneyStep.plan);
    await t.pump();
    final again = await until(find.text('Weekly Two Time'));
    report('ms: to the same plans again', again);
    await frames(t, 900);
    app.pickPlan((await _quotes(t, app)).last);
    app.pickStart(indiaNow().add(const Duration(days: 1)));
    app.goToStep(JourneyStep.payment);
    await frames(t, 1500);
    final journey = count('meals, plans and payment');
    report('requests: whole visit', server.log.length);

    check(home, lessThanOrEqualTo(1000), 'Home took $home ms');
    check(launch, lessThanOrEqualTo(11), 'launch sent $launch requests');
    check(waits, 0, 'the tabs showed placeholders although their data was loaded');
    check(tabs, 0, 'the tabs loaded the account a second time');
    check(page, 1, 'only the reviews are new on the kitchen page');
    check(again, lessThan(60), 'plans seen a moment ago were loaded again');
    check(journey, 0, 'the journey asked again for what it had');
    await done(t);
  });
}

Future<List<PlanQuote>> _quotes(WidgetTester t, AppState s) async {
  List<PlanQuote>? r;
  unawaited(s.loadPlans(s.journey.kitchen!, ThaliType.office).then((x) => r = x));
  await frames(t, 400);
  return r!;
}

/// One running weekly plan.
List<Map<String, dynamic>> account(String table) => switch (table) {
      'orders' => [
          {'id': 'o1', 'amount': 1109, 'status': 'ACCEPTED', 'payment_status': 'PENDING', 'created_at': '${live.day(-1)}T06:00:00Z', 'slot': 'lunch', 'start_date': live.day(0), 'meal_type': 'OFFICE', 'customer_address': 'Flat 2', 'plan': {'name': 'Weekly', 'type': 'weekly', 'meals_count': 7}, 'vendor': jsonDecode(jsonEncode(live.vendor(live.vid, "Asha's Kitchen")))},
        ],
      'subscriptions' => [
          {'id': live.sid, 'order_id': 'o1', 'status': 'active', 'start_date': live.day(0), 'expiry_date': '${live.day(6)}T00:00:00Z', 'total_meals': 7},
        ],
      _ => [
          for (var i = 0; i < 7; i++) {'id': 'l$i', 'order_id': 'o1', 'subscription_id': live.sid, 'delivery_date': live.day(i), 'slot': 'lunch', 'status': 'scheduled'},
        ],
    };

class _Counting extends Api {
  _Counting(super.state);
  int reviewLoads = 0;
  @override
  Future<List<Review>> reviewsFor(String id) {
    reviewLoads++;
    return super.reviewsFor(id);
  }
}
