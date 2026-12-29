// Layout-grid guard: opens every screen over a previous route, on a phone with
// a status bar and a gesture bar, and checks what the eye would check with a
// ruler. For a full listing of near misses run tool/align_audit_test.dart.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tifbox/core/tokens.dart';
import 'package:tifbox/core/widgets/buttons.dart';
import 'package:tifbox/core/widgets/inputs.dart';
import 'package:tifbox/core/widgets/layout.dart';
import 'package:tifbox/data/app_state.dart';
import 'package:tifbox/dev/screen_catalog.dart';
import 'package:tifbox/main.dart';
import 'package:tifbox/partner/partner_state.dart';

import 'support.dart';

const _top = 44.0, _bottom = 34.0;

bool _inRail(Element e) {
  var rail = false;
  e.visitAncestorElements((a) {
    final w = a.widget;
    if (w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.horizontal) rail = true;
    return !rail;
  });
  return rail;
}

bool _inScroll(Element e) => Scrollable.maybeOf(e) != null;

void main() {
  setUpAll(loadAppFonts);

  for (final width in const [360.0, 430.0]) {
    for (final name in devScreenNames) {
      testWidgets('grid ${width.round()} $name', (t) async {
        final size = Size(width, width == 360 ? 690 : 932);
        t.view.physicalSize = size;
        t.view.devicePixelRatio = 1;
        t.view.padding = t.view.viewPadding = const FakeViewPadding(top: _top, bottom: _bottom);
        addTearDown(t.view.reset);
        final s = AppState();
        final p = PartnerState();
        await t.pumpWidget(TifboxApp(state: s, partner: p, home: const Scaffold()));
        final screen = buildDevScreen(name, s, p)!;
        t.state<NavigatorState>(find.byType(Navigator).first).push(MaterialPageRoute<void>(builder: (_) => screen));
        for (var i = 0; i < 25; i++) {
          await t.pump(const Duration(milliseconds: 100));
        }

        final off = <String>[];
        void edge(String what, double got) {
          if ((got - TSpace.page).abs() > .6) off.add('$what is ${got.toStringAsFixed(1)} from the edge, not ${TSpace.page.round()}');
        }

        // Page-level blocks start and end on the 20 dp margin. Anything past
        // 27 is nested inside a card and has its own inset.
        for (final type in [TCard, TButton, TTextField, TSearchField, TSegmented]) {
          for (final e in find.byType(type).evaluate()) {
            if (_inRail(e)) continue;
            final w = e.widget;
            // The tap area of a text button may reach past its label.
            if (w is TButton && w.variant == TButtonVariant.text) continue;
            final box = e.renderObject! as RenderBox;
            final r = box.localToGlobal(Offset.zero) & box.size;
            if (r.right <= 0 || r.left >= width) continue;
            if (r.left < 27) edge('$type left', r.left);
            if (width - r.right < 27) edge('$type right', width - r.right);
          }
        }

        final back = find.byTooltip('Back').hitTestable().evaluate();
        for (final e in find.byType(TIconButton).evaluate()) {
          final w = e.widget as TIconButton;
          if (w.tooltip != 'Back') continue;
          final box = e.renderObject! as RenderBox;
          final x = box.localToGlobal(Offset.zero).dx;
          edge('Back circle', x + (w.edge == TButtonEdge.start ? 0 : (box.size.width - w.size) / 2));
        }
        expect(back.length, lessThanOrEqualTo(1));

        // Fixed text keeps clear of the status bar and the gesture bar.
        for (final e in find.byType(RichText).hitTestable().evaluate()) {
          if (_inScroll(e)) continue;
          final box = e.renderObject! as RenderParagraph;
          final r = box.localToGlobal(Offset.zero) & box.size;
          if (r.top < _top - 1 || r.bottom > size.height - _bottom + 1) off.add('"${box.text.toPlainText()}" sits under a system bar');
        }

        expect(off, isEmpty, reason: off.join('\n'));
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 5));
      });
    }
  }

  testWidgets('sections keep one rhythm with or without a link', (t) async {
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Column(children: [
          const SectionHeader('Plain'),
          SectionHeader('Linked', action: 'See all', onAction: () {}),
        ]),
      ),
    ));
    final h = find.byType(SectionHeader);
    expect(t.getSize(h.at(0)).height, t.getSize(h.at(1)).height);
    final link = t.getRect(find.byType(TButton));
    expect(link.width, greaterThanOrEqualTo(48));
    expect(link.height, greaterThanOrEqualTo(48));
    expect(t.getRect(find.text('See all')).right, closeTo(800 - TSpace.page, .6));
  });
}
