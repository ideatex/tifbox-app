import 'package:flutter/material.dart';

import '../../data/models.dart';
import '../icons.dart';
import '../tokens.dart';
import 'pressable.dart';

/// Green "verified" seal shown after kitchen names.
class VerifiedBadge extends StatelessWidget {
  const VerifiedBadge({super.key, this.size = 18, this.withLabel = false});
  final double size;
  final bool withLabel;

  @override
  Widget build(BuildContext context) {
    final icon = Icon(TIcons.verified, size: size, color: TColors.success, semanticLabel: 'Verified kitchen');
    if (!withLabel) return icon;
    return Row(mainAxisSize: MainAxisSize.min, children: [icon, const SizedBox(width: TSpace.xs), Text('Verified', style: TText.label.tint(TColors.success))]);
  }
}

/// FSSAI-style veg / non-veg mark: square outline with a filled dot
/// (non-veg uses a triangle). Combined diet shows both.
class VegMark extends StatelessWidget {
  const VegMark({super.key, required this.veg, this.size = 14});
  final bool veg;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = veg ? TColors.success : TColors.nonVeg;
    return Semantics(
      label: veg ? 'Vegetarian' : 'Non-vegetarian',
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(border: Border.all(color: c, width: 1.4), borderRadius: BorderRadius.circular(4), color: TColors.surface),
        alignment: Alignment.center,
        child: veg
            ? Container(width: size * 0.45, height: size * 0.45, decoration: BoxDecoration(color: c, shape: BoxShape.circle))
            : Icon(TIcons.nonVegMark, size: size * 0.62, color: c),
      ),
    );
  }
}

class DietBadge extends StatelessWidget {
  const DietBadge(this.diet, {super.key, this.compact = false});
  final Diet diet;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final marks = switch (diet) {
      Diet.pureVeg => [const VegMark(veg: true)],
      Diet.nonVeg => [const VegMark(veg: false)],
      Diet.both => [const VegMark(veg: true), const SizedBox(width: TSpace.xs), const VegMark(veg: false)],
    };
    return Row(mainAxisSize: MainAxisSize.min, children: [
      ...marks,
      if (!compact) ...[const SizedBox(width: TSpace.sm), Text(diet.label, style: TText.label.muted)],
    ]);
  }
}

enum Tone { brand, success, warning, error, neutral, espresso, peach, info }

(Color, Color) toneColors(Tone t) => switch (t) {
      Tone.brand => (TColors.primary, Colors.white),
      Tone.success => (TColors.successContainer, TColors.success),
      Tone.warning => (TColors.warningContainer, TColors.warning),
      Tone.error => (TColors.errorContainer, TColors.onErrorContainer),
      Tone.neutral => (TColors.surfaceContainer, TColors.onSurface),
      Tone.espresso => (TColors.espresso, Colors.white),
      Tone.peach => (TColors.secondaryContainer, TColors.onSecondaryContainer),
      Tone.info => (TColors.tertiaryContainer, TColors.tertiary),
    };

/// Small tag: offers on photos, status ("ACTIVE", "ON HOLD"), plan facts.
class TBadge extends StatelessWidget {
  const TBadge(this.label, {super.key, this.tone = Tone.brand, this.icon, this.uppercase = false, this.dense = false});

  const TBadge.offer(this.label, {super.key}) : tone = Tone.success, icon = null, uppercase = true, dense = false;
  const TBadge.status(this.label, {super.key, this.tone = Tone.success}) : icon = null, uppercase = true, dense = true;

  final String label;
  final Tone tone;
  final IconData? icon;
  final bool uppercase;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = this is TagOnEdge ? (TColors.success, Colors.white) : toneColors(tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: TSpace.sm + 2, vertical: TSpace.xs),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(TRadius.sm)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: TIcon.xs, color: fg), const SizedBox(width: TSpace.xs + 2)],
        Flexible(child: Text(uppercase ? label.toUpperCase() : label, maxLines: 1, overflow: TextOverflow.ellipsis, style: (uppercase ? TText.micro.copyWith(letterSpacing: .6) : TText.caption.medium).tint(fg))),
      ]),
    );
  }
}

/// Solid green tag that sits on a card's top edge: "POPULAR", "20% OFF".
class TagOnEdge extends TBadge {
  const TagOnEdge(super.label, {super.key}) : super(uppercase: true);

  /// Places [tag] over the top right edge of [child].
  static Widget over({required Widget child, String? tag}) => tag == null
      ? child
      : Stack(clipBehavior: Clip.none, children: [child, Positioned(top: -11, right: TSpace.lg, child: IgnorePointer(child: TagOnEdge(tag)))]);
}

/// White rating tag on photos, or inline "★ 4.9 (420)" in text.
class RatingPill extends StatelessWidget {
  const RatingPill(this.rating, {super.key, this.count, this.inline = false});
  final double rating;
  final int? count;
  final bool inline;

  @override
  Widget build(BuildContext context) {
    final row = Row(mainAxisSize: MainAxisSize.min, children: [
      const Icon(TIcons.star, size: TIcon.sm, color: TColors.success),
      const SizedBox(width: TSpace.xs),
      Text(rating.toStringAsFixed(1), style: TText.label),
      if (count != null) Text(' ($count)', style: TText.bodySm.muted),
    ]);
    return Semantics(
      label: 'Rated ${rating.toStringAsFixed(1)} out of 5',
      child: inline
          ? row
          : Container(
              padding: const EdgeInsets.symmetric(horizontal: TSpace.sm + 2, vertical: TSpace.xs),
              decoration: BoxDecoration(color: TColors.surface, borderRadius: BorderRadius.circular(TRadius.sm)),
              child: row,
            ),
    );
  }
}

/// Dark translucent pill used over photos ("1.2 km", "1/3 Photos").
class PhotoPill extends StatelessWidget {
  const PhotoPill(this.label, {super.key, this.icon});
  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: TSpace.sm, vertical: TSpace.xs),
        decoration: BoxDecoration(color: TColors.espresso.withValues(alpha: 0.72), borderRadius: BorderRadius.circular(TRadius.sm)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: TIcon.xs, color: Colors.white), const SizedBox(width: TSpace.xs)],
          Text(label, style: TText.caption.medium.tint(Colors.white)),
        ]),
      );
}

/// Slot tag on kitchen and meal cards: "Lunch" "Dinner".
class SlotTag extends StatelessWidget {
  const SlotTag(this.slot, {super.key, this.available = true, this.icon = true});
  final MealSlot slot;
  final bool available;
  final bool icon;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: TSpace.sm, vertical: TSpace.xs),
        decoration: BoxDecoration(color: available ? TColors.secondaryContainer : TColors.surfaceContainer, borderRadius: BorderRadius.circular(TRadius.sm)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon) ...[Icon(slot.icon, size: TIcon.xs, color: available ? TColors.onSecondaryContainer : TColors.outline), const SizedBox(width: TSpace.xs)],
          Text(slot.label, style: TText.caption.tint(available ? TColors.onSecondaryContainer : TColors.outline)),
        ]),
      );
}

/// Selectable chip (dates, filters, radius). Fills coral when selected and
/// keeps its width, so its neighbours stay where they are.
class TChip extends StatelessWidget {
  const TChip(this.label, {super.key, required this.selected, required this.onTap, this.icon, this.trailing, this.enabled = true});
  final String label;

  /// False looks disabled but keeps [onTap], which then explains why.
  final bool enabled;

  final bool selected;
  /// Null shows the chip disabled.
  final VoidCallback? onTap;
  final IconData? icon;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final off = onTap == null || !enabled;
    return Semantics(
      selected: selected,
      child: Pressable(
        focusRadius: TRadius.md,
        onTap: onTap,
        child: AnimatedContainer(
          duration: TMotion.stateChange,
          curve: TMotion.stateCurve,
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: TSpace.lg),
          decoration: BoxDecoration(
            color: off ? TColors.disabled : selected ? TColors.primary : TColors.surface,
            borderRadius: BorderRadius.circular(TRadius.md),
            border: Border.all(color: off ? TColors.disabled : selected ? TColors.primary : TColors.outlineVariant),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[Icon(icon, size: TIcon.sm, color: selected ? TColors.onPrimary : TColors.onSurfaceVariant), const SizedBox(width: TSpace.sm)],
            Text(label, style: TText.label.tint(off ? TColors.onDisabled : selected ? TColors.onPrimary : TColors.onSurface)),
            if (trailing != null) ...[const SizedBox(width: TSpace.xs), trailing!],
          ]),
        ),
      ),
    );
  }
}

/// White pill with sparkles on the coral gradient: "RECOMMENDED".
class RecommendedTag extends StatelessWidget {
  const RecommendedTag(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: TSpace.sm + 2, vertical: TSpace.xs),
        decoration: BoxDecoration(color: Colors.white, borderRadius: TRadius.pill),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(TIcons.sparkles, size: TIcon.xs, color: TColors.primary),
          const SizedBox(width: TSpace.xs + 2),
          Flexible(child: Text(label.toUpperCase(), semanticsLabel: label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TText.micro.copyWith(letterSpacing: .8).brand)),
        ]),
      );
}
