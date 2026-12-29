import '../../core/ui.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../screens/kitchen_detail_screen.dart';

String? _offer(Kitchen k) => k.offer?.replaceAll(' FIRST ORDER', '') ?? (k.freeDelivery ? 'FREE DELIVERY' : null);

/// "★ 4.8 (120)", or "New" until customers have rated the kitchen.
class KitchenRating extends StatelessWidget {
  const KitchenRating(this.k, {super.key, this.showCount = false});
  final Kitchen k;
  final bool showCount;

  @override
  Widget build(BuildContext context) => k.rating <= 0 ? const TBadge('New', tone: Tone.success, dense: true) : RatingPill(k.rating, count: showCount && k.reviewCount > 0 ? k.reviewCount : null, inline: true);
}

/// "from ₹99", in the reference design's reassuring green.
class FromPrice extends StatelessWidget {
  const FromPrice(this.price, {super.key, this.unit = '/meal', this.style});
  final int price;
  final String unit;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Text.rich(
        TextSpan(children: [
          TextSpan(text: 'from ', style: TText.bodySm.tint(TColors.success)),
          TextSpan(text: rupees(price), style: (style ?? TText.titleMd).strong.tint(TColors.success)),
          TextSpan(text: unit, style: TText.bodySm.tint(TColors.success)),
        ]),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
}

/// Icon and fact, spaced for a row of facts.
class _Fact extends StatelessWidget {
  const _Fact(this.icon, this.text);
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: TIcon.xs, color: TColors.onSurfaceVariant),
        const SizedBox(width: TSpace.xs),
        Flexible(child: Text(text, style: TText.bodySm.muted, maxLines: 1, overflow: TextOverflow.ellipsis)),
      ]);
}

/// Kitchen name and cuisine in white over the bottom of its photo.
class _OnPhoto extends StatelessWidget {
  const _OnPhoto(this.k);
  final Kitchen k;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Material(
          type: MaterialType.transparency,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Flexible(child: Text(k.name, style: TText.headline.tint(Colors.white), maxLines: 1, overflow: TextOverflow.ellipsis)),
              if (k.verified) ...[const SizedBox(width: TSpace.xs + 2), const Icon(TIcons.verified, size: TIcon.md, color: Colors.white, semanticLabel: 'Verified')],
            ]),
            Padding(
              // Clear of the photo dots.
              padding: const EdgeInsets.only(right: TSpace.minTouch + TSpace.lg),
              child: Text(k.vendorName == null ? k.cuisine : '${k.cuisine} · by ${k.vendorName}', style: TText.bodySm.tint(Colors.white), maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ]),
        ),
      );
}

/// Kitchen in the order journey: photos, everything needed to decide, and one
/// button to choose it. Tapping the photo opens the full kitchen page.
class SelectKitchenCard extends StatelessWidget {
  const SelectKitchenCard(this.kitchen, {super.key, required this.selected, required this.onSelect});
  final Kitchen kitchen;
  final bool selected;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final k = kitchen;
    return Semantics(
      container: true,
      selected: selected,
      child: TCard(
        padding: EdgeInsets.zero,
        clip: true,
        border: selected ? TColors.primary : null,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Opacity(
            opacity: k.available ? 1 : TOpacity.disabled,
            child: ImageCarousel(
              images: k.images,
              height: 176,
              label: k.name,
              showCounter: false,
              dotsRight: true,
              onTap: () => context.push(KitchenDetailScreen(kitchenId: k.id)),
              overlay: (_) => [
                if (k.offer != null) Positioned(top: TSpace.md, left: TSpace.md, child: IgnorePointer(child: TagOnEdge(k.offer!))),
                Positioned(left: TSpace.lg, right: TSpace.lg, bottom: TSpace.md, child: _OnPhoto(k)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(TSpace.lg),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                KitchenRating(k, showCount: true),
                const SizedBox(width: TSpace.lg),
                _Fact(TIcons.navigation, k.distance),
                const SizedBox(width: TSpace.lg),
                DietBadge(k.diet, compact: true),
                const SizedBox(width: TSpace.xs + 2),
                Expanded(child: Text(k.diet.label, style: TText.bodySm.muted, maxLines: 1, overflow: TextOverflow.ellipsis)),
              ]),
              if (k.slots.isNotEmpty) ...[
                const SizedBox(height: TSpace.md),
                Wrap(spacing: TSpace.sm, runSpacing: TSpace.sm, children: [for (final s in MealSlot.offered) if (k.slots.contains(s)) SlotTag(s)]),
              ],
              const SizedBox(height: TSpace.lg),
              Row(children: [
                if (k.startingPrice > 0) ...[
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Meals from', style: TText.caption.muted),
                    Text(rupees(k.startingPrice), style: TText.headlineSm.strong.tint(TColors.success)),
                  ]),
                  const SizedBox(width: TSpace.xl),
                ],
                Expanded(
                  child: selected
                      ? TButton('Selected', icon: TIcons.check, size: TButtonSize.md, onPressed: onSelect)
                      : TButton.tonal(k.available ? 'Select kitchen' : 'Not taking orders', expand: true, onPressed: k.available ? onSelect : null),
                ),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// The heart of one kitchen. Only this redraws when it is tapped.
class KitchenHeart extends StatelessWidget {
  const KitchenHeart(this.id, {super.key, this.size = 36});
  final String id;
  final double size;

  @override
  Widget build(BuildContext context) => AppSelect(
        select: (a) => a.favorites.contains(id),
        builder: (context, app, on) => FavoriteButton(active: on, onChanged: () => app.toggleFavorite(id), size: size),
      );
}

/// Main kitchen card: a large photo with the name on it, and one line under
/// it that answers "is it good, how far, how much".
class KitchenCard extends StatelessWidget {
  const KitchenCard(this.kitchen, {super.key});
  final Kitchen kitchen;

  @override
  Widget build(BuildContext context) {
    final k = kitchen;
    final offer = _offer(k);
    void open() => context.push(KitchenDetailScreen(kitchenId: k.id));
    return Semantics(
      container: true,
      label: '${k.name}, ${k.cuisine}, ${k.diet.label}, ${k.rating > 0 ? 'rated ${k.rating}, ' : ''}${k.distance} away',
      child: TCard(
        padding: EdgeInsets.zero,
        clip: true,
        onTap: open,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Hero(
            tag: 'kitchen-${k.id}',
            child: ImageCarousel(
              images: k.images,
              height: 196,
              label: k.name,
              showCounter: false,
              dotsRight: true,
              onTap: open,
              overlay: (_) => [
                if (offer != null) Positioned(top: TSpace.md, left: TSpace.md, child: IgnorePointer(child: Material(type: MaterialType.transparency, child: TagOnEdge(offer)))),
                Positioned(left: TSpace.lg, right: TSpace.lg, bottom: TSpace.md, child: _OnPhoto(k)),
                Positioned(top: TSpace.xs, right: TSpace.xs, child: KitchenHeart(k.id)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(TSpace.lg, TSpace.md, TSpace.lg, TSpace.lg - TSpace.xxs),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                KitchenRating(k, showCount: true),
                const SizedBox(width: TSpace.md),
                Expanded(child: _Fact(TIcons.navigation, k.distance)),
                if (k.startingPrice > 0) FromPrice(k.startingPrice),
              ]),
              const SizedBox(height: TSpace.sm),
              Row(children: [
                DietBadge(k.diet, compact: true),
                const SizedBox(width: TSpace.sm),
                Expanded(child: Text('${k.diet.label} · ${k.slotNames}', style: TText.bodySm.muted, maxLines: 1, overflow: TextOverflow.ellipsis)),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Tall photo card for horizontal rails.
class FeaturedKitchenCard extends StatelessWidget {
  const FeaturedKitchenCard(this.kitchen, {super.key, this.width = 176});
  final Kitchen kitchen;
  final double width;

  /// Height a rail needs at the current text size.
  static double railHeight(BuildContext context) => 140 + MediaQuery.textScalerOf(context).scale(84);

  @override
  Widget build(BuildContext context) {
    final k = kitchen;
    return Semantics(
      button: true,
      label: '${k.name}, ${k.rating > 0 ? 'rated ${k.rating}, ' : ''}${k.distance}',
      excludeSemantics: true,
      onTap: () => context.push(KitchenDetailScreen(kitchenId: k.id)),
      child: PhotoCard(
        width: width,
        height: railHeight(context),
        image: k.images.first,
        title: k.name,
        titleStyle: TText.sectionTitle,
        text: '${k.cuisine}\n${k.distance}${k.startingPrice > 0 ? ' · from ${rupees(k.startingPrice)}' : ''}',
        topLeft: k.rating > 0 ? RatingPill(k.rating) : const TBadge('New', tone: Tone.success),
        onTap: () => context.push(KitchenDetailScreen(kitchenId: k.id)),
      ),
    );
  }
}

/// Compact row for search results.
class KitchenRow extends StatelessWidget {
  const KitchenRow(this.kitchen, {super.key});
  final Kitchen kitchen;

  @override
  Widget build(BuildContext context) {
    final k = kitchen;
    final offer = k.offer == null ? null : _offer(k);
    return TCard(
      padding: const EdgeInsets.all(TSpace.md),
      onTap: () => context.push(KitchenDetailScreen(kitchenId: k.id)),
      child: Row(children: [
        FoodImage(k.images.first, width: 96, height: 104, radius: TRadius.md, semanticLabel: k.name),
        const SizedBox(width: TSpace.lg),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(child: Text(k.name, style: TText.cardTitle, maxLines: 1, overflow: TextOverflow.ellipsis)),
              if (k.verified) ...[const SizedBox(width: TSpace.xs), const VerifiedBadge(size: TIcon.sm)],
            ]),
            Text('${k.cuisine} · ${k.diet.label}', style: TText.bodySm.muted, maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: TSpace.sm),
            Row(children: [
              KitchenRating(k),
              const SizedBox(width: TSpace.md),
              Expanded(child: _Fact(TIcons.navigation, k.distance)),
            ]),
            if (k.startingPrice > 0) ...[const SizedBox(height: TSpace.xs), FromPrice(k.startingPrice)],
            if (offer != null) ...[const SizedBox(height: TSpace.sm), TBadge(offer, tone: Tone.success, icon: TIcons.tag)],
          ]),
        ),
      ]),
    );
  }
}

/// Dish on the kitchen page: photo, what is in it, and its price. Meals are
/// ordered as plans, so the card informs and the page's button orders.
class MealCard extends StatelessWidget {
  const MealCard({super.key, required this.meal, this.onTap});
  final Meal meal;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final m = meal;
    return TCard(
      padding: const EdgeInsets.all(TSpace.md),
      onTap: onTap,
      child: Row(children: [
        FoodImage(m.image, width: 104, height: 120, radius: TRadius.md, semanticLabel: m.name),
        const SizedBox(width: TSpace.lg),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              VegMark(veg: m.veg),
              const SizedBox(width: TSpace.sm),
              Flexible(child: Text(m.name == m.type.label ? (m.veg ? 'Vegetarian' : 'Non-vegetarian') : m.type.label, style: TText.caption.muted, maxLines: 1, overflow: TextOverflow.ellipsis)),
            ]),
            const SizedBox(height: TSpace.xs),
            Text(m.name, style: TText.sectionTitle),
            const SizedBox(height: TSpace.xxs),
            Text(m.description, style: TText.bodySm.muted, maxLines: 2, overflow: TextOverflow.ellipsis),
            if (m.price > 0 || m.kcal != null) ...[
              const SizedBox(height: TSpace.sm),
              Text.rich(TextSpan(children: [
                if (m.price > 0) TextSpan(text: rupees(m.price), style: TText.titleMd.strong.tint(TColors.success)),
                if (m.kcal != null) TextSpan(text: '${m.price > 0 ? '  ·  ' : ''}${m.kcal} kcal', style: TText.bodySm.muted),
              ])),
            ],
          ]),
        ),
      ]),
    );
  }
}
