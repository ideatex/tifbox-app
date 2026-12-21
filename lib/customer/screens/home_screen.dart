import 'dart:async';

import 'package:flutter/services.dart';

import '../../core/ui.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../widgets/filter_bar.dart';
import '../widgets/kitchen_cards.dart';
import 'checkout_screens.dart';
import 'kitchen_detail_screen.dart';
import 'kitchen_screens.dart';
import 'order_screens.dart';
import 'shell.dart';

/// 12 · Home. Location header → greeting → search → promos → meal slots →
/// categories → recently ordered → featured → offers → nearby → popular.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, this.controller});
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: SafeArea(
        bottom: false,
        child: AsyncView<List<Kitchen>>(
          key: ValueKey('home-${app.scenario}-${app.radiusKm}-${app.deliveryAddress?.id}'),
          load: () => context.api.nearbyKitchens(),
          skeleton: const _HomeSkeleton(),
          isEmpty: (d) => d.isEmpty,
          empty: Column(children: [
            const _HomeHeader(),
            EmptyState(
              icon: Icons.storefront_rounded,
              title: 'No kitchens in your area yet',
              message: 'We could not find verified kitchens within ${app.radiusKm.round()} km. Try a wider radius or another address.',
              actionLabel: 'Change location',
              onAction: () => context.push(const ChangeLocationScreen()),
            ),
          ]),
          builder: (context, kitchens, refresh) {
            final top = [...kitchens]..sort((a, b) => b.rating.compareTo(a.rating));
            final recent = app.orders.where((o) => o.state == OrderState.completed).toList();
            final filter = app.kitchenFilter;
            final shown = filter.apply(kitchens);
            void setFilter(KitchenFilter f) => app.update(() => app.kitchenFilter = f);
            return CustomScrollView(
              controller: controller,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                const SliverToBoxAdapter(child: _HomeHeader()),
                SliverPersistentHeader(pinned: true, delegate: _SearchHeader()),
                const SliverToBoxAdapter(child: SizedBox(height: TSpace.md)),
                const SliverToBoxAdapter(child: _PromoCarousel()),
                const SliverToBoxAdapter(child: SizedBox(height: TSpace.lg)),
                SliverToBoxAdapter(child: _Cravings(app.firstName)),
                const SliverToBoxAdapter(child: SizedBox(height: TSpace.lg)),
                const SliverToBoxAdapter(child: _MealSlots()),
                if (recent.isNotEmpty) ...[
                  const SliverToBoxAdapter(child: SizedBox(height: TSpace.lg)),
                  SliverToBoxAdapter(child: _RecentlyOrdered(recent)),
                ],
                const SliverToBoxAdapter(child: SizedBox(height: TSpace.lg)),
                SliverToBoxAdapter(
                  child: SectionHeader('Top rated near you', action: 'See all', onAction: () => context.push(const KitchenListingScreen(filter: KitchenFilter(sort: 'Highest Rated'), title: 'Top Rated Kitchens'))),
                ),
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: FeaturedKitchenCard.railHeight(context),
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: TSpace.page),
                      itemCount: top.length.clamp(0, 5),
                      separatorBuilder: (_, _) => const SizedBox(width: TSpace.lg),
                      itemBuilder: (_, i) => FeaturedKitchenCard(top[i]),
                    ),
                  ),
                ),
                const SliverToBoxAdapter(child: SizedBox(height: TSpace.lg)),
                const SliverToBoxAdapter(child: _Offers()),
                const SliverToBoxAdapter(child: SizedBox(height: TSpace.lg)),
                // One feed: every kitchen once, filtered in place. The filter
                // row pins under the search bar while the list scrolls.
                SliverToBoxAdapter(child: SectionHeader('${kitchens.length} kitchens near you', subtitle: 'Verified home kitchens within ${app.radiusKm.round()} km', gap: TSpace.xs)),
                SliverPersistentHeader(pinned: true, delegate: _FilterHeader(filter, setFilter)),
                if (shown.isEmpty)
                  SliverToBoxAdapter(
                    child: EmptyState(
                      compact: true,
                      icon: Icons.filter_alt_off_rounded,
                      title: 'No kitchens match these filters',
                      message: 'Remove a filter to see more kitchens around you.',
                      actionLabel: 'Clear filters',
                      onAction: () => setFilter(const KitchenFilter()),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(TSpace.page, TSpace.sm, TSpace.page, TSpace.xl),
                    sliver: SliverList.separated(
                      itemCount: shown.length,
                      separatorBuilder: (_, _) => const SizedBox(height: TSpace.xl),
                      itemBuilder: (_, i) => KitchenCard(shown[i]),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _HomeHeader extends StatelessWidget {
  const _HomeHeader();

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final a = app.deliveryAddress;
    return Padding(
      padding: const EdgeInsets.fromLTRB(TSpace.page, TSpace.md, TSpace.lg, TSpace.sm),
      child: Row(children: [
        Expanded(
          child: Pressable(
            onTap: () => context.push(const ChangeLocationScreen()),
            semanticLabel: 'Delivery location ${a?.line ?? 'not set'}. Change',
            child: Row(children: [
              const Icon(Icons.location_on_rounded, size: TIcon.lg, color: TColors.primary),
              const SizedBox(width: TSpace.sm),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Flexible(child: Text(a?.label ?? 'Set location', style: TText.headlineSm, maxLines: 1, overflow: TextOverflow.ellipsis)),
                    const Icon(Icons.expand_more_rounded, size: TIcon.md, color: TColors.onSurface),
                  ]),
                  Text(a?.line ?? 'Choose where to deliver your tiffin', style: TText.bodySm.muted, maxLines: 1, overflow: TextOverflow.ellipsis),
                ]),
              ),
            ]),
          ),
        ),
        TIconButton(Icons.favorite_border_rounded, tooltip: 'Favourites', onPressed: () => context.push(const KitchenListingScreen(favoritesOnly: true))),
        TIconButton(
          Icons.shopping_bag_rounded,
          tooltip: 'Cart',
          badge: app.cart.itemCount,
          onPressed: () {
            if (app.cart.isEmpty) {
              showTSnack(context, 'Your tiffin cart is empty. Pick a kitchen to start.');
            } else {
              context.push(const CartScreen());
            }
          },
        ),
      ]),
    );
  }
}

class _SearchHeader extends SliverPersistentHeaderDelegate {
  @override
  double get minExtent => 66;
  @override
  double get maxExtent => 66;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) => ColoredBox(
        color: TColors.canvas,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: TSpace.page, vertical: TSpace.sm),
          child: SearchLauncher(
            heroTag: 'tifbox-search',
            ideas: const ['Office Thali', 'Healthy Thali', 'South Indian', 'Student Thali'],
            onTap: () => context.push(const SearchScreen()),
          ),
        ),
      );

  @override
  bool shouldRebuild(covariant SliverPersistentHeaderDelegate oldDelegate) => false;
}

class _FilterHeader extends SliverPersistentHeaderDelegate {
  const _FilterHeader(this.filter, this.onChanged);
  final KitchenFilter filter;
  final ValueChanged<KitchenFilter> onChanged;

  @override
  double get minExtent => KitchenFilterBar.height + 1;
  @override
  double get maxExtent => KitchenFilterBar.height + 1;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) => DecoratedBox(
        decoration: BoxDecoration(color: TColors.canvas, border: Border(bottom: BorderSide(color: overlapsContent ? TColors.hairline : Colors.transparent))),
        child: SizedBox.expand(child: KitchenFilterBar(filter: filter, onChanged: onChanged)),
      );

  @override
  bool shouldRebuild(covariant _FilterHeader old) => old.filter != filter;
}

class _PromoCarousel extends StatefulWidget {
  const _PromoCarousel();

  @override
  State<_PromoCarousel> createState() => _PromoCarouselState();
}

class _PromoCarouselState extends State<_PromoCarousel> {
  final _pc = PageController(viewportFraction: .88);
  int _i = 0;
  Timer? _auto;

  @override
  void initState() {
    super.initState();
    _auto = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!_pc.hasClients || !mounted || TMotion.reduced(context)) return;
      _pc.animateToPage((_i + 1) % 3, duration: TMotion.emphasis, curve: TMotion.enterCurve);
    });
  }

  @override
  void dispose() {
    _auto?.cancel();
    _pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final banners = [
      (_Promo(tag: 'FIRST TIFFIN OFFER', title: 'Flat 25% OFF on Weekly Plans', sub: 'Use code TIFBOX25 · Valid today', image: const ImageRef.asset('assets/images/curry_bowl.png'), dark: true),
          () => context.push(const KitchenListingScreen())),
      (_Promo(tag: 'TRIAL PACK', title: '3-Day Trial Thali @ ₹299', sub: 'Zero delivery fee on trial boxes', image: const ImageRef.art(3), dark: false),
          () => context.push(KitchenDetailScreen(kitchenId: 'amma', scrollToPlans: true))),
      (_Promo(tag: 'HEALTHY WEEK', title: 'Low-oil Healthy Thalis', sub: 'Calorie count on every box', image: const ImageRef.art(4), dark: true),
          () => context.push(const KitchenListingScreen())),
    ];
    return Column(children: [
      SizedBox(
        // Grows with the user's text size so banner copy never clips.
        height: MediaQuery.textScalerOf(context).scale(128),
        child: PageView.builder(
          controller: _pc,
          padEnds: false,
          itemCount: banners.length,
          onPageChanged: (i) => setState(() => _i = i),
          itemBuilder: (_, i) => Padding(
            padding: EdgeInsets.only(left: i == 0 ? TSpace.page : TSpace.sm, right: i == banners.length - 1 ? TSpace.page : 0),
            child: Pressable(onTap: banners[i].$2, scale: .98, child: banners[i].$1),
          ),
        ),
      ),
      const SizedBox(height: TSpace.sm),
      PageDots(count: banners.length, index: _i),
    ]);
  }
}

class _Promo extends StatelessWidget {
  const _Promo({required this.tag, required this.title, required this.sub, required this.image, required this.dark});
  final String tag;
  final String title;
  final String sub;
  final ImageRef image;
  final bool dark;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(TSpace.lg),
        decoration: BoxDecoration(
          gradient: dark ? TColors.espressoGradient : null,
          color: dark ? null : TColors.primary,
          borderRadius: BorderRadius.circular(TRadius.lg),
          boxShadow: TShadow.soft,
        ),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
              TBadge(tag, tone: dark ? Tone.brand : Tone.espresso),
              const SizedBox(height: TSpace.sm),
              Text(title, style: TText.sectionTitle.tint(Colors.white), maxLines: 2, overflow: TextOverflow.ellipsis),
              const SizedBox(height: TSpace.xxs),
              FittedBox(fit: BoxFit.scaleDown, child: Text(sub, style: TText.bodySm.tint(dark ? TColors.inversePrimary : Colors.white), maxLines: 1)),
            ]),
          ),
          const SizedBox(width: TSpace.md),
          FoodImage(image, width: 84, height: 84, radius: TRadius.md),
        ]),
      );
}

class _MealSlots extends StatelessWidget {
  const _MealSlots();

  @override
  Widget build(BuildContext context) {
    final h = DateTime.now().hour;
    final open = h < 10 ? MealSlot.breakfast : h < 15 ? MealSlot.lunch : MealSlot.dinner;
    return Column(children: [
      const SectionHeader('Order for'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: TSpace.page),
        child: IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final s in MealSlot.values) ...[
            Expanded(
              child: TCard(
                shadow: false,
                onTap: () => context.push(KitchenListingScreen(filter: KitchenFilter(slots: {s}), title: '${s.label} Kitchens')),
                color: s == open ? TColors.secondaryContainer : TColors.surface,
                padding: const EdgeInsets.symmetric(vertical: TSpace.md, horizontal: TSpace.xs),
                child: Column(children: [
                  IconWell(s.icon, background: s == open ? TColors.surface : TColors.surfaceContainer),
                  const SizedBox(height: TSpace.sm),
                  Text(s.label, style: TText.titleSm.tint(s == open ? TColors.onSecondaryContainer : TColors.onSurface)),
                  const SizedBox(height: TSpace.xxs),
                  s == open
                      ? Row(mainAxisSize: MainAxisSize.min, children: [
                          const PulseDot(color: TColors.success, size: 6),
                          const SizedBox(width: TSpace.xs),
                          Text('Open now', style: TText.caption.medium.tint(TColors.success)),
                        ])
                      : Padding(
                          padding: const EdgeInsets.symmetric(vertical: 1.5),
                          child: Text(s.window, style: TText.caption.muted),
                        ),
                ]),
              ),
            ),
            if (s != MealSlot.dinner) const SizedBox(width: TSpace.sm),
          ],
        ])),
      ),
    ]);
  }
}

/// Round thali pictures, one swipeable row: the fastest way in when the
/// customer knows the food but not the kitchen.
class _Cravings extends StatelessWidget {
  const _Cravings(this.name);
  final String name;

  @override
  Widget build(BuildContext context) {
    const cats = [
      ('Office Thali', 6, KitchenFilter(slots: {MealSlot.lunch})),
      ('Student Thali', 1, KitchenFilter(sort: 'Price: Low to High')),
      ('Healthy', 2, KitchenFilter(cuisines: {'Continental'})),
      ('Pure Veg', 5, KitchenFilter(diet: Diet.pureVeg)),
      ('South Indian', 3, KitchenFilter(cuisines: {'South Indian', 'Mangalorean'})),
      ('North Indian', 4, KitchenFilter(cuisines: {'North Indian', 'Punjabi'})),
    ];
    return Column(children: [
      SectionHeader('$name, what are you craving?'),
      SizedBox(
        height: 84 + MediaQuery.textScalerOf(context).scale(18),
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: TSpace.page),
          itemCount: cats.length,
          separatorBuilder: (_, _) => const SizedBox(width: TSpace.md),
          itemBuilder: (_, i) {
            final (label, seed, filter) = cats[i];
            return Pressable(
              onTap: () => context.push(KitchenListingScreen(filter: filter, title: label)),
              semanticLabel: label,
              child: ExcludeSemantics(
                child: SizedBox(
                  width: 86,
                  child: Column(children: [
                    ClipOval(child: FoodArt(seed: seed, width: 74, height: 74)),
                    const SizedBox(height: TSpace.sm),
                    Text(label, style: TText.label, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ]),
                ),
              ),
            );
          },
        ),
      ),
    ]);
  }
}

class _RecentlyOrdered extends StatelessWidget {
  const _RecentlyOrdered(this.orders);
  final List<Order> orders;

  @override
  Widget build(BuildContext context) => Column(children: [
        SectionHeader('Order again', action: 'History', onAction: () => context.push(const OrderHistoryScreen())),
        SizedBox(
          height: TSpace.xl + MediaQuery.textScalerOf(context).scale(60),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: TSpace.page),
            itemCount: orders.length,
            separatorBuilder: (_, _) => const SizedBox(width: TSpace.md),
            itemBuilder: (_, i) {
              final o = orders[i];
              return SizedBox(
                width: 300,
                child: TCard(
                  padding: const EdgeInsets.all(TSpace.md),
                  child: Row(children: [
                    FoodImage(o.lines.first.meal.image, width: 60, height: 60, radius: TRadius.md),
                    const SizedBox(width: TSpace.md),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                        Text(o.kitchen.name, style: TText.titleSm, maxLines: 2, overflow: TextOverflow.ellipsis),
                        Text('${o.mealsLabel} · ${o.dateLabel}', style: TText.bodySm.muted, maxLines: 1, overflow: TextOverflow.ellipsis),
                      ]),
                    ),
                    const SizedBox(width: TSpace.sm),
                    TButton.tonal('Reorder', size: TButtonSize.sm, onPressed: () {
                      reorder(context, o);
                    }),
                  ]),
                ),
              );
            },
          ),
        ),
      ]);
}

class _Offers extends StatelessWidget {
  const _Offers();

  @override
  Widget build(BuildContext context) {
    const offers = [
      ('TIFBOX20', '20% OFF', 'On any single order · up to ₹100'),
      ('TIFBOX25', '25% OFF', 'On Weekly, Half Monthly & Monthly plans'),
    ];
    return Column(children: [
      const SectionHeader('Offers for you'),
      SizedBox(
        height: 72 + MediaQuery.textScalerOf(context).scale(24),
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: TSpace.page),
          itemCount: offers.length,
          separatorBuilder: (_, _) => const SizedBox(width: TSpace.md),
          itemBuilder: (_, i) => Pressable(
            onTap: () {
              Clipboard.setData(ClipboardData(text: offers[i].$1));
              showTSnack(context, 'Code ${offers[i].$1} copied. Apply it in your cart.', tone: SnackTone.success);
            },
            child: Container(
              width: 260,
              decoration: BoxDecoration(color: TColors.surface, borderRadius: TRadius.card, boxShadow: TShadow.soft, border: Border.all(color: TColors.secondaryContainer)),
              child: Row(children: [
                Container(
                  width: 72,
                  decoration: const BoxDecoration(color: TColors.secondaryContainer, borderRadius: BorderRadius.horizontal(left: Radius.circular(TRadius.lg))),
                  alignment: Alignment.center,
                  child: RotatedBox(quarterTurns: 3, child: Text(offers[i].$2, style: TText.sectionTitle.brand)),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(TSpace.md),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                      Row(children: [
                        Text(offers[i].$1, style: TText.mono.copyWith(color: TColors.onSurface)),
                        const Spacer(),
                        const Icon(Icons.copy_rounded, size: TIcon.sm, color: TColors.primary),
                      ]),
                      const SizedBox(height: TSpace.xs),
                      Text(offers[i].$3, style: TText.bodySm.muted, maxLines: 2),
                    ]),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    ]);
  }
}

class _HomeSkeleton extends StatelessWidget {
  const _HomeSkeleton();

  @override
  Widget build(BuildContext context) => const Shimmer(
        child: SingleChildScrollView(
          physics: NeverScrollableScrollPhysics(),
          padding: EdgeInsets.all(TSpace.page),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [SkeletonBox(width: 40, height: 40, circle: true), SizedBox(width: TSpace.sm), SkeletonBox(width: 200, height: 28), Spacer(), SkeletonBox(width: 40, height: 40, circle: true)]),
            SizedBox(height: TSpace.page),
            SkeletonBox(width: 220, height: 22),
            SizedBox(height: TSpace.sm),
            SkeletonBox(width: 180, height: 12),
            SizedBox(height: TSpace.lg),
            SkeletonBox(height: 50, radius: 99, width: double.infinity),
            SizedBox(height: TSpace.lg),
            SkeletonBox(height: 128, radius: 16, width: double.infinity),
            SizedBox(height: TSpace.section),
            Row(children: [
              Expanded(child: SkeletonBox(height: 104, radius: 16)),
              SizedBox(width: TSpace.sm),
              Expanded(child: SkeletonBox(height: 104, radius: 16)),
              SizedBox(width: TSpace.sm),
              Expanded(child: SkeletonBox(height: 104, radius: 16)),
            ]),
            SizedBox(height: TSpace.section),
            SkeletonBox(width: 160, height: 18),
            SizedBox(height: TSpace.md),
            SkeletonBox(height: 240, radius: 16, width: double.infinity),
          ]),
        ),
      );
}

/// Used by other tabs' empty states to jump back to Home.
void goHome(BuildContext context) {
  Navigator.of(context).popUntil((r) => r.isFirst);
  CustomerShell.switchTab(context, 0);
}
