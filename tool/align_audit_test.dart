// Alignment audit: measures every catalog screen instead of eyeballing it.
// Run: flutter test tool/align_audit_test.dart   (report: build/align.txt)
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tifbox/data/app_state.dart';
import 'package:tifbox/dev/screen_catalog.dart';
import 'package:tifbox/main.dart';
import 'package:tifbox/partner/partner_state.dart';

import '../test/support.dart';

const _top = 44.0, _bottom = 34.0;

void main() {
  setUpAll(loadAppFonts);
  final out = <String, Set<String>>{};
  void add(String kind, String screen, String what) => out.putIfAbsent('$kind | $what', () => {}).add(screen);

  for (final size in const [Size(360, 690), Size(390, 844), Size(430, 932)]) {
    final w = size.width.round();
    for (final name in devScreenNames) {
      testWidgets('$name $w', (t) async {
        t.view.physicalSize = size;
        t.view.devicePixelRatio = 1;
        t.view.padding = const FakeViewPadding(top: _top, bottom: _bottom);
        t.view.viewPadding = const FakeViewPadding(top: _top, bottom: _bottom);
        addTearDown(t.view.reset);
        final s = AppState();
        final p = PartnerState();
        final old = FlutterError.onError;
        FlutterError.onError = (d) => add('ERROR', '$name@$w', '${d.exceptionAsString().split('\n').first} ${RegExp(r'(\w+):file\S*lib/(\S+)').firstMatch(d.toString())?.group(0) ?? ''}');
        final nav = GlobalKey<NavigatorState>();
        await t.pumpWidget(TifboxApp(state: s, partner: p, home: Navigator(key: nav, onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) => const SizedBox()))));
        final screen = buildDevScreen(name, s, p)!;
        nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => screen));
        for (var i = 0; i < 30; i++) {
          await t.pump(const Duration(milliseconds: 100));
        }

        void scan() {
          void walk(RenderObject o, bool scrolls, double clipL, double clipR) {
            if (o is RenderOpacity && o.opacity == 0) return;
            if (o is RenderAnimatedOpacity && o.opacity.value == 0) return;
            var sc = scrolls;
            if (o is RenderAbstractViewport) sc = true;
            if (o is RenderBox && o.hasSize && o.attached) {
              final r = MatrixUtils.transformRect(o.getTransformTo(null), Offset.zero & o.size);
              final onScreen = r.bottom > 0 && r.top < size.height && r.right > 0 && r.left < size.width && !r.isEmpty;
              String? id;
              if (o is RenderParagraph) {
                final txt = o.text.toPlainText();
                final icon = txt.runes.length == 1 && txt.runes.first >= 0xe000;
                id = icon ? 'icon' : '"${txt.length > 34 ? txt.substring(0, 34) : txt}"';
                if (onScreen && !icon && o.didExceedMaxLines) add('CLIP', '$name@$w', id);
                if (onScreen && !sc && r.top < _top - 1 && r.bottom > 1) add('SAFE-TOP', '$name@$w', id);
                if (onScreen && !sc && r.bottom > size.height - _bottom + 1) add('SAFE-BOTTOM', '$name@$w', id);
                // Left edge of the ink, not of the box (centred text).
                final boxes = o.getBoxesForSelection(TextSelection(baseOffset: 0, extentOffset: txt.length));
                if (boxes.isNotEmpty && onScreen) {
                  final l = r.left + boxes.map((b) => b.left).reduce((a, b) => a < b ? a : b);
                  final rr = r.left + boxes.map((b) => b.right).reduce((a, b) => a > b ? a : b);
                  if (l > 0 && l < 25.5 && (l - 20).abs() > .8) add('LEFT', '$name@$w', '$id ${l.toStringAsFixed(1)}');
                  if (rr < size.width && rr > size.width - 25.5 && (size.width - rr - 20).abs() > .8 && (!id.startsWith('"') || o.maxLines == 1 || txt.length < 25)) add('RIGHT', '$name@$w', '$id ${(size.width - rr).toStringAsFixed(1)}');
                }
              } else if (o is RenderDecoratedBox && o.decoration is BoxDecoration && onScreen && r.width > 20 && r.width < size.width - 1) {
                final d = o.decoration as BoxDecoration;
                if (d.color != null && d.color!.a > .05 || d.border != null || d.gradient != null) {
                  final tag = '${r.width.round()}x${r.height.round()}';
                  if (r.left > .5 && r.left < 27 && (r.left - 20).abs() > .8) add('LEFT', '$name@$w', 'box $tag ${r.left.toStringAsFixed(1)}');
                  if (r.right < size.width - .5 && r.right > size.width - 27 && (size.width - r.right - 20).abs() > .8) add('RIGHT', '$name@$w', 'box $tag ${(size.width - r.right).toStringAsFixed(1)}');
                }
              }
            }
            o.visitChildren((c) => walk(c, sc, clipL, clipR));
          }

          walk(t.binding.renderViews.first, false, 0, size.width);
        }

        scan();
        for (var i = 0; i < 4; i++) {
          final v = find.byWidgetPredicate((x) => x is Scrollable && x.axisDirection == AxisDirection.down);
          if (v.evaluate().isEmpty) break;
          final st = t.state<ScrollableState>(v.last);
          final pos = st.position;
          if (!pos.hasContentDimensions || pos.pixels >= pos.maxScrollExtent) break;
          pos.jumpTo((pos.pixels + 400).clamp(0, pos.maxScrollExtent));
          await t.pump(const Duration(milliseconds: 300));
          await t.pump(const Duration(milliseconds: 300));
          scan();
        }
        if (w == 390) {
          final h = t.ensureSemantics();
          await t.pump(const Duration(milliseconds: 100));
          final e = await androidTapTargetGuideline.evaluate(t);
          if (!e.passed) {
            for (final m in RegExp(r'label: "([^"]*)"|expected tap target size of at least Size\(48\.0, 48\.0\), but found Size\(([^)]*)\)').allMatches(e.reason ?? '')) {
              add('TAP', '$name@$w', m[0]!);
            }
          }
          h.dispose();
        }
        FlutterError.onError = old;
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 5));
      });
    }
  }
  tearDownAll(() {
    final keys = out.keys.toList()..sort();
    File('build/align.txt').writeAsStringSync([for (final k in keys) '$k  <- ${out[k]!.join(', ')}'].join('\n'));
  });
}
