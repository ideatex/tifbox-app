import 'package:flutter/services.dart';

import '../../core/launch.dart';
import '../../core/ui.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../widgets/kitchen_cards.dart';
import 'journey_screen.dart';

// ============================================================ 17 Kitchen detail

class KitchenDetailScreen extends StatefulWidget {
  const KitchenDetailScreen({super.key, required this.kitchenId});
  final String kitchenId;

  @override
  State<KitchenDetailScreen> createState() => _KitchenDetailScreenState();
}

class _KitchenDetailScreenState extends State<KitchenDetailScreen> {
  static const _heroH = 300.0;
  static const _overlap = 28.0;

  final _scroll = ScrollController();
  final _mealsKey = GlobalKey();
  final _reviewsKey = GlobalKey();
  final _aboutKey = GlobalKey();

  /// The photo is scrolled away. Only the top bar listens to this.
  final _collapsed = ValueNotifier(false);
  int _jump = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() => _collapsed.value = _scroll.offset > _heroH - 120);
  }

  @override
  void dispose() {
    _scroll.dispose();
    _collapsed.dispose();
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
    final app = context.appRead;
    final topPad = MediaQuery.paddingOf(context).top;
    return AsyncView<Kitchen>(
      key: ValueKey('kd-${widget.kitchenId}-${app.scenario}'),
      load: () => app.loadKitchen(widget.kitchenId),
      cached: () => app.knownKitchen(widget.kitchenId),
      refreshable: false,
      skeleton: const Scaffold(body: _DetailSkeleton()),
      builder: (context, k, _) {
        final similar = context.api.nearbyNow.where((x) => x.id != k.id).toList()..sort((a, b) => (a.cuisine == k.cuisine ? 0 : 1).compareTo(b.cuisine == k.cuisine ? 0 : 1));
        final jumps = [_mealsKey, _reviewsKey, _aboutKey];
        return ValueListenableBuilder(
          valueListenable: _collapsed,
          builder: (_, solid, page) => AnnotatedRegion<SystemUiOverlayStyle>(value: solid ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light, child: page!),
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
                        child: ImageCarousel(
                          images: k.images,
                          height: _heroH + topPad,
                          label: k.name,
                          bottomInset: _overlap + TSpace.sm,
                          showCounter: false,
                          dotsRight: true,
                          overlay: (_) => [Positioned(left: TSpace.page, right: TSpace.minTouch * 1.5, bottom: _overlap + TSpace.lg, child: _Title(k))],
                        ),
                      ),
                    ),
                    Container(
                      margin: EdgeInsets.only(top: _heroH + topPad - _overlap),
                      padding: const EdgeInsets.fromLTRB(TSpace.page, TSpace.xl, TSpace.page, 0),
                      decoration: const BoxDecoration(color: TColors.canvas, borderRadius: BorderRadius.vertical(top: Radius.circular(TRadius.xl))),
                      child: _Facts(k, onReviews: () => context.push(ReviewsScreen(kitchen: k))),
                    ),
                  ]),
                ),
                SliverToBoxAdapter(child: _Contact(k)),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(TSpace.page, TSpace.lg, TSpace.page, 0),
                    child: TSegmented(
                      labels: const ['Meals', 'Reviews', 'About'],
                      index: _jump,
                      onChanged: (i) {
                        setState(() => _jump = i);
                        _scrollTo(jumps[i]);
                      },
                    ),
                  ),
                ),
                SliverToBoxAdapter(child: _Section('Meals', key: _mealsKey, child: _Meals(k))),
                SliverToBoxAdapter(
                  child: _Section(
                    'Customer Reviews',
                    key: _reviewsKey,
                    child: _ReviewsPreview(k),
                  ),
                ),
                SliverToBoxAdapter(child: _Section('About Kitchen', key: _aboutKey, child: _About(k))),
                SliverToBoxAdapter(child: _Section('Daily Meal Timings', child: _Timings(k))),
                if (similar.isEmpty)
                  const SliverToBoxAdapter(child: SizedBox(height: TSpace.xl))
                else
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(top: TSpace.lg, bottom: TSpace.xl),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const SectionHeader('More kitchens near you'),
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
                child: ValueListenableBuilder(
                  valueListenable: _collapsed,
                  builder: (context, solid, _) => AnimatedContainer(
                    duration: TMotion.surfaceEnter,
                    curve: TMotion.enterCurve,
                    padding: EdgeInsets.only(top: topPad),
                    decoration: BoxDecoration(
                      color: solid ? TColors.canvas : Colors.transparent,
                      border: Border(bottom: BorderSide(color: solid ? TColors.hairline : Colors.transparent)),
                    ),
                    child: SizedBox(
                      height: 64,
                      child: Row(children: [
                        const SizedBox(width: TSpace.page),
                        TIconButton(TIcons.back, tooltip: 'Back', edge: TButtonEdge.start, onPressed: () => Navigator.maybePop(context)),
                        const SizedBox(width: TSpace.sm),
                        Expanded(
                          child: AnimatedOpacity(
                            opacity: solid ? 1 : 0,
                            duration: TMotion.stateChange,
                            child: Text(k.name, style: TText.headlineSm, maxLines: 1, overflow: TextOverflow.ellipsis),
                          ),
                        ),
                        TIconButton(TIcons.share, tooltip: 'Share', onPressed: () {
                          Clipboard.setData(ClipboardData(text: '$siteUrl/kitchen/${k.id}'));
                          showTSnack(context, 'Kitchen link copied', tone: SnackTone.success);
                        }),
                        KitchenHeart(k.id, size: 42),
                        const SizedBox(width: TSpace.lg),
                      ]),
                    ),
                  ),
                ),
              ),
            ]),
            bottomNavigationBar: StickyBar(
              child: TButton(k.available ? 'Order from this kitchen' : 'Not taking orders now', trailingIcon: k.available ? TIcons.arrowRight : null, onPressed: k.available ? () => startOrder(context, kitchen: k) : null),
            ),
          ),
        );
      },
    );
  }
}

/// Name, cook and cuisine in white at the bottom of the photo.
class _Title extends StatelessWidget {
  const _Title(this.k);
  final Kitchen k;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Material(
          type: MaterialType.transparency,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            if (k.offer != null) ...[TagOnEdge(k.offer!), const SizedBox(height: TSpace.sm)],
            Text.rich(
              TextSpan(text: k.name, children: [
                if (k.verified)
                  const WidgetSpan(
                    alignment: PlaceholderAlignment.middle,
                    child: Padding(padding: EdgeInsets.only(left: TSpace.sm), child: Icon(TIcons.verified, size: TIcon.lg, color: Colors.white, semanticLabel: 'Verified')),
                  ),
              ]),
              style: TText.display.tint(Colors.white),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            if (k.vendorName != null) Text('by ${k.vendorName}', style: TText.body.tint(Colors.white), maxLines: 1, overflow: TextOverflow.ellipsis),
            Text('${k.cuisine} · ${k.distance}', style: TText.body.tint(Colors.white), maxLines: 1, overflow: TextOverflow.ellipsis),
          ]),
        ),
      );
}

/// Three tiles that settle most choices: rating, delivery, price.
class _Facts extends StatelessWidget {
  const _Facts(this.k, {required this.onReviews});
  final Kitchen k;
  final VoidCallback onReviews;

  Widget _tile(IconData icon, Color color, Color tint, String label, Widget value) => Container(
        padding: const EdgeInsets.symmetric(vertical: TSpace.md, horizontal: TSpace.sm),
        decoration: BoxDecoration(color: TColors.surface, borderRadius: BorderRadius.circular(TRadius.md), border: Border.all(color: TColors.hairline)),
        child: Column(children: [
          IconWell(icon, size: 38, color: color, background: tint),
          const SizedBox(height: TSpace.sm),
          FittedBox(fit: BoxFit.scaleDown, child: value),
          Text(label, style: TText.caption.muted, maxLines: 1, overflow: TextOverflow.ellipsis),
        ]),
      );

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: Pressable(
                onTap: onReviews,
                semanticLabel: k.rating > 0 ? 'Rated ${k.rating}. Open reviews' : 'Not rated yet. Open reviews',
                child: ExcludeSemantics(
                  child: _tile(TIcons.star, TColors.success, TColors.successContainer, k.reviewCount > 0 ? '${k.reviewCount} ratings' : 'Rating', Text(k.rating > 0 ? k.rating.toStringAsFixed(1) : 'New', style: TText.headlineSm)),
                ),
              ),
            ),
            const SizedBox(width: TSpace.md),
            Expanded(child: _tile(TIcons.bike, TColors.primary, TColors.secondaryContainer, 'Delivery', Text('Free', style: TText.headlineSm))),
            const SizedBox(width: TSpace.md),
            Expanded(child: _tile(TIcons.wallet, TColors.warning, TColors.warningContainer, 'Meals from', Text(k.startingPrice > 0 ? rupees(k.startingPrice) : 'See plans', style: TText.headlineSm))),
          ]),
        ),
        const SizedBox(height: TSpace.md),
        Wrap(spacing: TSpace.sm, runSpacing: TSpace.sm, crossAxisAlignment: WrapCrossAlignment.center, children: [
          DietBadge(k.diet),
          if (k.fssai) const TBadge('FSSAI verified · steel tiffins', tone: Tone.success, icon: TIcons.shieldCheck, dense: true),
        ]),
      ]);
}

/// Address with one-tap directions, call and WhatsApp. One row, so the meals
/// starts higher on the page.
class _Contact extends StatelessWidget {
  const _Contact(this.k);
  final Kitchen k;

  @override
  Widget build(BuildContext context) {
    void maps() => openMaps(context, '${k.name} ${k.area}');
    return Padding(
      padding: const EdgeInsets.fromLTRB(TSpace.page, TSpace.md, TSpace.page, 0),
      child: TCard(
        padding: const EdgeInsets.fromLTRB(TSpace.lg, TSpace.sm, TSpace.sm, TSpace.sm),
        child: Row(children: [
        Expanded(
          child: Pressable(
            onTap: maps,
            semanticLabel: 'Open ${k.area} in maps',
            child: Row(children: [
              const Icon(TIcons.mapPin, size: TIcon.md, color: TColors.primary),
              const SizedBox(width: TSpace.sm),
              Expanded(child: Text(k.area.isEmpty ? k.distance : k.area, style: TText.body.muted, maxLines: 2, overflow: TextOverflow.ellipsis)),
            ]),
          ),
        ),
        const SizedBox(width: TSpace.sm),
        TIconButton(TIcons.directions, tooltip: 'Directions', color: TColors.primary, onPressed: maps),
        if (k.phone.isNotEmpty) ...[
        TIconButton(TIcons.phone, tooltip: 'Call kitchen', color: TColors.primary, onPressed: () => callNumber(context, k.phone)),
        TIconButton(TIcons.chat, tooltip: 'WhatsApp kitchen', color: TColors.success, onPressed: () => openWhatsApp(context, k.phone)),
        ],
      ]),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title, {super.key, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: TSpace.lg),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SectionHeader(title),
          Padding(padding: const EdgeInsets.symmetric(horizontal: TSpace.page), child: child),
        ]),
      );
}

class _About extends StatelessWidget {
  const _About(this.k);
  final Kitchen k;

  @override
  Widget build(BuildContext context) {
    final home = context.appRead.deliveryAddress;
    return TCard(
      padding: EdgeInsets.zero,
      clip: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (k.lat != null && k.lng != null)
          SizedBox(
            height: 168,
            child: Stack(children: [
              Positioned.fill(
                child: AbsorbPointer(
                  child: TMap(
                    label: 'Map of the kitchen area',
                    pins: [
                      TMapPin(k.lat!, k.lng!, TIcons.store, k.name),
                      if (home?.hasPin == true) TMapPin(home!.lat!, home.lng!, TIcons.home, home.label, color: TColors.success),
                    ],
                  ),
                ),
              ),
              Positioned(left: TSpace.md, bottom: TSpace.md, child: PhotoPill('About ${k.distance} from you', icon: TIcons.navigation)),
            ]),
          ),
        Padding(
          padding: const EdgeInsets.all(TSpace.lg),
          child: Text(
            [if (k.about.isNotEmpty) k.about, 'Meals come in tiffin boxes that our delivery partner collects on a later delivery.'].join(' '),
            style: TText.body.muted,
          ),
        ),
      ]),
    );
  }
}

class _Timings extends StatelessWidget {
  const _Timings(this.k);
  final Kitchen k;

  @override
  Widget build(BuildContext context) => TCard(
        padding: const EdgeInsets.symmetric(horizontal: TSpace.lg, vertical: TSpace.sm),
        child: Column(children: [
          for (final s in MealSlot.offered) ...[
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

class _Meals extends StatelessWidget {
  const _Meals(this.k);
  final Kitchen k;

  @override
  Widget build(BuildContext context) => k.meals.isEmpty
      ? const EmptyState(compact: true, icon: TIcons.noMeals, title: 'Meals coming soon', message: 'This kitchen has not published its meals yet.')
      : Column(children: [
          for (final m in k.meals) ...[
            MealCard(meal: m, onTap: k.available ? () => startOrder(context, kitchen: k, meal: m) : null),
            if (m != k.meals.last) const SizedBox(height: TSpace.md),
          ],
        ]);
}

class _ReviewsPreview extends StatefulWidget {
  const _ReviewsPreview(this.k);
  final Kitchen k;

  @override
  State<_ReviewsPreview> createState() => _ReviewsPreviewState();
}

class _ReviewsPreviewState extends State<_ReviewsPreview> {
  /// Kept here: a future made while building is a new request on every build.
  late final _reviews = context.appRead.loadReviews(widget.k.id);
  late final _known = context.appRead.knownReviews(widget.k.id);

  Kitchen get k => widget.k;

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Review>>(
        future: _reviews,
        initialData: _known,
        builder: (context, s) {
          if (!s.hasData && !s.hasError) return const Skeleton(height: 96, width: double.infinity, radius: TRadius.lg);
          final list = s.data ?? const <Review>[];
          if (list.isEmpty) {
            return TNotice(k.rating > 0 ? 'Rated ${k.rating.toStringAsFixed(1)} by customers. Written reviews are not shown yet.' : 'No reviews yet. Yours could be the first.', icon: TIcons.review);
          }
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final r in list.take(2)) Padding(padding: const EdgeInsets.only(bottom: TSpace.md), child: ReviewCard(r)),
            TButton.text('See all reviews', edge: TButtonEdge.start, onPressed: () => context.push(ReviewsScreen(kitchen: k))),
          ]);
        },
      );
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
            RatingPill(r.rating, inline: true),
          ]),
          const SizedBox(height: TSpace.md),
          Text(r.text, style: TText.bodyLg),
        ]),
      );
}

class _DetailSkeleton extends StatelessWidget {
  const _DetailSkeleton();

  @override
  Widget build(BuildContext context) => const Shimmer(
        // Taller than a small phone; the end is simply not shown.
        child: SingleChildScrollView(
          physics: NeverScrollableScrollPhysics(),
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
        ),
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
        load: () => app.loadReviews(k.id),
        cached: () => app.knownReviews(k.id),
        onRefresh: app.forget,
        isEmpty: (l) => l.isEmpty,
        empty: const EmptyState(icon: TIcons.review, title: 'No reviews yet', message: 'Be the first to review after your first tiffin from this kitchen.'),
        builder: (context, list, _) {
          final shown = _stars == null ? list : list.where((r) => r.rating.floor() == _stars).toList();
          return ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, TSpace.xs, TSpace.page, TSpace.xl), physics: const AlwaysScrollableScrollPhysics(), children: [
            TCard(
              child: Row(children: [
                Column(children: [
                  Text(k.rating.toStringAsFixed(1), style: TText.displayLg),
                  Row(children: List.generate(5, (i) => Icon(i < k.rating.round() ? TIcons.star : TIcons.starOutline, size: TIcon.sm, color: TColors.success))),
                  const SizedBox(height: TSpace.xs),
                  Text('${k.reviewCount > 0 ? k.reviewCount : list.length} ratings', style: TText.bodySm.muted),
                ]),
                const SizedBox(width: TSpace.xl),
                Expanded(
                  child: Column(children: [
                    for (final (s, pct) in [for (var n = 5; n > 0; n--) (n, list.where((r) => r.rating.floor() == n).length / list.length)])
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: TSpace.xxs),
                        child: Row(children: [
                          SizedBox(width: 26, child: Row(children: [Text('$s', style: TText.label), const Icon(TIcons.star, size: TIcon.xs, color: TColors.onSurfaceVariant)])),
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
                for (final s in [5, 4, 3]) ...[const SizedBox(width: TSpace.sm), TChip('$s', icon: TIcons.star, selected: _stars == s, onTap: () => setState(() => _stars = s))],
              ]),
            ),
            const SizedBox(height: TSpace.lg),
            if (shown.isEmpty) const EmptyState(compact: true, icon: TIcons.filterOff, title: 'No reviews with this rating', message: 'Try another star filter.'),
            for (final r in shown) Padding(padding: const EdgeInsets.only(bottom: TSpace.md), child: ReviewCard(r)),
          ]);
        },
      ),
    );
  }
}
