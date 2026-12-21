import 'package:flutter/material.dart';

import '../../data/models.dart';
import '../tokens.dart';
import 'pressable.dart';

/// Green "verified" seal shown after kitchen names.
class VerifiedBadge extends StatelessWidget {
  const VerifiedBadge({super.key, this.size = 18, this.withLabel = false});
  final double size;
  final bool withLabel;

  @override
  Widget build(BuildContext context) {
    final icon = Icon(Icons.verified_rounded, size: size, color: TColors.success, semanticLabel: 'Verified kitchen');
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
        decoration: BoxDecoration(border: Border.all(color: c, width: 1.4), borderRadius: BorderRadius.circular(3), color: TColors.surface),
        alignment: Alignment.center,
        child: veg
            ? Container(width: size * 0.45, height: size * 0.45, decoration: BoxDecoration(color: c, shape: BoxShape.circle))
            : Icon(Icons.change_history_rounded, size: size * 0.62, color: c),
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

/// Pill badge: offers on photos, status labels ("ACTIVE", "ON HOLD"), tags.
class TBadge extends StatelessWidget {
  const TBadge(this.label, {super.key, this.tone = Tone.brand, this.icon, this.uppercase = false, this.dense = false});

  const TBadge.offer(this.label, {super.key}) : tone = Tone.brand, icon = Icons.local_offer_rounded, uppercase = true, dense = false;
  const TBadge.status(this.label, {super.key, this.tone = Tone.success}) : icon = null, uppercase = true, dense = true;

  final String label;
  final Tone tone;
  final IconData? icon;
  final bool uppercase;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = toneColors(tone);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: dense ? TSpace.sm : TSpace.md, vertical: dense ? TSpace.xxs : TSpace.xs),
      decoration: BoxDecoration(color: bg, borderRadius: TRadius.pill),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: TIcon.xs, color: fg), const SizedBox(width: TSpace.xs)],
        Text(uppercase ? label.toUpperCase() : label, style: (dense ? TText.caption.medium : TText.label).tint(fg)),
      ]),
    );
  }
}

/// Green rating block "4.9 ★" (kitchen card) or inline "★ 4.9 (420)".
class RatingPill extends StatelessWidget {
  const RatingPill(this.rating, {super.key, this.count, this.inline = false});
  final double rating;
  final int? count;
  final bool inline;

  @override
  Widget build(BuildContext context) {
    if (inline) {
      return Row(mainAxisSize: MainAxisSize.min, children: [
        const CircleAvatar(radius: 8, backgroundColor: TColors.success, child: Icon(Icons.star_rounded, size: TIcon.xs, color: Colors.white)),
        const SizedBox(width: TSpace.xs),
        Text(rating.toStringAsFixed(1), style: TText.label),
        if (count != null) Text(' ($count)', style: TText.label.muted),
      ]);
    }
    return Semantics(
      label: 'Rated ${rating.toStringAsFixed(1)} out of 5',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: TSpace.sm, vertical: TSpace.xs),
        decoration: BoxDecoration(color: TColors.success, borderRadius: BorderRadius.circular(TRadius.sm)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(rating.toStringAsFixed(1), style: TText.label.tint(Colors.white)),
          const SizedBox(width: TSpace.xxs),
          const Icon(Icons.star_rounded, size: TIcon.xs, color: Colors.white),
        ]),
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
        decoration: BoxDecoration(color: TColors.espresso.withValues(alpha: 0.82), borderRadius: TRadius.pill),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: TIcon.xs, color: Colors.white), const SizedBox(width: TSpace.xs)],
          Text(label, style: TText.caption.medium.tint(Colors.white)),
        ]),
      );
}

/// Neutral slot tag on kitchen cards: "Breakfast" "Lunch" "Dinner".
/// Unavailable slots are struck through so the layout never jumps.
class SlotTag extends StatelessWidget {
  const SlotTag(this.slot, {super.key, this.available = true});
  final MealSlot slot;
  final bool available;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: TSpace.sm, vertical: TSpace.xs),
        decoration: BoxDecoration(color: available ? TColors.surfaceContainer : Colors.transparent, borderRadius: TRadius.pill, border: available ? null : Border.all(color: TColors.outlineVariant)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(slot.icon, size: TIcon.xs, color: available ? TColors.primary : TColors.outline),
          const SizedBox(width: TSpace.xs),
          Text(slot.label,
              style: TText.caption.medium.copyWith(
                color: available ? TColors.onSurface : TColors.outline,
                decoration: available ? null : TextDecoration.lineThrough,
              )),
        ]),
      );
}

/// Selectable chip (filters, sort, radius). Peach when selected.
class TChip extends StatelessWidget {
  const TChip(this.label, {super.key, required this.selected, required this.onTap, this.icon, this.trailing, this.dismissible = false});
  final String label;

  /// Quick filters: selected shows an ✕ at the end (tap again to clear)
  /// instead of a leading check.
  final bool dismissible;
  final bool selected;
  /// Null shows the chip disabled.
  final VoidCallback? onTap;
  final IconData? icon;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final off = onTap == null;
    return Semantics(
      selected: selected,
      child: Pressable(
        focusRadius: TRadius.full,
        onTap: onTap,
        child: AnimatedContainer(
          duration: TMotion.stateChange,
          curve: TMotion.stateCurve,
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: TSpace.md),
          decoration: BoxDecoration(
            color: off ? TColors.disabled : selected ? TColors.secondaryContainer : TColors.surface,
            borderRadius: TRadius.pill,
            border: Border.all(color: off ? TColors.disabled : selected ? TColors.primary : TColors.outlineVariant, width: selected ? 1.4 : 1),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (selected && !dismissible) ...[const Icon(Icons.check_rounded, size: TIcon.sm, color: TColors.primary), const SizedBox(width: TSpace.xs)]
            else if (icon != null) ...[Icon(icon, size: TIcon.sm, color: TColors.onSurfaceVariant), const SizedBox(width: TSpace.xs)],
            Text(label, style: TText.label.tint(off ? TColors.onDisabled : selected ? TColors.onSecondaryContainer : TColors.onSurface)),
            if (selected && dismissible) ...[const SizedBox(width: TSpace.xs), const Icon(Icons.close_rounded, size: TIcon.sm, color: TColors.primary)]
            else if (trailing != null) ...[const SizedBox(width: TSpace.xs), trailing!],
          ]),
        ),
      ),
    );
  }
}
