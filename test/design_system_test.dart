// Guards the design system: screens may only style through tokens and the
// shared components, and every shared control has its interaction states.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tifbox/core/ui.dart';

import 'support.dart';

Future<void> host(WidgetTester t, Widget child) =>
    t.pumpWidget(MaterialApp(theme: TTheme.light(), home: Scaffold(body: Center(child: Padding(padding: const EdgeInsets.all(20), child: child)))));

void main() {
  setUpAll(loadAppFonts);

  group('No styling outside the design system', () {
    final files = Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart')).map((f) => (f.path.replaceAll(r'\', '/'), f.readAsLinesSync())).toList();

    /// Fails with file:line for every match of [bad] outside [allowed] paths.
    void ban(String what, RegExp bad, {List<String> allowed = const []}) => test(what, () {
          final hits = [
            for (final (path, lines) in files)
              if (!allowed.any(path.contains))
                for (final (i, l) in lines.indexed)
                  if (!l.trimLeft().startsWith('//') && bad.hasMatch(l)) '$path:${i + 1}  ${l.trim()}',
          ];
          expect(hits, isEmpty, reason: 'Use the design system instead:\n${hits.join('\n')}');
        });

    const tokens = 'core/tokens.dart';
    // media.dart draws the food illustration; its curry colours are artwork.
    ban('colours come from TColors', RegExp(r'\bColor\(0x|\bColors\.(?!white\b|transparent\b)[a-z]\w*'), allowed: [tokens, 'core/widgets/media.dart']);
    ban('text comes from TText', RegExp(r'\b(fontSize|fontWeight|fontFamily):'), allowed: [tokens, 'core/widgets/media.dart']);
    ban('corners come from TRadius', RegExp(r'[Rr]adius\.circular\(\d|circular\(\d'), allowed: ['core/']);
    ban('shadows come from TShadow', RegExp(r'BoxShadow\('), allowed: [tokens]);
    ban('gaps come from TSpace', RegExp(r'SizedBox\((width|height): \d+(\.\d+)?\)'));
    ban('icon sizes come from TIcon', RegExp(r'\bIcon\([^\n]*\bsize: \d'));
    ban('icons are the rounded set', RegExp(r'Icons\.(?!\w*(_rounded|_outlined)\b)\w+'));
    ban('Material controls are wrapped once, in core',
        RegExp(r'\b(ElevatedButton|FilledButton|OutlinedButton|TextButton|FloatingActionButton|ChoiceChip|FilterChip|Checkbox|CheckboxListTile|SwitchListTile|Radio|RadioListTile|TextField|TextFormField|AlertDialog|SnackBar|CircularProgressIndicator|LinearProgressIndicator|showDialog|showModalBottomSheet)(<\w+>)?\('),
        allowed: ['core/']);
  });

  group('States', () {
    testWidgets('disabled button is solid, not tappable', (t) async {
      await host(t, const TButton('Place order'));
      final box = t.widget<AnimatedContainer>(find.descendant(of: find.byType(TButton), matching: find.byType(AnimatedContainer)));
      expect((box.decoration! as BoxDecoration).color, TColors.disabled);
      expect(t.widget<Text>(find.text('Place order')).style!.color, TColors.onDisabled);
    });

    testWidgets('Tab focuses with a visible ring, Enter activates', (t) async {
      FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
      addTearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);
      var taps = 0;
      await host(t, TButton('Go', onPressed: () => taps++));
      bool ring() => t.widgetList<DecoratedBox>(find.descendant(of: find.byType(Pressable), matching: find.byType(DecoratedBox))).any((d) => d.decoration is BoxDecoration && (d.decoration as BoxDecoration).border?.top.color == TColors.focus);
      expect(ring(), isFalse);
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump(const Duration(milliseconds: 300));
      expect(ring(), isTrue);
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(taps, 1);
    });

    testWidgets('loading button ignores taps', (t) async {
      var taps = 0;
      await host(t, TButton('Save', loading: true, onPressed: () => taps++));
      await t.tap(find.byType(TButton));
      expect(taps, 0);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('field shows helper, error, success and disabled', (t) async {
      await host(t, const Column(children: [
        TTextField(label: 'A', helper: 'Ten digits'),
        TTextField(label: 'B', errorText: 'Too short'),
        TTextField(label: 'C', success: true),
        TTextField(label: 'D', enabled: false),
      ]));
      expect(find.text('Ten digits'), findsOneWidget);
      expect(find.text('Too short'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
      expect(t.widget<TextField>(find.byType(TextField).last).enabled, isFalse);
    });

    testWidgets('unavailable segment and disabled chip do nothing', (t) async {
      var i = 0;
      await host(t, StatefulBuilder(builder: (_, set) => Column(children: [
            TSegmented(tonal: true, labels: const ['Breakfast', 'Lunch'], enabled: const [true, false], index: i, onChanged: (v) => set(() => i = v)),
            const TChip('Offers', selected: false, onTap: null),
          ])));
      await t.tap(find.text('Lunch'), warnIfMissed: false);
      await t.tap(find.text('Offers'), warnIfMissed: false);
      expect(i, 0);
    });
  });
}
