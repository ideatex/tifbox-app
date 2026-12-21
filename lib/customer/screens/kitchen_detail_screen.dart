import 'package:flutter/services.dart';

import '../../core/launch.dart';
import '../../core/ui.dart';
import '../../data/app_state.dart';
import '../../data/mock_data.dart' show kitchens, plansFor, reviews;
import '../../data/models.dart';
import '../widgets/cart_bar.dart';
import '../widgets/kitchen_cards.dart';
import 'menu_screen.dart';

// ============================================================ 17 Kitchen detail

class KitchenDetailScreen extends StatefulWidget {
  const KitchenDetailScreen({super.key, required this.kitchenId, this.scrollToPlans = false});
  final String kitchenId;
  final bool scrollToPlans;

  @override
  State<KitchenDetailScreen> createState() => _KitchenDetailScreenState();
}

class _KitchenDetailScreenState extends State<KitchenDetailScreen> {
  static const _heroH = 300.0;
  static const _overlap = 56.0;

  final _scroll = ScrollController();
  final _menuKey = GlobalKey();
  final _plansKey = GlobalKey();
  final _reviewsKey = GlobalKey();
  final _aboutKey = GlobalKey();
  bool _collapsed = false;
  int _jump = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      final c = _scroll.offset > _heroH - 120;
      if (c != _collapsed) setState(() => _collapsed = c);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _scrollTo(GlobalKey key) {
    final ctx = key.currentContext;
    if (ctx == null || !_scroll.hasClients) return;
    // Land the section just below the solid top bar.
    final box = ctx.findRenderObject()! as RenderBox;
    final top = MediaQuery.paddingOf(context).top + 64;
    final y = box.localToGlobal(Offset.zero).dy;
    final target = (_scroll.offset + y - top - TSpace.sm).clamp(0.0, _scroll.position.maxScrollExtent);
    _scroll.animateTo(target, duration: TMotion.emphasis, curve: TMotion.enterCurve);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final topPad = MediaQuery.paddingOf(context).top;
    return AsyncView<Kitchen>(
      key: ValueKey('kd-${widget.kitchenId}-${app.scenario}'),
      load: () => context.api.kitchen(widget.kitchenId),
      refreshable: false,
      skeleton: const Scaffold(body: _DetailSkeleton()),
      builder: (context, k, _) {
        if (widget.scrollToPlans) {
          WidgetsBinding.instance.addPostFrameCallback((_) => Future.delayed(const Duration(milliseconds: 350), () {
                if (mounted) _scrollTo(_plansKey);
              }));
        }
        final similar = kitchens.where((x) => x.id != k.id).toList()..sort((a, b) => (a.cuisine == k.cuisine ? 0 : 1).compareTo(b.cuisine == k.cuisine ? 0 : 1));
        final jumps = [_menuKey, _plansKey, _reviewsKey, _aboutKey];
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: _collapsed ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light,
          child: Scaffold(
            backgroundColor: TColors.canvas,
            body: Stack(children: [
              CustomScrollView(controller: _scroll, slivers: [
                // Photo with the info card overlapping its bottom edge.
                SliverToBoxAdapter(
                  child: Stack(children: [
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: _heroH + topPad,
                      child: Hero(
                        tag: 'kitchen-${k.id}',
                        child: ImageCarousel(images: k.images, height: _heroH + topPad, label: k.name, bottomInset: _overlap),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.fromLTRB(TSpace.page, _heroH + topPad - _overlap, TSpace.page, 0),
                      child: _InfoCard(k, onReviews: () => context.push(ReviewsScreen(kitchen: k))),
                    ),
                  ]),
                ),
                SliverToBoxAdapter(child: _Contact(k)),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(TSpace.page, TSpace.lg, TSpace.page, 0),
                    child: TSegmented(
                      labels: const ['Menu', 'Plans', 'Reviews', 'About'],
                      index: _jump,
                      onChanged: (i) {
                        setState(() => _jump = i);
                        _scrollTo(jumps[i]);
                      },
                    ),
                  ),
                ),
                SliverToBoxAdapter(child: _Section('Menu', key: _menuKey, subtitle: 'Fresh daily · served in steel tiffins', child: _MenuTabs(k))),
                SliverToBoxAdapter(child: _Section('Subscription Plans', key: _plansKey, subtitle: 'Office Thali pricing · save up to 18%', child: _PlansPreview(k))),
                SliverToBoxAdapter(
                  child: _Section(
                    'Customer Reviews',
                    key: _reviewsKey,
                    action: 'See all ${k.reviewCount}',
                    onAction: () => context.push(ReviewsScreen(kitchen: k)),
                    child: Column(children: [for (final r in reviews.take(2)) Padding(padding: const EdgeInsets.only(bottom: TSpace.md), child: ReviewCard(r))]),
                  ),
                ),
                SliverToBoxAdapter(child: _Section('About Kitchen', key: _aboutKey, child: _About(k))),
                SliverToBoxAdapter(child: _Section('Daily Meal Timings', child: _Timings(k))),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(top: TSpace.lg, bottom: TSpace.xl),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const SectionHeader('Similar Kitchens'),
                      SizedBox(
                        height: FeaturedKitchenCard.railHeight(context),
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.sm),
                          itemCount: similar.take(4).length,
                          separatorBuilder: (_, _) => const SizedBox(width: TSpace.lg),
                          itemBuilder: (_, i) => FeaturedKitchenCard(similar[i]),
                        ),
                      ),
                    ]),
                  ),
                ),
              ]),
              // Floating top bar: clear over the photo, solid once scrolled.
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: AnimatedContainer(
                  duration: TMotion.surfaceEnter,
                  curve: TMotion.enterCurve,
                  padding: EdgeInsets.only(top: topPad),
                  decoration: BoxDecoration(
                    color: _collapsed ? TColors.canvas : Colors.transparent,
                    border: Border(bottom: BorderSide(color: _collapsed ? TColors.hairline : Colors.transparent)),
                  ),
                  child: SizedBox(
                    height: 64,
                    child: Row(children: [
                      const SizedBox(width: TSpace.lg),
                      TIconButton(Icons.arrow_back_rounded, tooltip: 'Back', onPressed: () => Navigator.maybePop(context)),
                      const SizedBox(width: TSpace.sm),
                      Expanded(
                        child: AnimatedOpacity(
                          opacity: _collapsed ? 1 : 0,
                          duration: TMotion.stateChange,
                          child: Text(k.name, style: TText.headlineSm, maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                      ),
                      TIconButton(Icons.ios_share_rounded, tooltip: 'Share', onPressed: () {
                        Clipboard.setData(ClipboardData(text: 'https://tifboxmeals.com/kitchen/${k.id}'));
                        showTSnack(context, 'Kitchen link copied', tone: SnackTone.success);
                      }),
                      FavoriteButton(active: app.favorites.contains(k.id), onChanged: () => app.toggleFavorite(k.id), size: 40),
                      const SizedBox(width: TSpace.lg),
                    ]),
                  ),
                ),
              ),
            ]),
            // Once something from this kitchen is in the cart, the footer
            // becomes the way to it.
            bottomNavigationBar: app.cart.kitchen?.id == k.id && !app.cart.isEmpty ? const CartBar(docked: true) : StickyBar(
              child: Row(children: [
                Expanded(flex: 2, child: TButton.secondary('View Plans', onPressed: () => _scrollTo(_plansKey))),
                const SizedBox(width: TSpace.md),
                Expanded(
                  flex: 3,
                  child: TButton('Select Meals', trailingIcon: Icons.arrow_forward_rounded, onPressed: () async {
                    if (await confirmStartCart(context, k) && context.mounted) context.push(const MenuScreen());
                  }),
                ),
              ]),
            ),
          ),
        );
      },
    );
  }
}

/// White card overlapping the hero photo: identity, offer and three key
/// stats (rating, delivery time, price), as in the reference detail page.
class _InfoCard extends StatelessWidget {
  const _InfoCard(this.k, {required this.onReviews});
  final Kitchen k;
  final VoidCallback onReviews;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(TSpace.lg, TSpace.lg, TSpace.lg, TSpace.md),
        decoration: BoxDecoration(color: TColors.surface, borderRadius: BorderRadius.circular(TRadius.xl), border: Border.all(color: TColors.hairline), boxShadow: TShadow.soft),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (k.offer != null) ...[TBadge.offer(k.offer!), const SizedBox(height: TSpace.sm)],
          Row(children: [
            Flexible(child: Text(k.name, style: TText.headline, maxLines: 2)),
            const SizedBox(width: TSpace.sm),
            const VerifiedBadge(size: TIcon.md),
          ]),
          const SizedBox(height: TSpace.xs),
          Row(children: [
            DietBadge(k.diet),
            const SizedBox(width: TSpace.sm),
            Flexible(child: Text('${k.cuisine} · ${k.distance}', style: TText.bodySm.muted, maxLines: 1, overflow: TextOverflow.ellipsis)),
          ]),
          const SizedBox(height: TSpace.md),
          const Divider(),
          const SizedBox(height: TSpace.sm),
          IntrinsicHeight(
            child: Row(children: [
              Expanded(
                child: Pressable(
                  onTap: onReviews,
                  semanticLabel: 'Rated ${k.rating}, ${k.reviewCount} reviews. Open reviews',
                  child: _Stat(
                    label: 'Rating',
                    value: RatingPill(k.rating, count: k.reviewCount, inline: true),
                  ),
                ),
              ),
              const VerticalDivider(width: 1),
              Expanded(child: _Stat(label: 'Delivery', value: Text('25–35 min', style: TText.titleSm))),
              const VerticalDivider(width: 1),
              Expanded(child: _Stat(label: 'Thali from', value: Text('${rupees(k.startingPrice)}/meal', style: TText.titleSm))),
            ]),
          ),
          if (k.fssai) ...[
            const SizedBox(height: TSpace.sm),
            const Center(child: TBadge('FSSAI verified · steel tiffins', tone: Tone.success, icon: Icons.shield_rounded, dense: true)),
          ],
        ]),
      );
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});
  final String label;
  final Widget value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: TSpace.xs),
        child: Column(children: [
          Text(label, style: TText.caption.muted),
          const SizedBox(height: TSpace.xs),
          FittedBox(fit: BoxFit.scaleDown, child: value),
        ]),
      );
}

/// Address with one-tap directions, call and WhatsApp. One row, so the menu
/// starts higher on the page.
class _Contact extends StatelessWidget {
  const _Contact(this.k);
  final Kitchen k;

  @override
  Widget build(BuildContext context) {
    void maps() => openMaps(context, '${k.name} ${k.area} Bengaluru');
    return Padding(
      padding: const EdgeInsets.fromLTRB(TSpace.page, TSpace.md, TSpace.lg, 0),
      child: Row(children: [
        Expanded(
          child: Pressable(
            onTap: maps,
            semanticLabel: 'Open ${k.area} in maps',
            child: Row(children: [
              const Icon(Icons.location_on_rounded, size: TIcon.md, color: TColors.primary),
              const SizedBox(width: TSpace.sm),
              Expanded(child: Text('${k.area}, Bengaluru', style: TText.body.muted, maxLines: 2, overflow: TextOverflow.ellipsis)),
            ]),
          ),
        ),
        const SizedBox(width: TSpace.sm),
        TIconButton(Icons.directions_rounded, tooltip: 'Directions', color: TColors.primary, onPressed: maps),
        TIconButton(Icons.call_rounded, tooltip: 'Call kitchen', color: TColors.primary, onPressed: () => callNumber(context, k.phone)),
        TIconButton(Icons.chat_rounded, tooltip: 'WhatsApp kitchen', color: TColors.success, onPressed: () => openWhatsApp(context, k.phone)),
      ]),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title, {super.key, required this.child, this.subtitle, this.action, this.onAction});
  final String title;
  final String? subtitle;
  final String? action;
  final VoidCallback? onAction;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: TSpace.lg),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SectionHeader(title, subtitle: subtitle, action: action, onAction: onAction),
          Padding(padding: const EdgeInsets.symmetric(horizontal: TSpace.page), child: child),
        ]),
      );
}

class _About extends StatefulWidget {
  const _About(this.k);
  final Kitchen k;

  @override
  State<_About> createState() => _AboutState();
}

class _AboutState extends State<_About> {
  bool _more = false;

  @override
  Widget build(BuildContext context) => TCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AnimatedSize(
            duration: TMotion.surfaceEnter,
            alignment: Alignment.topCenter,
            child: Text(
              '${widget.k.about} All meals are packed in sealed stainless-steel tiffins that our partner collects on your next delivery.',
              style: TText.body.muted,
              maxLines: _more ? null : 3,
              overflow: _more ? null : TextOverflow.ellipsis,
            ),
          ),
          TButton.text(_more ? 'Show less' : 'Read more', edge: TButtonEdge.start, onPressed: () => setState(() => _more = !_more)),
          const Divider(),
          const SizedBox(height: TSpace.md),
          Wrap(spacing: TSpace.sm, runSpacing: TSpace.sm, children: const [
            TBadge('Cold-pressed oils', tone: Tone.neutral, icon: Icons.water_drop_rounded),
            TBadge('No preservatives', tone: Tone.neutral, icon: Icons.block_rounded),
            TBadge('Hygiene checked', tone: Tone.neutral, icon: Icons.clean_hands_rounded),
          ]),
        ]),
      );
}

class _Timings extends StatelessWidget {
  const _Timings(this.k);
  final Kitchen k;

  @override
  Widget build(BuildContext context) => TCard(
        padding: const EdgeInsets.symmetric(horizontal: TSpace.lg, vertical: TSpace.sm),
        child: Column(children: [
          for (final s in MealSlot.values) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: TSpace.sm),
              child: Row(children: [
                IconWell(s.icon, color: k.slots.contains(s) ? TColors.primary : TColors.outline),
                const SizedBox(width: TSpace.md),
                Expanded(child: Text(s.label, style: TText.titleSm.tint(k.slots.contains(s) ? TColors.onSurface : TColors.outline))),
                k.slots.contains(s)
                    ? Text(k.timings[s] ?? s.window, style: TText.mono.copyWith(color: TColors.onSurface))
                    : const TBadge.status('Not served', tone: Tone.neutral),
              ]),
            ),
            if (s != MealSlot.dinner) const Divider(),
          ],
        ]),
      );
}

class _MenuTabs extends StatefulWidget {
  const _MenuTabs(this.k);
  final Kitchen k;

  @override
  State<_MenuTabs> createState() => _MenuTabsState();
}

class _MenuTabsState extends State<_MenuTabs> {
  late MealSlot _slot = widget.k.slots.contains(MealSlot.lunch) ? MealSlot.lunch : widget.k.slots.first;

  /// ADD from the page itself, into the slot being viewed. Asks first if the
  /// cart belongs to another kitchen.
  Future<void> _setQty(Meal m, int q) async {
    if (!await confirmStartCart(context, widget.k) || !mounted) return;
    if (context.appRead.setMenuQty(_slot, m, q)) {
      showTSnack(context, 'The trial covers one slot, so your cart is now a single order.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = context.app.cart;
    final meals = widget.k.meals.where((m) => m.slots.contains(_slot)).toList();
    return Column(children: [
      TSegmented(
        tonal: true,
        labels: [for (final s in MealSlot.values) s.label],
        enabled: [for (final s in MealSlot.values) widget.k.slots.contains(s)],
        index: _slot.index,
        onChanged: (i) => setState(() => _slot = MealSlot.values[i]),
      ),
      const SizedBox(height: TSpace.md),
      AnimatedSwitcher(
        duration: TMotion.surfaceEnter,
        child: Column(
          key: ValueKey(_slot),
          children: [
            for (final m in meals)
              Column(children: [
                MealCard(
                  meal: m,
                  qty: cart.kitchen?.id == widget.k.id ? (cart.qty[(_slot, m.id)] ?? 0) : 0,
                  onQty: (q) => _setQty(m, q),
                  onTap: () => orderFrom(context, widget.k, meal: m),
                ),
                if (m != meals.last) const DashedDivider(),
              ]),
            if (meals.isEmpty) const EmptyState(compact: true, icon: Icons.no_meals_rounded, title: 'Not served in this slot', message: 'Pick another slot to see the menu.'),
          ],
        ),
      ),
    ]);
  }
}

class _PlansPreview extends StatelessWidget {
  const _PlansPreview(this.k);
  final Kitchen k;

  @override
  Widget build(BuildContext context) {
    final office = k.meals.firstWhere((m) => m.type == ThaliType.office);
    final plans = plansFor(office);
    PlanOption p(PlanKind kind) => plans.firstWhere((x) => x.kind == kind);
    final items = [p(PlanKind.trial), p(PlanKind.weekly), p(PlanKind.halfMonthly), p(PlanKind.monthly)];
    return Column(children: [
      for (final it in items)
        Padding(
          padding: const EdgeInsets.only(bottom: TSpace.sm),
          child: TCard(
            border: it.kind == PlanKind.monthly ? TColors.secondaryContainer : null,
            onTap: () => orderFrom(context, k),
            child: Row(children: [
              IconWell(it.kind == PlanKind.trial ? Icons.science_rounded : Icons.calendar_month_rounded),
              const SizedBox(width: TSpace.md),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Text(it.kind == PlanKind.trial ? 'Trial · 3 Days' : it.kind.label, style: TText.titleMd),
                    if (it.saveTag != null) ...[const SizedBox(width: TSpace.sm), TBadge.status(it.saveTag!, tone: Tone.success)],
                  ]),
                  Text(it.kind == PlanKind.trial ? '1 meal/day · try before you subscribe' : '${it.kind.days} days · One, Two or Three Time', style: TText.bodySm.muted),
                ]),
              ),
              const SizedBox(width: TSpace.sm),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text('from', style: TText.caption.muted),
                Text(rupees(it.price), style: TText.titleMd.brand),
              ]),
            ]),
          ),
        ),
    ]);
  }
}

class ReviewCard extends StatelessWidget {
  const ReviewCard(this.r, {super.key, this.showKitchen = false});
  final Review r;
  final bool showKitchen;

  @override
  Widget build(BuildContext context) => TCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Initials(showKitchen ? (r.kitchen ?? r.name) : r.name, size: 40),
            const SizedBox(width: TSpace.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(showKitchen ? (r.kitchen ?? '') : r.name, style: TText.titleSm),
                Text(r.context, style: TText.bodySm.muted),
                if (!showKitchen) Text(r.ago, style: TText.bodySm.muted),
              ]),
            ),
            RatingPill(r.rating),
          ]),
          const SizedBox(height: TSpace.md),
          Text('"${r.text}"', style: TText.body),
        ]),
      );
}

class _DetailSkeleton extends StatelessWidget {
  const _DetailSkeleton();

  @override
  Widget build(BuildContext context) => const Shimmer(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SkeletonBox(height: 320, radius: 0, width: double.infinity),
          Padding(
            padding: EdgeInsets.all(TSpace.page),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SkeletonBox(width: 240, height: 26),
              SizedBox(height: TSpace.md),
              SkeletonBox(width: 200, height: 14),
              SizedBox(height: TSpace.lg),
              Row(children: [SkeletonBox(width: 60, height: 26), SizedBox(width: TSpace.sm), SkeletonBox(width: 90, height: 14)]),
              SizedBox(height: TSpace.page),
              Row(children: [Expanded(child: SkeletonBox(height: 44, radius: 99)), SizedBox(width: TSpace.md), Expanded(child: SkeletonBox(height: 44, radius: 99))]),
              SizedBox(height: TSpace.section),
              SkeletonBox(width: 140, height: 18),
              SizedBox(height: TSpace.md),
              SkeletonBox(height: 110, radius: 16, width: double.infinity),
            ]),
          ),
        ]),
      );
}

// ============================================================ 20 Customer reviews

class ReviewsScreen extends StatefulWidget {
  const ReviewsScreen({super.key, required this.kitchen});
  final Kitchen kitchen;

  @override
  State<ReviewsScreen> createState() => _ReviewsScreenState();
}

class _ReviewsScreenState extends State<ReviewsScreen> {
  int? _stars;

  @override
  Widget build(BuildContext context) {
    final k = widget.kitchen;
    final app = context.app;
    return Scaffold(
      appBar: TAppBar(title: 'Customer Reviews', subtitle: k.name),
      body: AsyncView<List<Review>>(
        key: ValueKey('rv-${app.scenario}'),
        load: () => context.api.reviewsFor(k.id),
        isEmpty: (l) => l.isEmpty,
        empty: const EmptyState(icon: Icons.rate_review_rounded, title: 'No reviews yet', message: 'Be the first to review after your first tiffin from this kitchen.'),
        builder: (context, list, _) {
          final shown = _stars == null ? list : list.where((r) => r.rating.floor() == _stars).toList();
          return ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, TSpace.xs, TSpace.page, TSpace.xl), physics: const AlwaysScrollableScrollPhysics(), children: [
            TCard(
              child: Row(children: [
                Column(children: [
                  Text(k.rating.toStringAsFixed(1), style: TText.displayLg),
                  Row(children: List.generate(5, (i) => Icon(i < k.rating.round() ? Icons.star_rounded : Icons.star_border_rounded, size: TIcon.sm, color: TColors.success))),
                  const SizedBox(height: TSpace.xs),
                  Text('${k.reviewCount} verified orders', style: TText.bodySm.muted),
                ]),
                const SizedBox(width: TSpace.xl),
                Expanded(
                  child: Column(children: [
                    for (final (s, pct) in const [(5, .82), (4, .12), (3, .04), (2, .01), (1, .01)])
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: TSpace.xxs),
                        child: Row(children: [
                          SizedBox(width: 26, child: Row(children: [Text('$s', style: TText.label), const Icon(Icons.star_rounded, size: TIcon.xs, color: TColors.onSurfaceVariant)])),
                          Expanded(
                            child: TProgressLine(pct, color: TColors.success),
                          ),
                          SizedBox(width: 36, child: Text('${(pct * 100).round()}%', textAlign: TextAlign.right, style: TText.bodySm.muted)),
                        ]),
                      ),
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: TSpace.lg),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                TChip('All', selected: _stars == null, onTap: () => setState(() => _stars = null)),
                for (final s in [5, 4, 3]) ...[const SizedBox(width: TSpace.sm), TChip('$s', icon: Icons.star_rounded, selected: _stars == s, onTap: () => setState(() => _stars = s))],
              ]),
            ),
            const SizedBox(height: TSpace.lg),
            if (shown.isEmpty) const EmptyState(compact: true, icon: Icons.filter_alt_off_rounded, title: 'No reviews with this rating', message: 'Try another star filter.'),
            for (final r in shown) Padding(padding: const EdgeInsets.only(bottom: TSpace.md), child: ReviewCard(r)),
          ]);
        },
      ),
    );
  }
}
