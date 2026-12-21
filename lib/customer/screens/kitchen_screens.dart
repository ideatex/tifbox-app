import 'dart:async';

import '../../core/ui.dart';
import '../../data/app_state.dart';
import '../../data/mock_data.dart' show kitchens;
import '../../data/models.dart';
import '../widgets/cart_bar.dart';
import '../widgets/filter_bar.dart';
import '../widgets/kitchen_cards.dart';
import 'menu_screen.dart';
import 'onboarding_screens.dart';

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
  int _gen = 0;

  void _set(KitchenFilter f) {
    setState(() {
      _f = f;
      _gen++;
    });
    if (!widget.favoritesOnly) context.appRead.update(() => context.appRead.kitchenFilter = f);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    return Scaffold(
      backgroundColor: TColors.canvas,
      bottomNavigationBar: const CartBar(docked: true),
      appBar: TAppBar(
        background: TColors.canvas,
        title: widget.favoritesOnly ? 'Saved Kitchens' : (widget.title ?? 'Nearby Kitchens'),
        subtitle: 'Verified kitchens within ${app.radiusKm.round()} km',
        actions: [
          TIconButton(Icons.search_rounded, tooltip: 'Search', onPressed: () => context.push(const SearchScreen())),
        ],
      ),
      body: Column(children: [
        KitchenFilterBar(filter: _f, onChanged: _set),
        Expanded(
          child: AsyncView<List<Kitchen>>(
            key: ValueKey('list-$_gen-${app.scenario}-${app.favorites.length}'),
            load: () async {
              final l = await context.api.nearbyKitchens(filter: _f);
              return widget.favoritesOnly ? l.where((k) => app.favorites.contains(k.id)).toList() : l;
            },
            skeleton: ListView.separated(
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.all(TSpace.page),
              itemCount: 3,
              separatorBuilder: (_, _) => const SizedBox(height: TSpace.lg),
              itemBuilder: (_, _) => const Shimmer(child: KitchenCardSkeleton()),
            ),
            isEmpty: (l) => l.isEmpty,
            empty: widget.favoritesOnly
                ? EmptyState(
                    icon: Icons.favorite_border_rounded,
                    title: 'No saved kitchens yet',
                    message: 'Tap the heart on any kitchen to keep it here for quick reordering.',
                    actionLabel: 'Browse kitchens',
                    onAction: () => context.replace(const KitchenListingScreen()),
                  )
                : EmptyState(
                    icon: Icons.search_off_rounded,
                    title: 'No kitchens match these filters',
                    message: 'Try removing a filter or increasing your delivery radius.',
                    actionLabel: 'Reset filters',
                    onAction: () => _set(const KitchenFilter()),
                  ),
            builder: (context, list, _) => ListView.separated(
              padding: const EdgeInsets.fromLTRB(TSpace.page, TSpace.xs, TSpace.page, TSpace.xl),
              physics: const AlwaysScrollableScrollPhysics(),
              itemCount: list.length + 1,
              separatorBuilder: (_, i) => SizedBox(height: i == 0 ? TSpace.md : TSpace.xl),
              itemBuilder: (_, i) => i == 0
                  ? Text('${list.length} ${list.length == 1 ? 'kitchen' : 'kitchens'} · ${_f.sort}', style: TText.label.muted)
                  : _StaggerIn(index: i, child: KitchenCard(list[i - 1])),
            ),
          ),
        ),
      ]),
    );
  }
}

/// List item entrance: fade + rise, staggered by index.
class _StaggerIn extends StatelessWidget {
  const _StaggerIn({required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: TMotion.of(context, Duration(milliseconds: 280 + (index.clamp(0, 6)) * 70)),
        curve: TMotion.enterCurve,
        builder: (context, v, c) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 24 * (1 - v)), child: c)),
        child: child,
      );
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
        padding: const EdgeInsets.only(top: TSpace.sm, bottom: TSpace.xs),
        child: Row(children: [
          Text(title, style: TText.sectionTitle),
          const SizedBox(width: TSpace.sm),
          TBadge('$count', tone: Tone.peach),
        ]),
      );

  Widget _idle(AppState app) => ListView(key: const ValueKey('idle'), padding: const EdgeInsets.all(TSpace.page), children: [
        if (app.recentSearches.isNotEmpty) ...[
          Row(children: [
            Expanded(child: Text('Recent searches', style: TText.sectionTitle)),
            TButton.text('Clear all', edge: TButtonEdge.end, onPressed: () => app.update(app.recentSearches.clear)),
          ]),
          for (final r in app.recentSearches)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              minTileHeight: TSpace.minTouch,
              leading: const Icon(Icons.history_rounded, size: TIcon.md, color: TColors.outline),
              title: Text(r, style: TText.body),
              onTap: () => _searchFor(r),
              trailing: TIconButton(
                Icons.close_rounded,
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
        Text('Browse by type', style: TText.sectionTitle),
        const SizedBox(height: TSpace.md),
        Wrap(spacing: TSpace.sm, runSpacing: TSpace.sm, children: [
          for (final (icon, q) in const [
            (Icons.work_rounded, 'Office'),
            (Icons.school_rounded, 'Student'),
            (Icons.eco_rounded, 'Healthy'),
            (Icons.rice_bowl_rounded, 'Rice'),
            (Icons.set_meal_rounded, 'South Indian'),
            (Icons.local_dining_rounded, 'Punjabi'),
          ])
            TChip(q, selected: false, icon: icon, onTap: () => _searchFor(q)),
        ]),
        const SizedBox(height: TSpace.xl),
        Text('Popular near you', style: TText.sectionTitle),
        const SizedBox(height: TSpace.sm),
        for (final (icon, label, q) in const [
          (Icons.restaurant_menu_rounded, 'Office Thali · Lunch & Dinner', 'Office'),
          (Icons.eco_rounded, 'Healthy Thali · Low oil', 'Healthy'),
          (Icons.storefront_rounded, "Amma's Spice Kitchen (1.2 km)", 'Amma'),
          (Icons.school_rounded, 'Student Thali under ₹110', 'Student'),
        ])
          TListTile(title: label, icon: icon, inset: false, dense: true, trailing: const Icon(Icons.north_west_rounded, size: TIcon.sm, color: TColors.outline), onTap: () => _searchFor(q)),
      ]);

  Widget _mealResult(Kitchen k, Meal m) => TCard(
        padding: const EdgeInsets.all(TSpace.md),
        onTap: () {
          _remember(_query);
          orderFrom(context, k, meal: m);
        },
        child: Row(children: [
          FoodImage(m.image, width: 72, height: 72, radius: TRadius.md),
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
              Text('${k.distance}  ·  ${m.slots.length == MealSlot.values.length ? 'All meals' : m.slots.map((s) => s.label).join(' & ')}', style: TText.caption.muted, maxLines: 1, overflow: TextOverflow.ellipsis),
              const SizedBox(height: TSpace.xxs),
              Text(rupees(m.price), style: TText.titleSm.brand),
            ]),
          ),
          const SizedBox(width: TSpace.sm),
          QuantityStepper(value: 0, compact: true, width: 68, onChanged: (_) {
            _remember(_query);
            orderFrom(context, k, meal: m);
          }),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    return Scaffold(
      backgroundColor: TColors.canvas,
      bottomNavigationBar: const CartBar(docked: true),
      appBar: AppBar(
        backgroundColor: TColors.canvas,
        toolbarHeight: 72,
        automaticallyImplyLeading: false,
        titleSpacing: TSpace.lg,
        title: Row(children: [
          TIconButton(Icons.arrow_back_rounded, tooltip: 'Back', onPressed: () => Navigator.pop(context)),
          const SizedBox(width: TSpace.sm),
          Expanded(
            child: Hero(
              tag: 'tifbox-search',
              child: Material(type: MaterialType.transparency, child: TSearchField(controller: _q, autofocus: true, onChanged: _onChanged, onSubmitted: _searchFor)),
            ),
          ),
          const SizedBox(width: TSpace.xs),
        ]),
      ),
      body: AnimatedSwitcher(
        duration: TMotion.of(context, TMotion.surfaceEnter),
        child: _query.isEmpty
            ? _idle(app)
            : AsyncView<List<Object>>(
                key: ValueKey('q-$_query-${app.scenario}'),
                load: () => context.api.search(_query),
                refreshable: false,
                errorCompact: true,
                skeleton: const ListSkeleton(rows: 5, height: 96),
                isEmpty: (r) => r.isEmpty,
                empty: EmptyState(
                  compact: true,
                  icon: Icons.search_off_rounded,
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

Future<KitchenFilter?> showFilterSheet(BuildContext context, KitchenFilter initial) {
  final radius = context.appRead.radiusKm;
  final near = kitchens.where((k) => k.distanceKm <= radius).toList();
  return showTSheet<KitchenFilter>(context, title: 'Filter & sort', builder: (_) => FilterSheetBody(initial, countMatches: (f) => f.apply(near).length));
}

// ============================================================ 16 Change location

class ChangeLocationScreen extends StatefulWidget {
  const ChangeLocationScreen({super.key});

  @override
  State<ChangeLocationScreen> createState() => _ChangeLocationScreenState();
}

class _ChangeLocationScreenState extends State<ChangeLocationScreen> {
  late double _radius = context.appRead.radiusKm;
  late String? _selected = context.appRead.deliveryAddress?.id;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    return Scaffold(
      appBar: const TAppBar(title: 'Delivery Location'),
      body: ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, TSpace.xs, TSpace.page, TSpace.xl), children: [
        SearchLauncher(hint: 'Search area, street, or landmark...', onTap: () => context.push(const SelectLocationScreen(returnOnConfirm: true))),
        const SizedBox(height: TSpace.md),
        TCard(
          padding: EdgeInsets.zero,
          child: TListTile(
            icon: Icons.my_location_rounded,
            title: 'Use Current Location',
            subtitle: 'GPS · Indiranagar, Bengaluru',
            onTap: () async {
              final ok = await context.push<bool>(const SelectLocationScreen(fromGps: true, returnOnConfirm: true));
              if (ok == true && context.mounted) Navigator.pop(context);
            },
          ),
        ),
        const SizedBox(height: TSpace.xl),
        Row(children: [
          Expanded(child: Text('Discovery Radius', style: TText.sectionTitle)),
          TBadge('${_radius.round()} km', tone: Tone.peach),
        ]),
        const SizedBox(height: TSpace.sm),
        Text('Kitchens further away may take longer to deliver.', style: TText.bodySm.muted),
        const SizedBox(height: TSpace.md),
        Wrap(spacing: TSpace.sm, children: [
          for (final r in const [2.0, 5.0, 8.0, 10.0]) TChip('${r.round()} km', selected: _radius == r, onTap: () => setState(() => _radius = r)),
        ]),
        const SizedBox(height: TSpace.xl),
        Text('Saved Addresses', style: TText.sectionTitle),
        const SizedBox(height: TSpace.md),
        for (final a in app.addresses)
          Padding(
            padding: const EdgeInsets.only(bottom: TSpace.md),
            child: AddressOptionCard(address: a, selected: _selected == a.id, onTap: () => setState(() => _selected = a.id)),
          ),
        if (app.addresses.isEmpty) const EmptyState(compact: true, icon: Icons.location_off_rounded, title: 'No saved addresses', message: 'Search or use your current location to add one.'),
      ]),
      bottomNavigationBar: StickyBar(
        child: TButton('Confirm Location', onPressed: () {
          app.update(() {
            app.radiusKm = _radius;
            final a = app.addresses.where((x) => x.id == _selected);
            if (a.isNotEmpty) app.deliveryAddress = a.first;
          });
          showTSnack(context, 'Showing kitchens within ${_radius.round()} km', tone: SnackTone.success);
          Navigator.pop(context);
        }),
      ),
    );
  }
}

/// Radio-style address card (Change Location, Delivery Address).
class AddressOptionCard extends StatelessWidget {
  const AddressOptionCard({super.key, required this.address, required this.selected, required this.onTap, this.showPhone = false});
  final Address address;
  final bool selected;
  final VoidCallback onTap;
  final bool showPhone;

  @override
  Widget build(BuildContext context) => TSelectCard(
        selected: selected,
        icon: address.icon,
        alignTop: true,
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Flexible(child: Text(address.label, style: TText.titleMd, maxLines: 1, overflow: TextOverflow.ellipsis)),
            if (address.isDefault) ...[const SizedBox(width: TSpace.sm), const TBadge.status('Default', tone: Tone.neutral)],
          ]),
          const SizedBox(height: TSpace.xxs),
          Text(address.line, style: TText.bodySm.muted),
          if (showPhone) ...[const SizedBox(height: TSpace.xs), Text('Phone: ${address.phone}', style: TText.bodySm.muted)],
        ]),
      );
}
