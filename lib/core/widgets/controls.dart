import 'package:flutter/material.dart';

import '../icons.dart';
import '../tokens.dart';
import 'badges.dart';
import 'layout.dart';
import 'pressable.dart';

/// The one "chosen" mark: an ink ring that fills coral with a tick.
class TRadioMark extends StatelessWidget {
  const TRadioMark(this.selected, {super.key, this.enabled = true, this.onColor = false});
  final bool selected;
  final bool enabled;

  /// White version for the coral gradient and photos.
  final bool onColor;

  @override
  Widget build(BuildContext context) => _Mark(selected: selected, enabled: enabled, onColor: onColor, shape: BoxShape.circle);
}

/// The one checkbox mark, drawn to match [TRadioMark].
class TCheckMark extends StatelessWidget {
  const TCheckMark(this.selected, {super.key, this.enabled = true});
  final bool selected;
  final bool enabled;

  @override
  Widget build(BuildContext context) => _Mark(selected: selected, enabled: enabled, shape: BoxShape.rectangle);
}

class _Mark extends StatelessWidget {
  const _Mark({required this.selected, required this.enabled, required this.shape, this.onColor = false});
  final bool selected;
  final bool enabled;
  final bool onColor;
  final BoxShape shape;

  @override
  Widget build(BuildContext context) {
    final fill = onColor ? Colors.white : TColors.primary;
    return AnimatedContainer(
      duration: TMotion.of(context, TMotion.surfaceExit),
      curve: TMotion.stateCurve,
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        color: selected ? (enabled ? fill : TColors.onDisabled) : Colors.transparent,
        shape: shape,
        borderRadius: shape == BoxShape.circle ? null : BorderRadius.circular(8),
        border: Border.all(color: !enabled ? TColors.outlineVariant : selected || onColor ? fill : TColors.onSurface, width: 2),
      ),
      child: AnimatedOpacity(
        opacity: selected ? 1 : 0,
        duration: TMotion.of(context, TMotion.surfaceExit),
        child: Icon(TIcons.check, size: TIcon.xs, color: onColor ? TColors.primary : Colors.white),
      ),
    );
  }
}

/// A 48 dp radio or checkbox row for filter and sort sheets.
class OptionRow extends StatelessWidget {
  const OptionRow({super.key, required this.label, required this.selected, required this.onTap, this.radio = false});
  final String label;
  final bool selected;
  final bool radio;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        checked: selected,
        inMutuallyExclusiveGroup: radio,
        child: Pressable(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: TSpace.minTouch),
            child: Row(children: [
              Expanded(child: Text(label, style: (selected ? TText.titleSm : TText.body).tint(onTap == null ? TColors.outline : TColors.onSurface))),
              const SizedBox(width: TSpace.sm),
              if (radio)
                TRadioMark(selected, enabled: onTap != null)
              else
                TCheckMark(selected, enabled: onTap != null),
            ]),
          ),
        ),
      );
}

/// Checkbox with its label. The whole row toggles it. Pass [child] when the
/// label is rich text (terms and conditions).
class TCheckTile extends StatelessWidget {
  const TCheckTile({super.key, required this.value, required this.onChanged, this.title, this.subtitle, this.child});
  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? title;
  final String? subtitle;
  final Widget? child;

  @override
  Widget build(BuildContext context) => Semantics(
        checked: value,
        enabled: onChanged != null,
        child: Pressable(
          onTap: onChanged == null ? null : () => onChanged!(!value),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: TSpace.minTouch),
            child: Row(children: [
              TCheckMark(value, enabled: onChanged != null),
              const SizedBox(width: TSpace.md),
              Expanded(
                child: child ??
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(title ?? '', style: TText.titleSm.tint(onChanged == null ? TColors.outline : TColors.onSurface)),
                      if (subtitle != null) Text(subtitle!, style: TText.bodySm.muted),
                    ]),
              ),
            ]),
          ),
        ),
      );
}

/// Switch with its label. The whole row toggles it.
class TSwitchTile extends StatelessWidget {
  const TSwitchTile({super.key, required this.value, required this.onChanged, required this.title, this.subtitle, this.leading, this.inset = true});
  final bool value;
  final ValueChanged<bool>? onChanged;
  final String title;
  final String? subtitle;
  final Widget? leading;

  /// Side padding for use inside a zero-padding card; false in forms.
  final bool inset;

  @override
  Widget build(BuildContext context) => SwitchListTile(
        value: value,
        onChanged: onChanged,
        contentPadding: EdgeInsets.symmetric(horizontal: inset ? TSpace.lg : 0),
        horizontalTitleGap: TSpace.md,
        secondary: leading,
        title: Text(title, style: TText.titleSm),
        subtitle: subtitle == null ? null : Text(subtitle!, style: TText.bodySm.muted),
      );
}

/// A card you choose from a set: address, slot, payment method. Selected is
/// always the same: coral border, filled icon well and tick.
class TSelectCard extends StatelessWidget {
  const TSelectCard({super.key, required this.selected, required this.icon, required this.child, this.onTap, this.trailing, this.enabled = true, this.alignTop = false});
  final bool selected;
  final IconData icon;
  final Widget child;
  final VoidCallback? onTap;
  final Widget? trailing;

  /// False fades the card but keeps it tappable, so [onTap] can explain why.
  final bool enabled;
  final bool alignTop;

  @override
  Widget build(BuildContext context) => Semantics(
        selected: selected,
        enabled: enabled,
        child: TCard(
          onTap: onTap,
          border: selected ? TColors.primary : null,
          child: Row(crossAxisAlignment: alignTop ? CrossAxisAlignment.start : CrossAxisAlignment.center, children: [
            Opacity(opacity: enabled ? 1 : TOpacity.disabled, child: IconWell(icon, size: 48, color: selected ? TColors.onPrimary : TColors.primary, background: selected ? TColors.primary : TColors.secondaryContainer)),
            const SizedBox(width: TSpace.md + 2),
            Expanded(child: Opacity(opacity: enabled ? 1 : TOpacity.disabled, child: child)),
            const SizedBox(width: TSpace.sm),
            trailing ?? TRadioMark(selected, enabled: enabled),
          ]),
        ),
      );
}

/// Inline message inside a page: a tip, a reminder, a result. Snackbars are
/// for things that just happened; this is for things that stay true.
class TNotice extends StatelessWidget {
  const TNotice(this.text, {super.key, this.title, this.icon = TIcons.info, this.tone = Tone.neutral});
  final String text;
  final String? title;
  final IconData icon;
  final Tone tone;

  @override
  Widget build(BuildContext context) {
    final tip = tone == Tone.neutral;
    final (bg, fg) = toneColors(tone);
    final accent = tip ? TColors.primary : fg;
    return Container(
      padding: const EdgeInsets.all(TSpace.lg),
      decoration: BoxDecoration(
        color: tip ? null : bg,
        gradient: tip ? TColors.tipGradient : null,
        borderRadius: BorderRadius.circular(TRadius.md),
        border: tip ? null : Border.all(color: fg.withValues(alpha: .35)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: TIcon.md, color: accent),
        const SizedBox(width: TSpace.md),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (title != null) Text(title!, style: TText.titleSm.tint(tip ? TColors.onSurface : accent)),
            Text(text, style: TText.bodySm.tint(TColors.onSurface)),
          ]),
        ),
      ]),
    );
  }
}

/// Rounded progress line (plan usage, rating breakdown).
class TProgressLine extends StatelessWidget {
  const TProgressLine(this.value, {super.key, this.color = TColors.primary, this.track = TColors.surfaceHigh});
  final double value;
  final Color color;
  final Color track;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: TRadius.pill,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: value),
          duration: TMotion.of(context, TMotion.emphasis),
          curve: TMotion.enterCurve,
          builder: (_, v, _) => LinearProgressIndicator(value: v, minHeight: 8, color: color, backgroundColor: track),
        ),
      );
}

/// Circular progress with content in the middle (meals used, time to accept).
class TProgressRing extends StatelessWidget {
  const TProgressRing(this.value, {super.key, this.size = 72, this.stroke = 6, this.color = TColors.primary, this.child});
  final double value;
  final double size;
  final double stroke;
  final Color color;
  final Widget? child;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: Stack(alignment: Alignment.center, children: [
          SizedBox(
            width: size,
            height: size,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: value),
              duration: TMotion.of(context, TMotion.emphasis),
              curve: TMotion.enterCurve,
              builder: (_, v, _) => CircularProgressIndicator(value: v, strokeWidth: stroke, color: color, backgroundColor: TColors.surfaceHigh, strokeCap: StrokeCap.round),
            ),
          ),
          ?child,
        ]),
      );
}
