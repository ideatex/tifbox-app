// Renders every customer and partner screen at the primary 390×844
// artboard in normal, empty and error states. Fails on any layout overflow
// or exception thrown while building, laying out or painting.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tifbox/data/app_state.dart';
import 'package:tifbox/dev/screen_catalog.dart';
import 'package:tifbox/main.dart';
import 'package:tifbox/partner/partner_state.dart';

import 'support.dart';

void main() {
  setUpAll(loadAppFonts);

  for (final scenario in [DemoScenario.normal, DemoScenario.empty, DemoScenario.error]) {
    group(scenario.name, () {
      for (final name in devScreenNames) {
        testWidgets(name, (tester) async {
          tester.view.physicalSize = const Size(390, 844);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          final state = AppState()..scenario = scenario;
          final partner = PartnerState();
          final screen = buildDevScreen(name, state, partner);
          expect(screen, isNotNull, reason: 'unknown screen $name');

          await tester.pumpWidget(TifboxApp(state: state, partner: partner, home: screen!));
          // Let mock API delays, entrance animations and auto sheets finish.
          for (var i = 0; i < 25; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          expect(tester.takeException(), isNull);

          // Scroll the main list to the end to lay out every section.
          final scrollables = find.byType(Scrollable);
          if (scrollables.evaluate().isNotEmpty) {
            await tester.drag(scrollables.first, const Offset(0, -3000), warnIfMissed: false);
            await tester.pump(const Duration(milliseconds: 500));
          }
          expect(tester.takeException(), isNull);

          // Unmount so periodic timers are cancelled.
          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(seconds: 3));
        });
      }
    });
  }

  // Responsive: every screen on a small Android phone, a large phone, and the
  // primary artboard at the maximum text scale the app allows (1.3×).
  for (final (label, size, scale) in [
    ('smallest 320x568', const Size(320, 568), 1.0),
    ('small 360x690', const Size(360, 690), 1.0),
    ('large 430x932', const Size(430, 932), 1.0),
    ('text 1.3x', const Size(390, 844), 1.3),
    ('small 360x690, text 1.3x', const Size(360, 690), 1.3),
  ]) {
    group(label, () {
      for (final name in devScreenNames) {
        testWidgets(name, (tester) async {
          tester.view.physicalSize = size;
          tester.view.padding = tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

          final state = AppState();
          final partner = PartnerState();
          await tester.pumpWidget(TifboxApp(state: state, partner: partner, home: buildDevScreen(name, state, partner)!));
          for (var i = 0; i < 25; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          expect(tester.takeException(), isNull);
          final scrollables = find.byType(Scrollable);
          if (scrollables.evaluate().isNotEmpty) {
            await tester.drag(scrollables.first, const Offset(0, -3000), warnIfMissed: false);
            await tester.pump(const Duration(milliseconds: 500));
          }
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(seconds: 3));
        });
      }
    });
  }
}
