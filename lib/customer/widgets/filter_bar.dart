import '../../core/ui.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../screens/kitchen_screens.dart';

/// Filter · Sort · quick toggles, in one scrolling row. Shared by Home and
/// the kitchen list so filtering always looks and behaves the same.
class KitchenFilterBar extends StatelessWidget {
  const KitchenFilterBar({super.key, required this.filter, required this.onChanged});
  final KitchenFilter filter;
  final ValueChanged<KitchenFilter> onChanged;

  static const height = 58.0;

  @override
  Widget build(BuildContext context) {
    final f = filter;
    final n = f.activeCount;
    final sorted = f.sort != 'Nearest First';
    final chevron = Icon(TIcons.chevronDown, size: TIcon.sm, color: sorted ? TColors.onPrimary : TColors.onSurface);
    final chips = <Widget>[
      Semantics(
        button: true,
        label: n > 0 ? 'Filter and sort, $n active' : 'Filter and sort',
        excludeSemantics: true,
        onTap: () => _openSheet(context),
        // The count sits on the corner, so the row does not move for it.
        child: Stack(clipBehavior: Clip.none, children: [
          TChip('Filter', selected: false, icon: TIcons.sliders, onTap: () => _openSheet(context)),
          if (n > 0) Positioned(top: -6, right: -4, child: CountBadge(n)),
        ]),
      ),
      TChip(f.sort == 'Nearest First' ? 'Sort' : f.sort, selected: sorted, trailing: chevron, onTap: () async {
        final s = await showSortSheet(context, f.sort);
        if (s != null) onChanged(f.copyWith(sort: s));
      }),
      TChip('Pure Veg', selected: f.diet == Diet.pureVeg, onTap: () => onChanged(f.diet == Diet.pureVeg ? f.copyWith(clearDiet: true) : f.copyWith(diet: Diet.pureVeg))),
      TChip('Rated 4.5+', selected: f.minRating >= 4.5, onTap: () => onChanged(f.copyWith(minRating: f.minRating >= 4.5 ? 0 : 4.5))),
      TChip('Offers', selected: f.offersOnly, onTap: () => onChanged(f.copyWith(offersOnly: !f.offersOnly))),
      for (final s in MealSlot.offered)
        TChip(s.label, selected: f.slots.contains(s), onTap: () => onChanged(f.copyWith(slots: f.slots.contains(s) ? ({...f.slots}..remove(s)) : {...f.slots, s}))),
    ];
    return SizedBox(
      height: height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: TSpace.page, vertical: TSpace.sm),
        itemCount: chips.length,
        separatorBuilder: (_, _) => const SizedBox(width: TSpace.sm),
        itemBuilder: (_, i) => chips[i],
      ),
    );
  }

  Future<void> _openSheet(BuildContext context) async {
    final r = await showFilterSheet(context, filter);
    if (r != null) onChanged(r);
  }
}

/// One tap to sort: picking a row applies it and closes the sheet.
Future<String?> showSortSheet(BuildContext context, String current) => showTSheet<String>(
      context,
      title: 'Sort by',
      builder: (ctx) => Column(mainAxisSize: MainAxisSize.min, children: [
        for (final s in const ['Nearest First', 'Highest Rated', 'Price: Low to High'])
          OptionRow(label: s, selected: s == current, radio: true, onTap: () => Navigator.pop(ctx, s)),
      ]),
    );

/// Filter & sort body: groups on the left, their choices on the right. Every
/// group is one tap away and the sheet never needs a long scroll.
class FilterSheetBody extends StatefulWidget {
  const FilterSheetBody(this.initial, {super.key, required this.countMatches, this.cuisines = const []});

  /// Cuisines the kitchens nearby really serve.
  final List<String> cuisines;
  final KitchenFilter initial;
  final int Function(KitchenFilter) countMatches;

  @override
  State<FilterSheetBody> createState() => _FilterSheetBodyState();
}

class _FilterSheetBodyState extends State<FilterSheetBody> {
  late KitchenFilter f = widget.initial;
  int _tab = 0;

  static const _tabs = ['Sort', 'Distance', 'Diet', 'Meal slot', 'Cuisine', 'Rating & offers'];

  bool _active(int i) => switch (i) {
        0 => f.sort != 'Nearest First',
        1 => f.maxKm < 10,
        2 => f.diet != null,
        3 => f.slots.isNotEmpty,
        4 => f.cuisines.isNotEmpty,
        _ => f.minRating > 0 || f.offersOnly,
      };

  void _set(KitchenFilter v) => setState(() => f = v);

  Set<T> _toggle<T>(Set<T> s, T v) => s.contains(v) ? ({...s}..remove(v)) : {...s, v};

  List<Widget> _options() => switch (_tab) {
        0 => [
            for (final s in const ['Nearest First', 'Highest Rated', 'Price: Low to High'])
              OptionRow(label: s, radio: true, selected: f.sort == s, onTap: () => _set(f.copyWith(sort: s))),
          ],
        1 => [
            const SizedBox(height: TSpace.md),
            Text('Up to ${f.maxKm.round()} km away', style: TText.titleSm),
            Slider(value: f.maxKm, min: 1, max: 10, divisions: 9, label: '${f.maxKm.round()} km', onChanged: (v) => _set(f.copyWith(maxKm: v))),
            Row(children: [Text('1 km', style: TText.bodySm.muted), const Spacer(), Text('10 km', style: TText.bodySm.muted)]),
          ],
        2 => [
            OptionRow(label: 'Any', radio: true, selected: f.diet == null, onTap: () => _set(f.copyWith(clearDiet: true))),
            for (final d in Diet.values) OptionRow(label: d.label, radio: true, selected: f.diet == d, onTap: () => _set(f.copyWith(diet: d))),
          ],
        3 => [
            for (final s in MealSlot.offered) OptionRow(label: s.label, selected: f.slots.contains(s), onTap: () => _set(f.copyWith(slots: _toggle(f.slots, s)))),
          ],
        4 => [
            for (final c in widget.cuisines)
              OptionRow(label: c, selected: f.cuisines.contains(c), onTap: () => _set(f.copyWith(cuisines: _toggle(f.cuisines, c)))),
          ],
        _ => [
            OptionRow(label: 'Rated 4.5 and above', selected: f.minRating >= 4.5, onTap: () => _set(f.copyWith(minRating: f.minRating >= 4.5 ? 0 : 4.5))),
            OptionRow(label: 'Has an offer', selected: f.offersOnly, onTap: () => _set(f.copyWith(offersOnly: !f.offersOnly))),
          ],
      };

  Widget _tabTile(int i) {
    final on = i == _tab;
    return Semantics(
      selected: on,
      button: true,
      child: Pressable(
        onTap: () => setState(() => _tab = i),
        child: AnimatedContainer(
          duration: TMotion.stateChange,
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.fromLTRB(TSpace.md, TSpace.xs, TSpace.sm, TSpace.xs),
          decoration: BoxDecoration(
            color: on ? TColors.surface : Colors.transparent,
            border: Border(left: BorderSide(color: on ? TColors.primary : Colors.transparent, width: 3)),
          ),
          child: Row(children: [
            Expanded(child: Text(_tabs[i], style: on ? TText.titleSm.brand : TText.body.muted)),
            if (_active(i)) Container(width: 8, height: 8, decoration: const BoxDecoration(color: TColors.primary, shape: BoxShape.circle)),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final matches = widget.countMatches(f);
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Flexible(
        child: SizedBox(
          height: 336,
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(borderRadius: TRadius.card),
            foregroundDecoration: BoxDecoration(borderRadius: TRadius.card, border: Border.all(color: TColors.outlineVariant)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Container(
                width: 124,
                color: TColors.canvas,
                child: SingleChildScrollView(child: Column(children: [for (var i = 0; i < _tabs.length; i++) _tabTile(i)])),
              ),
              Expanded(
                child: SingleChildScrollView(
                  key: ValueKey(_tab),
                  padding: const EdgeInsets.symmetric(horizontal: TSpace.lg, vertical: TSpace.sm),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: _options()),
                ),
              ),
            ]),
          ),
        ),
      ),
      const SizedBox(height: TSpace.lg),
      Row(children: [
        TButton.text('Clear all', edge: TButtonEdge.start, onPressed: f.activeCount == 0 ? null : () => _set(const KitchenFilter())),
        const SizedBox(width: TSpace.lg),
        Expanded(
          child: TButton(matches == 0 ? 'No matches' : 'Show $matches ${matches == 1 ? 'kitchen' : 'kitchens'}', onPressed: matches == 0 ? null : () => Navigator.pop(context, f)),
        ),
      ]),
    ]);
  }
}
