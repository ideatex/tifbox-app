import 'package:flutter/services.dart';

import '../../core/ui.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../widgets/filter_bar.dart';
import '../widgets/kitchen_cards.dart';
import 'journey_screen.dart';
import 'kitchen_screens.dart';
import 'order_screens.dart';
import 'shell.dart';

/// 12 · Home. Location → search → start or continue an order → cuisines →
/// order again → top rated → every kitchen nearby.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, this.controller});
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) => AppSelect(
        select: (a) => (a.scenario, a.radiusKm, a.deliveryAddress, a.kitchenFilter, a.journey.kitchen == null, AppState.stamp(a.orders)),
        builder: (context, app, _) => _page(context, app),
      );

  Widget _page(BuildContext context, AppState app) => AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: SafeArea(
        bottom: false,
        child: AsyncView<List<Kitchen>>(
          key: ValueKey('home-${app.scenario}-${app.radiusKm}-${app.deliveryAddress?.id}'),
          load: app.loadKitchens,
          cached: () => app.knownKitchens,
          onRefresh: app.forget,
          skeleton: const _HomeSkeleton(),
          isEmpty: (d) => d.isEmpty,
          empty: Column(children: [
            const _HomeHeader(),
            EmptyState(
              icon: TIcons.store,
              title: app.deliveryAddress?.hasPin != true ? 'Where should we deliver?' : 'No kitchens in your area yet',
              message: app.deliveryAddress?.hasPin != true ? 'Set your delivery location to see home kitchens near you.' : 'We found no kitchen within ${app.radiusKm.round()} km. Try a wider radius or another address.',
              actionLabel: app.deliveryAddress?.hasPin != true ? 'Set location' : 'Change location',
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
                const SliverToBoxAdapter(child: SizedBox(height: TSpace.sm)),
                const SliverToBoxAdapter(child: _OrderCard()),
                const SliverToBoxAdapter(child: SizedBox(height: TSpace.lg)),
                SliverToBoxAdapter(child: _Cravings(cuisinesOf(kitchens))),
                if (recent.isNotEmpty) ...[
                  const SliverToBoxAdapter(child: SizedBox(height: TSpace.lg)),
                  SliverToBoxAdapter(child: _RecentlyOrdered(recent)),
                ],
                if (app.journey.kitchen == null) ...const [
                  SliverToBoxAdapter(child: SizedBox(height: TSpace.xl)),
                  SliverToBoxAdapter(child: _TrialPromo()),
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
                      separatorBuilder: (_, _) => const SizedBox(width: TSpace.md),
                      itemBuilder: (_, i) => FeaturedKitchenCard(top[i]),
                    ),
                  ),
                ),
                const SliverToBoxAdapter(child: SizedBox(height: TSpace.lg)),
                // One feed: every kitchen once, filtered in place. The filter
                // row pins under the search bar while the list scrolls.
                SliverToBoxAdapter(child: SectionHeader('${kitchens.length} kitchens near you', subtitle: 'Home kitchens within ${app.radiusKm.round()} km', gap: TSpace.xs)),
                SliverPersistentHeader(pinned: true, delegate: _FilterHeader(filter, setFilter)),
                if (shown.isEmpty)
                  SliverToBoxAdapter(
                    child: EmptyState(
                      compact: true,
                      icon: TIcons.filterOff,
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
                      separatorBuilder: (_, _) => const SizedBox(height: TSpace.lg),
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

class _HomeHeader extends StatelessWidget {
  const _HomeHeader();

  @override
  Widget build(BuildContext context) => AppSelect(
        select: (a) => (a.firstName, a.deliveryAddress),
        builder: (context, _, v) => _row(context, v.$1, v.$2),
      );

  Widget _row(BuildContext context, String name, Address? a) => Padding(
      padding: const EdgeInsets.fromLTRB(TSpace.page, TSpace.md, TSpace.lg, TSpace.xs),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Semantics(header: true, child: Text('Hi $name', style: TText.display, maxLines: 1, overflow: TextOverflow.ellipsis)),
            Pressable(
              onTap: () => context.push(const ChangeLocationScreen()),
              semanticLabel: 'Delivery location ${a?.line ?? 'not set'}. Change',
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: TSpace.minTouch - TSpace.lg),
                child: Row(children: [
                  const Icon(TIcons.mapPin, size: TIcon.sm, color: TColors.primary),
                  const SizedBox(width: TSpace.xs + 2),
                  Text(a?.label ?? 'Set location', style: TText.titleSm),
                  const SizedBox(width: TSpace.xs + 2),
                  Flexible(child: Text(a?.line ?? 'Choose where to deliver', style: TText.bodySm.muted, maxLines: 1, overflow: TextOverflow.ellipsis)),
                  const SizedBox(width: TSpace.xs),
                  const Icon(TIcons.chevronDown, size: TIcon.sm, color: TColors.onSurface),
                ]),
              ),
            ),
          ]),
        ),
        const SizedBox(width: TSpace.sm),
        TIconButton(TIcons.heart, tooltip: 'Favourites', onPressed: () => context.push(const KitchenListingScreen(favoritesOnly: true))),
      ]),
    );
}

class _SearchHeader extends SliverPersistentHeaderDelegate {
  @override
  double get minExtent => 70;
  @override
  double get maxExtent => 70;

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

/// The way into the order journey, or back to where it was left.
class _OrderCard extends StatelessWidget {
  const _OrderCard();

  @override
  Widget build(BuildContext context) => AppSelect(
        select: (a) => (a.journey.kitchen, a.journey.category, a.journey.plan),
        builder: (context, app, _) => _card(context, app.journey),
      );

  Widget _card(BuildContext context, Journey j) {
    void open() => startOrder(context);
    if (j.kitchen == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: TSpace.page),
        child: PhotoCard(
          image: const ImageRef.asset('assets/food/thali_dark.jpg'),
          height: 204,
          title: 'Start your tiffin plan',
          titleStyle: TText.headlineLg,
          text: 'Home-cooked meals, every day. Pay in cash or by UPI.',
          footer: TButton('Order now', size: TButtonSize.md, expand: false, trailingIcon: TIcons.arrowRight, onPressed: open),
          onTap: open,
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: TSpace.page),
      child: HeroCard(
        onTap: open,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('YOUR ORDER', style: TText.overline.tint(TColors.inversePrimary)),
                const SizedBox(height: TSpace.xs),
                Text(j.kitchen!.name, style: TText.headline.tint(Colors.white), maxLines: 2, overflow: TextOverflow.ellipsis),
                const SizedBox(height: TSpace.xxs),
                Text([j.category?.type.label, j.plan?.title].nonNulls.join(' · ').ifEmpty('Choose your meal and plan'), style: TText.body.tint(TColors.inversePrimary)),
              ]),
            ),
            const SizedBox(width: TSpace.md),
            FoodImage(j.kitchen!.images.first, width: 72, height: 72, circle: true),
          ]),
          const SizedBox(height: TSpace.lg),
          TButton('Continue order', variant: TButtonVariant.espresso, size: TButtonSize.md, trailingIcon: TIcons.arrowRight, onPressed: open),
        ]),
      ),
    );
  }
}

/// The reference design's red "Try first" card. The price is on the plan
/// step, because each kitchen sets its own.
class _TrialPromo extends StatelessWidget {
  const _TrialPromo();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: TSpace.page),
        child: HeroCard(
          onTap: () => startOrder(context),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const RecommendedTag('New here?'),
                const SizedBox(height: TSpace.md),
                Text('Try one meal first', style: TText.headline.tint(Colors.white)),
                const SizedBox(height: TSpace.xxs),
                Text('Pick a kitchen, then choose its Trial Plan. No commitment.', style: TText.bodySm.tint(TColors.inversePrimary)),
              ]),
            ),
            const SizedBox(width: TSpace.lg),
            const FoodImage(ImageRef.asset('assets/food/papad_thali.jpg'), width: 84, height: 84, circle: true),
          ]),
        ),
      );
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}

/// Round dish photos on white tiles, one swipeable row: the fastest way in
/// when the customer knows the food but not the kitchen.
class _Cravings extends StatelessWidget {
  const _Cravings(this.cuisines);
  final List<String> cuisines;

  @override
  Widget build(BuildContext context) {
    final cats = [
      ('Pure Veg', const KitchenFilter(diet: Diet.pureVeg)),
      for (final c in cuisines.take(7)) (c, KitchenFilter(cuisines: {c})),
    ];
    return Column(children: [
      const SectionHeader('What are you craving?'),
      SizedBox(
        height: 104 + MediaQuery.textScalerOf(context).scale(36),
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: TSpace.page),
          itemCount: cats.length,
          separatorBuilder: (_, _) => const SizedBox(width: TSpace.md),
          itemBuilder: (_, i) {
            final (label, filter) = cats[i];
            return SizedBox(
              width: 112,
              child: Semantics(
                button: true,
                label: label,
                excludeSemantics: true,
                onTap: () => context.push(KitchenListingScreen(filter: filter, title: label)),
                child: TCard(
                  onTap: () => context.push(KitchenListingScreen(filter: filter, title: label)),
                  padding: const EdgeInsets.fromLTRB(TSpace.sm, TSpace.md, TSpace.sm, TSpace.sm),
                  child: Column(children: [
                    FoodImage(FoodImage.cuisine(label), width: 72, height: 72, circle: true),
                    Expanded(child: Center(child: Text(label, style: TText.label, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis))),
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
          height: TSpace.xl + TSpace.xs + MediaQuery.textScalerOf(context).scale(62),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: TSpace.page),
            itemCount: orders.length,
            separatorBuilder: (_, _) => const SizedBox(width: TSpace.md),
            itemBuilder: (_, i) {
              final o = orders[i];
              return SizedBox(
                width: 312,
                child: TCard(
                  padding: const EdgeInsets.all(TSpace.md),
                  child: Row(children: [
                    FoodImage(o.lines.first.meal.image, width: 60, height: 60, radius: TRadius.md),
                    const SizedBox(width: TSpace.md),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                        Text(o.kitchenNames, style: TText.titleSm, maxLines: 2, overflow: TextOverflow.ellipsis),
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

class _HomeSkeleton extends StatelessWidget {
  const _HomeSkeleton();

  @override
  Widget build(BuildContext context) => const Shimmer(
        child: SingleChildScrollView(
          physics: NeverScrollableScrollPhysics(),
          padding: EdgeInsets.all(TSpace.page),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [SkeletonBox(width: 170, height: 34), Spacer(), SkeletonBox(width: 42, height: 42, circle: true)]),
            SizedBox(height: TSpace.sm),
            SkeletonBox(width: 220, height: 14),
            SizedBox(height: TSpace.lg),
            SkeletonBox(height: 54, radius: TRadius.md, width: double.infinity),
            SizedBox(height: TSpace.lg),
            SkeletonBox(height: 204, radius: TRadius.lg, width: double.infinity),
            SizedBox(height: TSpace.section),
            Row(children: [
              Expanded(child: SkeletonBox(height: 132, radius: TRadius.lg)),
              SizedBox(width: TSpace.sm),
              Expanded(child: SkeletonBox(height: 132, radius: TRadius.lg)),
              SizedBox(width: TSpace.sm),
              Expanded(child: SkeletonBox(height: 132, radius: TRadius.lg)),
            ]),
            SizedBox(height: TSpace.section),
            SkeletonBox(width: 160, height: 18),
            SizedBox(height: TSpace.md),
            SkeletonBox(height: 220, radius: TRadius.lg, width: double.infinity),
          ]),
        ),
      );
}

/// Used by other tabs' empty states to jump back to Home.
void goHome(BuildContext context) {
  Navigator.of(context).popUntil((r) => r.isFirst);
  CustomerShell.switchTab(context, 0);
}
