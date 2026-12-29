import 'dart:async';

import '../../core/ui.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../widgets/filter_bar.dart';
import '../widgets/kitchen_cards.dart';
import 'journey_screen.dart';
import 'journey_steps.dart';

// ============================================================ 13 Kitchen listing

class KitchenListingScreen extends StatefulWidget {
  const KitchenListingScreen({super.key, this.filter = const KitchenFilter(), this.title, this.favoritesOnly = false});
  final KitchenFilter filter;
  final String? title;
  final bool favoritesOnly;

  @override
  State<KitchenListingScreen> createState() => _KitchenListingScreenState();
}

class _KitchenListingScreenState extends State<KitchenListingScreen> {
  late KitchenFilter _f = widget.filter;

  /// Filters work on what is loaded, so the list changes at once.
  void _set(KitchenFilter f) {
    setState(() => _f = f);
    if (!widget.favoritesOnly) context.appRead.update(() => context.appRead.kitchenFilter = f);
  }

  Widget get _empty => widget.favoritesOnly
      ? EmptyState(
          icon: TIcons.heart,
          title: 'No saved kitchens yet',
          message: 'Tap the heart on any kitchen to keep it here so you can find it again.',
          actionLabel: 'Browse kitchens',
          onAction: () => context.replace(const KitchenListingScreen()),
        )
      : EmptyState(
          icon: TIcons.searchOff,
          title: 'No kitchens match these filters',
          message: 'Try removing a filter or increasing your delivery radius.',
          actionLabel: 'Reset filters',
          onAction: () => _set(const KitchenFilter()),
        );

  @override
  Widget build(BuildContext context) => AppSelect(
        select: (a) => (a.scenario, a.radiusKm, a.deliveryAddress, widget.favoritesOnly ? AppState.stamp(a.favorites) : 0),
        builder: (context, app, _) => _page(context, app),
      );

  Widget _page(BuildContext context, AppState app) {
    return Scaffold(
      backgroundColor: TColors.canvas,
      appBar: TAppBar(
        background: TColors.canvas,
        title: widget.favoritesOnly ? 'Saved Kitchens' : (widget.title ?? 'Nearby Kitchens'),
        subtitle: 'Home kitchens within ${app.radiusKm.round()} km',
        actions: [
          TIconButton(TIcons.search, tooltip: 'Search', onPressed: () => context.push(const SearchScreen())),
        ],
      ),
      body: Column(children: [
        KitchenFilterBar(filter: _f, onChanged: _set),
        Expanded(
          child: AsyncView<List<Kitchen>>(
            key: ValueKey('list-${app.scenario}-${app.radiusKm}-${app.deliveryAddress?.id}'),
            load: app.loadKitchens,
            cached: () => app.knownKitchens,
            onRefresh: app.forget,
            skeleton: ListView.separated(
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.all(TSpace.page),
              itemCount: 3,
              separatorBuilder: (_, _) => const SizedBox(height: TSpace.lg),
              itemBuilder: (_, _) => const Shimmer(child: KitchenCardSkeleton()),
            ),
            isEmpty: (l) => l.isEmpty,
            empty: _empty,
            builder: (context, all, _) {
              final list = [for (final k in _f.apply(all)) if (!widget.favoritesOnly || app.favorites.contains(k.id)) k];
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(TSpace.page, TSpace.xs, TSpace.page, TSpace.xl),
                physics: const AlwaysScrollableScrollPhysics(),
                itemCount: list.isEmpty ? 1 : list.length + 1,
                separatorBuilder: (_, i) => SizedBox(height: i == 0 ? TSpace.md : TSpace.lg),
                itemBuilder: (_, i) => list.isEmpty
                    ? _empty
                    : i == 0
                        ? Text('${list.length} ${list.length == 1 ? 'kitchen' : 'kitchens'} · ${_f.sort}', style: TText.label.muted)
                        : KitchenCard(list[i - 1], key: ValueKey(list[i - 1].id)),
              );
            },
          ),
        ),
      ]),
    );
  }
}

// ============================================================ 14 Search

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, this.initialQuery = ''});

  /// Runs this search on open (deep links, category shortcuts, previews).
  final String initialQuery;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  late final _q = TextEditingController(text: widget.initialQuery);
  Timer? _debounce;
  late String _query = widget.initialQuery.trim();

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    super.dispose();
  }

  void _onChanged(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () => setState(() => _query = v.trim()));
  }

  void _searchFor(String v) {
    v = v.trim();
    if (v.isEmpty) return;
    _debounce?.cancel();
    _q.text = v;
    _q.selection = TextSelection.collapsed(offset: v.length);
    setState(() => _query = v);
    _remember(v);
  }

  /// Most recent first, no duplicates (case-insensitive), at most 6.
  void _remember(String v) {
    final app = context.appRead;
    app.update(() {
      app.recentSearches.removeWhere((r) => r.toLowerCase() == v.toLowerCase());
      app.recentSearches.insert(0, v);
      if (app.recentSearches.length > 6) app.recentSearches.removeRange(6, app.recentSearches.length);
    });
  }

  Widget _section(String title, int count) => Padding(
        padding: const EdgeInsets.only(top: TSpace.sm),
        child: SectionHeader.flush(title, trailing: TBadge('$count', tone: Tone.peach)),
      );

  Widget _idle(AppState app) => ListView(key: const ValueKey('idle'), padding: const EdgeInsets.all(TSpace.page), children: [
        if (app.recentSearches.isNotEmpty) ...[
          SectionHeader.flush('Recent searches', action: 'Clear all', onAction: () => app.update(app.recentSearches.clear)),
          for (final r in app.recentSearches)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              minTileHeight: TSpace.minTouch,
              leading: const Icon(TIcons.history, size: TIcon.md, color: TColors.outline),
              title: Text(r, style: TText.body),
              onTap: () => _searchFor(r),
              trailing: TIconButton(
                TIcons.close,
                tooltip: 'Remove $r from recent searches',
                filled: false,
                size: TIcon.md,
                edge: TButtonEdge.end,
                color: TColors.outline,
                onPressed: () => app.update(() => app.recentSearches.remove(r)),
              ),
            ),
          const SizedBox(height: TSpace.lg),
        ],
        const SectionHeader.flush('Browse by type'),
        for (final row in const [
          [('Office', 'curries'), ('Student', 'papad_thali')],
          [('Healthy', 'salad_bowl'), ('Rice', 'pulao')],
          [('South Indian', 'dosa'), ('Punjabi', 'paneer')],
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: TSpace.md),
            child: Row(children: [
              for (final (i, (q, photo)) in row.indexed) ...[
                if (i > 0) const SizedBox(width: TSpace.md),
                Expanded(child: PhotoCard(image: ImageRef.asset(FoodImage.asset(photo)), title: q, titleStyle: TText.sectionTitle, height: 108, radius: TRadius.md, onTap: () => _searchFor(q))),
              ],
            ]),
          ),
      ]);

  Widget _mealResult(Kitchen k, Meal m) => TCard(
        padding: const EdgeInsets.all(TSpace.md),
        onTap: () {
          _remember(_query);
          startOrder(context, kitchen: k, meal: k.available ? m : null);
        },
        child: Row(children: [
          FoodImage(m.image, width: 84, height: 92, radius: TRadius.md),
          const SizedBox(width: TSpace.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                VegMark(veg: m.veg),
                const SizedBox(width: TSpace.sm),
                Expanded(child: HighlightText(m.name, query: _query, style: TText.titleSm)),
              ]),
              const SizedBox(height: TSpace.xxs),
              HighlightText(k.name, query: _query, style: TText.bodySm.muted),
              Text('${k.distance}  ·  ${MealSlot.offered.where(m.slots.contains).map((s) => s.label).join(' & ')}', style: TText.caption.muted, maxLines: 1, overflow: TextOverflow.ellipsis),
              const SizedBox(height: TSpace.xxs),
              if (m.price > 0) Text(rupees(m.price), style: TText.titleSm.strong.tint(TColors.success)),
            ]),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    return Scaffold(
      backgroundColor: TColors.canvas,
      appBar: AppBar(
        backgroundColor: TColors.canvas,
        toolbarHeight: 76,
        automaticallyImplyLeading: false,
        titleSpacing: TSpace.page,
        title: Row(children: [
          TIconButton(TIcons.back, tooltip: 'Back', edge: TButtonEdge.start, onPressed: () => Navigator.pop(context)),
          const SizedBox(width: TSpace.xs),
          Expanded(
            child: Hero(
              tag: 'tifbox-search',
              child: Material(type: MaterialType.transparency, child: TSearchField(controller: _q, autofocus: true, onChanged: _onChanged, onSubmitted: _searchFor)),
            ),
          ),
        ]),
      ),
      body: AnimatedSwitcher(
        duration: TMotion.of(context, TMotion.surfaceEnter),
        child: _query.isEmpty
            ? _idle(app)
            : AsyncView<List<Object>>(
                key: ValueKey('q-$_query-${app.scenario}'),
                // Searches the kitchens already on the phone, so results are there at once.
                load: () async => Api.searchIn(await app.loadKitchens(), _query),
                cached: () => switch (app.knownKitchens) { final all? => Api.searchIn(all, _query), null => null },
                refreshable: false,
                errorCompact: true,
                skeleton: const ListSkeleton(rows: 5, height: 96),
                isEmpty: (r) => r.isEmpty,
                empty: EmptyState(
                  compact: true,
                  icon: TIcons.searchOff,
                  title: 'No results for "$_query"',
                  message: 'Check the spelling, or try a thali type like "Student" or "Healthy".',
                  actionLabel: 'Browse all kitchens',
                  onAction: () => context.replace(const KitchenListingScreen()),
                  secondaryLabel: 'Clear search',
                  onSecondary: () {
                    _q.clear();
                    setState(() => _query = '');
                  },
                ),
                builder: (context, results, _) {
                  final ks = results.whereType<Kitchen>().toList();
                  final ms = results.whereType<(Kitchen, Meal)>().toList();
                  return ListView(
                    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(TSpace.page, TSpace.sm, TSpace.page, TSpace.xl),
                    children: [
                      Semantics(liveRegion: true, child: Text('${results.length} results for "$_query"', style: TText.label.muted)),
                      if (ks.isNotEmpty) ...[
                        _section('Kitchens', ks.length),
                        for (final k in ks)
                          Padding(padding: const EdgeInsets.only(bottom: TSpace.md), child: KitchenRow(k)),
                      ],
                      if (ms.isNotEmpty) ...[
                        _section('Meals', ms.length),
                        for (final (k, m) in ms)
                          Padding(padding: const EdgeInsets.only(bottom: TSpace.md), child: _mealResult(k, m)),
                      ],
                    ],
                  );
                },
              ),
      ),
    );
  }
}

// ============================================================ 15 Filter & sort (bottom sheet)

/// Every single cuisine served nearby: "Punjabi, North Indian" counts as two.
List<String> cuisinesOf(List<Kitchen> list) => {for (final k in list) ...k.cuisine.split(RegExp(r'\s*[,&/·|]\s*'))}.where((c) => c.isNotEmpty).toList()..sort();

Future<KitchenFilter?> showFilterSheet(BuildContext context, KitchenFilter initial) {
  final near = context.api.nearbyNow;
  return showTSheet<KitchenFilter>(
    context,
    title: 'Filter & sort',
    builder: (_) => FilterSheetBody(initial, cuisines: cuisinesOf(near), countMatches: (f) => f.apply(near).length),
  );
}

// ============================================================ 16 Change location

/// Same picker as the first journey step, on its own.
class ChangeLocationScreen extends StatelessWidget {
  const ChangeLocationScreen({super.key});

  @override
  Widget build(BuildContext context) => const Scaffold(appBar: TAppBar(title: 'Delivery Location'), body: LocationStep(standalone: true));
}
