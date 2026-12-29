import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../icons.dart';
import '../tokens.dart';
import 'pressable.dart';

enum TButtonVariant { primary, secondary, tonal, espresso, text, danger, success }

enum TButtonSize { lg, md, sm }

/// The one button. Soft 16 dp corners; three heights (56 page action, 46
/// inside cards, 38 inline). Pass [trailingText] for a
/// price-in-button CTA: label left, amount right.
///
/// * primary: flat coral fill, the one main action per screen
/// * secondary: outlined, the alternative action
/// * tonal: blush fill, low-emphasis actions inside cards
/// * espresso: white, on photos and on the coral gradient
/// * text: inline links ("View all", "Forgot password?")
///
/// Disabled (no [onPressed]) is a solid grey-cream, not a faded colour.
/// Which side of a text button lines up with the layout edge. The label sits
/// flush on that side while the tap area stays at least 48 wide.
enum TButtonEdge { none, start, end }

class TButton extends StatelessWidget {
  const TButton(
    this.label, {
    super.key,
    this.onPressed,
    this.variant = TButtonVariant.primary,
    this.size = TButtonSize.lg,
    this.icon,
    this.trailingIcon,
    this.loading = false,
    this.expand = true,
    this.trailingText,
    this.edge = TButtonEdge.none,
  });

  const TButton.secondary(this.label, {super.key, this.onPressed, this.size = TButtonSize.lg, this.icon, this.trailingIcon, this.loading = false, this.expand = true, this.trailingText})
      : variant = TButtonVariant.secondary,
        edge = TButtonEdge.none;
  const TButton.tonal(this.label, {super.key, this.onPressed, this.size = TButtonSize.md, this.icon, this.trailingIcon, this.loading = false, this.expand = false, this.trailingText})
      : variant = TButtonVariant.tonal,
        edge = TButtonEdge.none;
  const TButton.text(this.label, {super.key, this.onPressed, this.size = TButtonSize.sm, this.icon, this.trailingIcon, this.loading = false, this.expand = false, this.trailingText, this.edge = TButtonEdge.none})
      : variant = TButtonVariant.text;

  final String label;
  final VoidCallback? onPressed;
  final TButtonVariant variant;
  final TButtonSize size;
  final IconData? icon;
  final IconData? trailingIcon;
  final bool loading;
  final bool expand;
  final String? trailingText;
  final TButtonEdge edge;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    final (Color, Color, Color?) look = switch (variant) {
      TButtonVariant.primary => (TColors.primary, TColors.onPrimary, null),
      TButtonVariant.secondary => (TColors.surface, TColors.primary, TColors.secondaryContainer),
      TButtonVariant.tonal => (TColors.secondaryContainer, TColors.onSecondaryContainer, null),
      TButtonVariant.espresso => (TColors.surface, TColors.primary, null),
      TButtonVariant.text => (Colors.transparent, TColors.primary, null),
      TButtonVariant.danger => (TColors.surface, TColors.error, TColors.errorContainer),
      TButtonVariant.success => (TColors.success, Colors.white, null),
    };
    final off = onPressed == null;
    final fg = off ? TColors.onDisabled : look.$2;
    final bg = !off ? look.$1 : variant == TButtonVariant.text ? Colors.transparent : TColors.disabled;
    final border = off ? null : look.$3;
    final h = switch (size) { TButtonSize.lg => 56.0, TButtonSize.md => 46.0, TButtonSize.sm => 38.0 };
    final radius = BorderRadius.circular(size == TButtonSize.sm ? TRadius.sm : TRadius.md);
    final style = switch (size) { TButtonSize.lg => TText.titleMd, TButtonSize.md => TText.labelLg, TButtonSize.sm => TText.label };
    final pad = switch (size) { TButtonSize.lg => TSpace.xl, TButtonSize.md => TSpace.lg, TButtonSize.sm => TSpace.md };
    final iconSize = size == TButtonSize.sm ? TIcon.sm : TIcon.md;

    final label = trailingText != null
        ? Row(children: [
            if (icon != null) ...[Icon(icon, size: iconSize, color: fg), const SizedBox(width: TSpace.sm)],
            Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: Text(this.label, style: style.tint(fg), maxLines: 1))),
            const SizedBox(width: TSpace.md),
            RollingText(trailingText!, style: style.tint(fg).strong),
          ])
        : Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[Icon(icon, size: iconSize, color: fg), const SizedBox(width: TSpace.sm)],
            // A label shrinks a little before it would ever be cut off.
            Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(this.label, style: style.tint(fg), maxLines: 1))),
            if (trailingIcon != null) ...[const SizedBox(width: TSpace.sm), Icon(trailingIcon, size: iconSize, color: fg)],
          ]);
    // The label keeps its place under the spinner, so the button never
    // changes size while it works.
    final content = Stack(alignment: Alignment.center, children: [
      Visibility.maintain(visible: !loading, child: label),
      if (loading) Positioned.fill(child: Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: fg)))),
    ]);

    return Semantics(
      enabled: enabled,
      child: Pressable(
        onTap: enabled
            ? () {
                if (variant == TButtonVariant.primary) HapticFeedback.lightImpact();
                onPressed!();
              }
            : null,
        haptic: variant != TButtonVariant.primary,
        child: AnimatedContainer(
          duration: TMotion.stateChange,
          height: variant == TButtonVariant.text ? null : h,
          constraints: BoxConstraints(minHeight: variant == TButtonVariant.text ? TSpace.minTouch : 0, minWidth: edge == TButtonEdge.none ? 0 : TSpace.minTouch),
          width: expand ? double.infinity : null,
          padding: switch (edge) {
            TButtonEdge.none => EdgeInsets.symmetric(horizontal: variant == TButtonVariant.text ? TSpace.xs : pad),
            TButtonEdge.start => const EdgeInsets.only(right: TSpace.xs),
            TButtonEdge.end => const EdgeInsets.only(left: TSpace.xs),
          },
          decoration: BoxDecoration(
            color: bg,
            borderRadius: radius,
            border: border == null ? null : Border.all(color: border, width: 1.6),
          ),
          alignment: edge == TButtonEdge.none ? Alignment.center : null,
          child: edge == TButtonEdge.none
              ? content
              : Align(alignment: edge == TButtonEdge.start ? Alignment.centerLeft : Alignment.centerRight, widthFactor: 1, heightFactor: 1, child: content),
        ),
      ),
    );
  }
}

/// Round 42 dp icon button on white (header actions, back, over photos).
/// Optional dot or count badge.
class TIconButton extends StatelessWidget {
  const TIconButton(this.icon, {super.key, this.onPressed, this.badge, this.dot = false, this.tooltip, this.filled = true, this.color, this.size = 42, this.background, this.edge = TButtonEdge.none});

  /// Puts the circle flush with that side of its 48 dp tap area.
  final TButtonEdge edge;

  final IconData icon;
  final VoidCallback? onPressed;
  final int? badge;
  final bool dot;
  final String? tooltip;
  final bool filled;
  final Color? color;
  final Color? background;
  final double size;

  @override
  Widget build(BuildContext context) {
    final btn = Pressable(
      onTap: onPressed,
      focusRadius: TRadius.full,
      semanticLabel: (badge ?? 0) > 0 && tooltip != null ? '$tooltip, $badge' : tooltip,
      child: SizedBox(
        width: TSpace.minTouch,
        height: TSpace.minTouch,
        child: Align(
          alignment: switch (edge) { TButtonEdge.none => Alignment.center, TButtonEdge.start => Alignment.centerLeft, TButtonEdge.end => Alignment.centerRight },
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  color: background ?? (filled ? TColors.surface : Colors.transparent),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: TIcon.md, color: onPressed == null ? TColors.onDisabled : color ?? TColors.onSurface),
              ),
              if (dot)
                Positioned(
                  top: 8,
                  right: 9,
                  child: Container(width: 8, height: 8, decoration: BoxDecoration(color: TColors.primary, shape: BoxShape.circle, border: Border.all(color: TColors.surface, width: 1.5))),
                ),
              if (badge != null && badge! > 0)
                Positioned(
                  top: -2,
                  right: -2,
                  child: CountBadge(badge!),
                ),
            ],
          ),
        ),
      ),
    );
    return tooltip == null ? btn : Tooltip(message: tooltip!, child: btn);
  }
}

/// Favourite heart. The filled heart fades in over the outline.
class FavoriteButton extends StatelessWidget {
  const FavoriteButton({super.key, required this.active, required this.onChanged, this.size = 36});
  final bool active;
  final VoidCallback onChanged;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        toggled: active,
        label: active ? 'Remove from favourites' : 'Save kitchen',
        child: Pressable(
          haptic: false,
          focusRadius: TRadius.full,
          onTap: () {
            HapticFeedback.lightImpact();
            onChanged();
          },
          child: SizedBox(
            width: TSpace.minTouch,
            height: TSpace.minTouch,
            child: Center(
              child: Container(
                width: size,
                height: size,
                decoration: const BoxDecoration(color: TColors.surface, shape: BoxShape.circle),
                child: AnimatedSwitcher(
                  duration: TMotion.of(context, TMotion.surfaceExit),
                  child: Icon(active ? TIcons.heartFill : TIcons.heart, key: ValueKey(active), size: TIcon.md, color: active ? TColors.primary : TColors.onSurfaceVariant),
                ),
              ),
            ),
          ),
        ),
      );
}

/// A small count pill: unread alerts, live orders, filters in use.
class CountBadge extends StatelessWidget {
  const CountBadge(this.count, {super.key});
  final int count;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Container(
          constraints: const BoxConstraints(minWidth: 18),
          height: 18,
          padding: const EdgeInsets.symmetric(horizontal: TSpace.xs),
          decoration: BoxDecoration(color: TColors.primary, borderRadius: TRadius.pill, border: Border.all(color: TColors.surface, width: 1.5)),
          alignment: Alignment.center,
          child: Text(count > 99 ? '99+' : '$count', style: TText.micro.tint(Colors.white)),
        ),
      );
}

/// Micro-interaction: "Price update". When [text] changes (a total, a
/// count) the old value slides up and out while the new one rises in, so
/// the change is noticed without a flashing colour. Instant under reduced
/// motion.
class RollingText extends StatelessWidget {
  const RollingText(this.text, {super.key, required this.style});
  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
        duration: TMotion.of(context, TMotion.surfaceEnter),
        switchInCurve: TMotion.enterCurve,
        switchOutCurve: TMotion.exitCurve,
        layoutBuilder: (current, previous) => Stack(alignment: Alignment.centerRight, children: [...previous, ?current]),
        transitionBuilder: (child, a) {
          final incoming = child.key == ValueKey(text);
          return ClipRect(
            child: SlideTransition(
              position: Tween(begin: Offset(0, incoming ? .6 : -.6), end: Offset.zero).animate(a),
              child: FadeTransition(opacity: a, child: child),
            ),
          );
        },
        child: Text(text, key: ValueKey(text), style: style),
      );
}
