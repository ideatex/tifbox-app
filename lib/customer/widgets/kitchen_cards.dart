import '../../core/ui.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../screens/kitchen_detail_screen.dart';

/// Offer set over a photo: the headline number large, the condition small
/// ("20% OFF" / "FIRST ORDER"). Sits on the photo's bottom scrim.
class OfferOverlay extends StatelessWidget {
  const OfferOverlay(this.k, {super.key, this.small = false});
  final Kitchen k;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final offer = k.offer ?? (k.freeDelivery ? 'FREE DELIVERY' : null);
    if (offer == null) return const SizedBox.shrink();
    final cut = offer.indexOf(' OFF');
    final head = cut < 0 ? offer : offer.substring(0, cut + 4);
    final rest = cut < 0 ? '' : offer.substring(cut + 4).trim();
    const shade = [Shadow(color: TColors.scrim, blurRadius: 8)];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text(head, style: (small ? TText.cardTitle : TText.headline).copyWith(color: Colors.white, shadows: shade), maxLines: 1, overflow: TextOverflow.ellipsis),
      if (rest.isNotEmpty) Text(rest, style: TText.caption.strong.copyWith(color: Colors.white, shadows: shade), maxLines: 1, overflow: TextOverflow.ellipsis),
    ]);
  }
}

/// Main kitchen card: the photo does the selling, three short lines answer
/// "is it good, how far, how much". The whole card opens the kitchen; there
/// are no buttons to choose between, so more kitchens fit on a screen.
class KitchenCard extends StatelessWidget {
  const KitchenCard(this.kitchen, {super.key});
  final Kitchen kitchen;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final k = kitchen;
    void open() => context.push(KitchenDetailScreen(kitchenId: k.id));
    return Semantics(
      container: true,
      label: '${k.name}, ${k.cuisine}, ${k.diet.label}, rated ${k.rating}, ${k.distance} away',
      child: Pressable(
        scale: .985,
        onTap: open,
        child: ColoredBox(
          color: Colors.transparent,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Hero(
              tag: 'kitchen-${k.id}',
              child: ImageCarousel(
                images: k.images,
                height: 184,
                radius: TRadius.lg,
                label: k.name,
                showCounter: false,
                dotsRight: true,
                onTap: open,
                overlay: (_) => [
                  Positioned(left: 14, right: 90, bottom: 10, child: IgnorePointer(child: Material(type: MaterialType.transparency, child: OfferOverlay(k)))),
                  Positioned(top: 4, right: 4, child: FavoriteButton(active: app.favorites.contains(k.id), onChanged: () => app.toggleFavorite(k.id))),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: TSpace.md),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(child: Text(k.name, style: TText.headlineSm, maxLines: 1, overflow: TextOverflow.ellipsis)),
                  if (k.verified) ...[const SizedBox(width: TSpace.xs), const VerifiedBadge(size: TIcon.md)],
                ]),
                const SizedBox(height: TSpace.xs),
                Row(children: [
                  RatingPill(k.rating, count: k.reviewCount, inline: true),
                  Flexible(child: Text('  ·  ${k.distance}  ·  ${rupees(k.startingPrice)}/meal', style: TText.titleSm, maxLines: 1, overflow: TextOverflow.ellipsis)),
                ]),
                const SizedBox(height: TSpace.xs),
                Row(children: [
                  DietBadge(k.diet, compact: true),
                  const SizedBox(width: TSpace.sm),
                  Expanded(child: Text('${k.cuisine} · ${k.slotNames}', style: TText.body.muted, maxLines: 1, overflow: TextOverflow.ellipsis)),
                ]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Small portrait card for horizontal rails.
class FeaturedKitchenCard extends StatelessWidget {
  const FeaturedKitchenCard(this.kitchen, {super.key, this.width = 164});
  final Kitchen kitchen;
  final double width;

  /// Height a rail needs at the current text size.
  static double railHeight(BuildContext context) => 152 + MediaQuery.textScalerOf(context).scale(58);

  @override
  Widget build(BuildContext context) {
    final k = kitchen;
    return Pressable(
      scale: .97,
      semanticLabel: '${k.name}, rated ${k.rating}, ${k.distance}',
      onTap: () => context.push(KitchenDetailScreen(kitchenId: k.id)),
      child: ExcludeSemantics(
        child: SizedBox(
          width: width,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(TRadius.lg),
              child: Stack(children: [
                FoodImage(k.images.first, height: 136, width: width),
                if (k.offer != null || k.freeDelivery) ...[
                  const Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: 64,
                    child: DecoratedBox(decoration: BoxDecoration(gradient: TColors.photoScrim)),
                  ),
                  Positioned(left: 10, right: 10, bottom: 8, child: OfferOverlay(k, small: true)),
                ],
              ]),
            ),
            const SizedBox(height: TSpace.sm),
            Text(k.name, style: TText.cardTitle, maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: TSpace.xs),
            Row(children: [
              RatingPill(k.rating, inline: true),
              Flexible(child: Text('  ·  ${k.distance}', style: TText.label, maxLines: 1, overflow: TextOverflow.ellipsis)),
            ]),
            const SizedBox(height: TSpace.xxs),
            Text(k.cuisine, style: TText.bodySm.muted, maxLines: 1, overflow: TextOverflow.ellipsis),
          ]),
        ),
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
    return TCard(
      padding: const EdgeInsets.all(TSpace.md),
      onTap: () => context.push(KitchenDetailScreen(kitchenId: k.id)),
      child: Row(children: [
        FoodImage(k.images.first, width: 88, height: 88, radius: TRadius.md, semanticLabel: k.name),
        const SizedBox(width: TSpace.md),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(child: Text(k.name, style: TText.cardTitle, maxLines: 1, overflow: TextOverflow.ellipsis)),
              if (k.verified) ...[const SizedBox(width: TSpace.xs), const VerifiedBadge(size: 16)],
            ]),
            const SizedBox(height: TSpace.xs),
            Row(children: [
              RatingPill(k.rating, inline: true),
              Flexible(child: Text('  ·  ${k.distance}  ·  ${rupees(k.startingPrice)}/meal', style: TText.label, maxLines: 1, overflow: TextOverflow.ellipsis)),
            ]),
            const SizedBox(height: TSpace.xs),
            Text('${k.cuisine} · ${k.diet.label}', style: TText.bodySm.muted, maxLines: 1, overflow: TextOverflow.ellipsis),
            if (k.offer != null) ...[const SizedBox(height: TSpace.sm), TBadge(k.offer!.replaceAll(' FIRST ORDER', ''), tone: Tone.peach, dense: true)],
          ]),
        ),
      ]),
    );
  }
}

/// Dish row for menus: words left, photo right, ADD overlapping the photo's
/// lower edge. No box around it: rows are separated by a dashed rule, so a
/// long menu scans as one list. Tapping anywhere but ADD opens the details.
class MealCard extends StatelessWidget {
  const MealCard({super.key, required this.meal, this.qty, this.onQty, this.showSlots = false, this.onTap, this.note});
  final Meal meal;

  /// Opens the meal details sheet.
  final VoidCallback? onTap;
  final int? qty;
  final ValueChanged<int>? onQty;
  final bool showSlots;

  /// Why it cannot be added right now ("Not served at Dinner").
  final String? note;

  @override
  Widget build(BuildContext context) {
    final m = meal;
    final best = m.type == ThaliType.office;
    return Pressable(
      onTap: onTap,
      scale: .99,
      child: ColoredBox(
        color: Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: TSpace.lg),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  VegMark(veg: m.veg),
                  const SizedBox(width: TSpace.sm),
                  if (best) ...[const Icon(Icons.star_rounded, size: TIcon.xs, color: TColors.primary), const SizedBox(width: TSpace.xxs)],
                  Flexible(
                    child: Text(m.type.tag, style: TText.label.tint(m.type == ThaliType.healthy ? TColors.success : best ? TColors.primary : TColors.onSurfaceVariant), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                ]),
                const SizedBox(height: TSpace.sm),
                Text(m.name, style: TText.headlineSm),
                const SizedBox(height: TSpace.xs),
                Text.rich(TextSpan(children: [
                  TextSpan(text: rupees(m.price), style: TText.titleMd),
                  if (m.kcal != null) TextSpan(text: '  ·  ${m.kcal} kcal', style: TText.bodySm.muted),
                ])),
                const SizedBox(height: TSpace.sm),
                Text(m.description, style: TText.bodySm.copyWith(height: 1.45).muted, maxLines: 3, overflow: TextOverflow.ellipsis),
                if (showSlots) ...[
                  const SizedBox(height: TSpace.sm),
                  Text(MealSlot.values.where(m.slots.contains).map((s) => s.label).join(' · '), style: TText.caption.muted),
                ],
                if (note != null) ...[
                  const SizedBox(height: TSpace.sm),
                  Row(children: [
                    const Icon(Icons.info_outline_rounded, size: TIcon.xs, color: TColors.warning),
                    const SizedBox(width: TSpace.xs),
                    Flexible(child: Text(note!, style: TText.bodySm.tint(TColors.warning))),
                  ]),
                ],
              ]),
            ),
            const SizedBox(width: TSpace.lg),
            SizedBox(
              width: 124,
              height: 132,
              child: Stack(alignment: Alignment.topCenter, children: [
                FoodImage(m.image, width: 124, height: 112, radius: TRadius.lg, semanticLabel: m.name),
                if (onQty != null) Positioned(bottom: 0, child: QuantityStepper(value: qty ?? 0, onChanged: onQty!, compact: true, lifted: true)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
