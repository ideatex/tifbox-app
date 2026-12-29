// Design QA: renders catalog screens at 390×844 (@2x) with real fonts and
// saves PNGs to build/shots/. Run: flutter test tool/shots_test.dart
// Pick screens with --dart-define=SHOTS=home,detail (default: all).
// Screens open over a previous route with a 44 dp status bar and a 34 dp
// gesture bar, so back buttons and safe areas are part of the picture.
// --dart-define=PAGES=4 also captures scrolled positions (name.1.png …),
// --dart-define=SIZE=360x690 changes the phone.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tifbox/data/app_state.dart';
import 'package:tifbox/dev/screen_catalog.dart';
import 'package:tifbox/main.dart';
import 'package:tifbox/partner/partner_state.dart';

import '../test/support.dart';

const _pick = String.fromEnvironment('SHOTS');
const _pages = int.fromEnvironment('PAGES', defaultValue: 1);
const _size = String.fromEnvironment('SIZE', defaultValue: '390x844');

void main() {
  setUpAll(loadAppFonts);
  final names = _pick.isEmpty ? devScreenNames : _pick.split(',');
  Directory('build/shots').createSync(recursive: true);

  for (final name in names) {
    testWidgets('shot $name', (tester) async {
      // Test runs draw shadows as solid blocks unless told otherwise.
      debugDisableShadows = false;
      final wh = _size.split('x').map(double.parse).toList();
      tester.view.physicalSize = Size(wh[0] * 2, wh[1] * 2);
      tester.view.padding = tester.view.viewPadding = const FakeViewPadding(top: 88, bottom: 68);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final key = GlobalKey();
      final s = AppState();
      final p = PartnerState();
      await tester.pumpWidget(RepaintBoundary(key: key, child: TifboxApp(state: s, partner: p, home: const Scaffold())));
      final screen = buildDevScreen(name, s, p)!;
      tester.state<NavigatorState>(find.byType(Navigator).first).push(MaterialPageRoute<void>(builder: (_) => screen));
      await tester.pump();
      // Real-time waits let asset images decode; fake-time pumps run animations.
      for (var round = 0; round < 3; round++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 250)));
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
      }
      await tester.runAsync(() async {
        for (final e in find.byType(Image).evaluate()) {
          final w = e.widget as Image;
          await precacheImage(w.image, e);
        }
      });
      await tester.pump(const Duration(milliseconds: 400));
      Future<void> snap(String file) => tester.runAsync(() async {
            final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
            final img = await boundary.toImage(pixelRatio: const bool.fromEnvironment('SHARP') ? 2 : 1);
            final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
            File('build/shots/$file.png').writeAsBytesSync(bytes!.buffer.asUint8List());
          });
      await snap(name);
      for (var i = 1; i < _pages; i++) {
        // The tallest vertical list on the page is the one a thumb would move.
        ScrollPosition? pos;
        for (final e in find.byType(Scrollable).hitTestable().evaluate()) {
          final q = ((e as StatefulElement).state as ScrollableState).position;
          if (q.axis == Axis.vertical && q.hasContentDimensions && (pos == null || q.viewportDimension > pos.viewportDimension)) pos = q;
        }
        if (pos == null || pos.pixels >= pos.maxScrollExtent - 1) break;
        pos.jumpTo((pos.pixels + pos.viewportDimension * .8).clamp(0, pos.maxScrollExtent));
        await tester.pump();
        await tester.runAsync(() async {
          for (final e in find.byType(Image).evaluate()) {
            await precacheImage((e.widget as Image).image, e);
          }
        });
        for (var j = 0; j < 8; j++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        await snap('$name.$i');
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 3));
      debugDisableShadows = true;
    });
  }
}
