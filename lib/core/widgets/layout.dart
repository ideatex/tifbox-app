import 'package:flutter/material.dart';

import '../tokens.dart';
import 'buttons.dart';
import 'pressable.dart';

/// Top app bar: circular back button, title (+ optional subtitle), actions.
class TAppBar extends StatelessWidget implements PreferredSizeWidget {
  const TAppBar({super.key, this.title, this.subtitle, this.actions, this.showBack = true, this.onBack, this.large = false, this.background});
  final String? title;
  final String? subtitle;
  final List<Widget>? actions;
  final bool showBack;
  final VoidCallback? onBack;
  final bool large;
  final Color? background;

  @override
  Size get preferredSize => Size.fromHeight(large ? 72 : 64);

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop();
    return AppBar(
      toolbarHeight: preferredSize.height,
      automaticallyImplyLeading: false,
      backgroundColor: background,
      titleSpacing: showBack && canPop ? TSpace.sm : TSpace.page,
      // Exactly the button: wider and the toolbar would centre it off-margin.
      leadingWidth: TSpace.lg + TSpace.minTouch,
      leading: showBack && canPop
          ? Padding(
              padding: const EdgeInsets.only(left: TSpace.lg),
              child: TIconButton(Icons.arrow_back_rounded, tooltip: 'Back', onPressed: onBack ?? () => Navigator.maybePop(context)),
            )
          : null,
      title: title == null
          ? null
          : Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(title!, style: large ? TText.headlineLg : TText.headlineSm, overflow: TextOverflow.ellipsis),
              if (subtitle != null) Text(subtitle!, style: TText.bodySm.muted, overflow: TextOverflow.ellipsis),
            ]),
      // 16 here + 4 inside every button = the 20 dp page margin.
      actions: [...?actions, const SizedBox(width: TSpace.lg)],
    );
  }
}

/// Section header: Radio Canada Big title + terracotta "View all" link.
///
/// Carries its own 12 dp above and [gap] below, and is always at least 48
/// tall, so a section with a link and one without keep the same rhythm. Put
/// [TSpace.lg] before it (16 + 12 = the 28 dp section gap) and nothing after.
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.action, this.onAction, this.subtitle, this.gap = TSpace.md, this.padding = const EdgeInsets.symmetric(horizontal: TSpace.page)});
  final String title;
  final String? subtitle;
  final String? action;
  final VoidCallback? onAction;
  final EdgeInsets padding;
  final double gap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: padding,
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Expanded(
            child: Container(
              constraints: BoxConstraints(minHeight: subtitle == null ? TSpace.xl + gap + TSpace.md : 0),
              padding: EdgeInsets.only(top: TSpace.md, bottom: gap),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Semantics(header: true, child: Text(title, style: TText.sectionTitle)),
                if (subtitle != null) Text(subtitle!, style: TText.bodySm.muted),
              ]),
            ),
          ),
          if (action != null) TButton.text(action!, edge: TButtonEdge.end, onPressed: onAction),
        ]),
      );
}

/// White card with web radius + shadow. Tappable cards get press feedback.
class TCard extends StatelessWidget {
  const TCard({super.key, required this.child, this.onTap, this.padding = const EdgeInsets.all(TSpace.lg), this.color, this.border, this.shadow = true, this.radius, this.gradient, this.clip = false});
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  final Color? color;
  final Color? border;
  final bool shadow;
  final double? radius;
  final Gradient? gradient;
  final bool clip;

  @override
  Widget build(BuildContext context) {
    final card = AnimatedContainer(
      duration: TMotion.stateChange,
      padding: padding,
      clipBehavior: clip ? Clip.antiAlias : Clip.none,
      decoration: BoxDecoration(
        color: gradient == null ? (color ?? TColors.surface) : null,
        gradient: gradient,
        borderRadius: BorderRadius.circular(radius ?? TRadius.lg),
        border: border != null
            ? Border.all(color: border!, width: 1.4)
            : (gradient == null && (color == null || color == TColors.surface) ? Border.all(color: TColors.hairline) : null),
        boxShadow: shadow ? TShadow.soft : null,
      ),
      // Lets ListTiles / InkWells inside a card paint their ripple on the card.
      child: Material(type: MaterialType.transparency, child: child),
    );
    return onTap == null ? card : Pressable(onTap: onTap, scale: .985, focusRadius: radius ?? TRadius.lg, child: card);
  }
}

/// Espresso radial-gradient hero card (promo banner, live status, success).
class EspressoCard extends StatelessWidget {
  const EspressoCard({super.key, required this.child, this.padding = const EdgeInsets.all(TSpace.lg), this.onTap});
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = Container(
      padding: padding,
      decoration: BoxDecoration(gradient: TColors.espressoGradient, borderRadius: BorderRadius.circular(TRadius.lg), boxShadow: TShadow.soft),
      child: DefaultTextStyle.merge(style: const TextStyle(color: Colors.white), child: child),
    );
    return onTap == null ? c : Pressable(onTap: onTap, scale: .985, focusRadius: TRadius.lg, child: c);
  }
}

/// Icon in a tinted circle well (list rows, slot tiles, notifications).
class IconWell extends StatelessWidget {
  const IconWell(this.icon, {super.key, this.size = 40, this.color = TColors.primary, this.background = TColors.surfaceContainer, this.square = false});
  final IconData icon;
  final double size;
  final Color color;
  final Color background;
  final bool square;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: background, shape: square ? BoxShape.rectangle : BoxShape.circle, borderRadius: square ? BorderRadius.circular(TRadius.md) : null),
        child: Icon(icon, color: color, size: size >= 56 ? TIcon.xl : TIcon.md),
      );
}

/// Settings/profile style row: icon well, title, subtitle, trailing.
class TListTile extends StatelessWidget {
  const TListTile({super.key, required this.title, this.subtitle, this.icon, this.trailing, this.onTap, this.danger = false, this.dense = false, this.value, this.inset = true});
  final String title;
  /// Short muted value shown before the chevron ("2 saved", "English").
  final String? value;
  final String? subtitle;
  final IconData? icon;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool danger;
  final bool dense;

  /// Side padding for use inside a zero-padding card; false directly on a page.
  final bool inset;

  @override
  Widget build(BuildContext context) {
    final fg = danger ? TColors.error : TColors.onSurface;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(TRadius.lg),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: dense ? 52 : 64),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: inset ? TSpace.lg : 0, vertical: TSpace.md),
            child: Row(children: [
              if (icon != null) ...[
                IconWell(icon!, square: true, color: danger ? TColors.error : TColors.primary, background: danger ? TColors.errorContainer : TColors.surfaceContainer),
                const SizedBox(width: TSpace.md),
              ],
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(title, style: TText.titleSm.tint(fg)),
                  if (subtitle != null) ...[const SizedBox(height: TSpace.xxs), Text(subtitle!, style: TText.bodySm.muted)],
                ]),
              ),
              if (value != null) ...[const SizedBox(width: TSpace.sm), Text(value!, style: TText.bodySm.muted)],
              trailing ?? (onTap != null ? const Icon(Icons.chevron_right_rounded, color: TColors.outline) : const SizedBox()),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Label/value row for bill summaries.
class BillRow extends StatelessWidget {
  const BillRow(this.label, this.value, {super.key, this.bold = false, this.valueColor, this.sub});
  final String label;
  final String value;
  final String? sub;
  final bool bold;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: TSpace.xs),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: bold ? TText.titleMd : TText.body.muted),
              if (sub != null) Text(sub!, style: TText.bodySm.muted),
            ]),
          ),
          Text(value, style: (bold ? TText.headlineSm : TText.titleSm).tint(valueColor ?? TColors.onSurface)),
        ]),
      );
}

class DashedDivider extends StatelessWidget {
  const DashedDivider({super.key, this.color = TColors.outlineVariant});
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: TSpace.sm),
        child: LayoutBuilder(builder: (context, c) {
          final n = (c.maxWidth / 8).floor();
          return Row(children: List.generate(n, (_) => Expanded(child: Container(height: 1, margin: const EdgeInsets.symmetric(horizontal: TSpace.xxs), color: color))));
        }),
      );
}

/// Sticky bottom action area: the CTA floats on the page background, with a
/// hairline above it so it reads as separate from the scrolling content.
class StickyBar extends StatelessWidget {
  const StickyBar({super.key, required this.child, this.top});
  final Widget child;
  final Widget? top;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: const BoxDecoration(
          color: TColors.surface,
          border: Border(top: BorderSide(color: TColors.hairline)),
        ),
        child: SafeArea(
          top: false,
          minimum: const EdgeInsets.only(bottom: TSpace.sm),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(TSpace.page, TSpace.md, TSpace.page, TSpace.xs),
            child: Column(mainAxisSize: MainAxisSize.min, children: [if (top != null) ...[top!, const SizedBox(height: TSpace.md)], child]),
          ),
        ),
      );
}

/// Expanding card: header always visible, body animates open with a
/// rotating chevron (micro-interaction: "Card expansion").
class ExpandableCard extends StatefulWidget {
  const ExpandableCard({super.key, required this.header, required this.body, this.initiallyExpanded = false, this.padding = const EdgeInsets.all(TSpace.lg), this.toggleLabel});
  final Widget header;
  final Widget body;
  final bool initiallyExpanded;
  final EdgeInsets padding;

  /// Text for a toggle line under the header. Use it when the header has its
  /// own right-aligned column, which a side chevron would push off the edge.
  final String? toggleLabel;

  @override
  State<ExpandableCard> createState() => _ExpandableCardState();
}

class _ExpandableCardState extends State<ExpandableCard> {
  late bool _open = widget.initiallyExpanded;

  Widget _chevron(double size, Color color) => AnimatedRotation(
        turns: _open ? .5 : 0,
        duration: TMotion.surfaceEnter,
        curve: TMotion.enterCurve,
        child: Icon(Icons.expand_more_rounded, size: size, color: color),
      );

  @override
  Widget build(BuildContext context) => TCard(
        padding: EdgeInsets.zero,
        border: _open ? TColors.secondaryContainer : null,
        child: Column(children: [
          Semantics(
            button: true,
            expanded: _open,
            child: InkWell(
              borderRadius: BorderRadius.circular(TRadius.lg),
              onTap: () => setState(() => _open = !_open),
              child: Padding(
                padding: widget.padding,
                child: widget.toggleLabel == null
                    ? Row(children: [Expanded(child: widget.header), _chevron(TIcon.lg, TColors.onSurfaceVariant)])
                    : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        widget.header,
                        const SizedBox(height: TSpace.xs),
                        Row(children: [Text(widget.toggleLabel!, style: TText.label.brand), const SizedBox(width: TSpace.xs), _chevron(TIcon.md, TColors.primary)]),
                      ]),
              ),
            ),
          ),
          AnimatedSize(
            duration: TMotion.surfaceEnter,
            curve: TMotion.enterCurve,
            alignment: Alignment.topCenter,
            child: _open
                ? Padding(padding: EdgeInsets.fromLTRB(widget.padding.left, 0, widget.padding.right, widget.padding.bottom), child: widget.body)
                : const SizedBox(width: double.infinity),
          ),
        ]),
      );
}

/// Docked bottom navigation: white, edge to edge, with a terracotta bar that
/// slides along the top edge to the active tab. Docked (not floating) so the
/// cart bar can stack directly on it and no content hides behind.
class TNavItem {
  const TNavItem(this.icon, this.activeIcon, this.label, {this.badge = 0});
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final int badge;
}

class TBottomNav extends StatelessWidget {
  const TBottomNav({super.key, required this.items, required this.index, required this.onTap});
  final List<TNavItem> items;
  final int index;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(color: TColors.surface, border: Border(top: BorderSide(color: TColors.hairline)), boxShadow: TShadow.up),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 62,
          child: Stack(children: [
            AnimatedAlign(
              duration: TMotion.of(context, TMotion.surfaceEnter),
              curve: TMotion.enterCurve,
              alignment: Alignment(items.length < 2 ? 0 : -1 + 2 * index / (items.length - 1), -1),
              child: FractionallySizedBox(
                widthFactor: 1 / items.length,
                child: Center(
                  heightFactor: 1,
                  child: Container(width: 36, height: 3, decoration: const BoxDecoration(color: TColors.primary, borderRadius: BorderRadius.vertical(bottom: Radius.circular(TRadius.sm)))),
                ),
              ),
            ),
            Row(
              children: List.generate(items.length, (i) {
                final it = items[i];
                final on = i == index;
                final fg = on ? TColors.primary : TColors.onSurfaceVariant;
                return Expanded(
                  child: Semantics(
                    selected: on,
                    button: true,
                    label: it.badge > 0 ? '${it.label}, ${it.badge} new' : it.label,
                    child: Pressable(
                      onTap: () => onTap(i),
                      scale: .92,
                      child: ExcludeSemantics(
                        child: SizedBox.expand(
                          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                            Stack(clipBehavior: Clip.none, children: [
                              Icon(on ? it.activeIcon : it.icon, size: TIcon.lg, color: fg),
                              if (it.badge > 0) Positioned(left: 13, top: -6, child: CountBadge(it.badge)),
                            ]),
                            const SizedBox(height: TSpace.xs),
                            Text(it.label, maxLines: 1, overflow: TextOverflow.fade, softWrap: false, style: (on ? TText.caption.strong : TText.caption).tint(fg)),
                          ]),
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Segmented control with a sliding terracotta thumb ("Active | Past",
/// "Menu | Reviews | About"). Keeps a 44px touch height.
class TSegmented extends StatelessWidget {
  const TSegmented({super.key, required this.labels, required this.index, required this.onChanged, this.badges, this.tonal = false, this.enabled});
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  final List<int>? badges;

  /// Quieter look for a second control under a primary one (meal slots under
  /// the page tabs): outlined track, peach thumb.
  final bool tonal;

  /// Per-segment availability; null means all are.
  final List<bool>? enabled;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 46,
      padding: const EdgeInsets.all(TSpace.xs),
      decoration: BoxDecoration(color: tonal ? TColors.surface : TColors.surfaceContainer, borderRadius: TRadius.pill, border: tonal ? Border.all(color: TColors.outlineVariant) : null),
      child: LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth / labels.length;
        return Stack(children: [
          AnimatedPositioned(
            duration: TMotion.surfaceEnter,
            curve: TMotion.enterCurve,
            left: w * index,
            top: 0,
            bottom: 0,
            width: w,
            child: Container(decoration: BoxDecoration(color: tonal ? TColors.secondaryContainer : TColors.primary, borderRadius: TRadius.pill)),
          ),
          Row(
            children: List.generate(labels.length, (i) {
              final on = i == index;
              final n = badges == null ? 0 : badges![i];
              final can = enabled == null || enabled![i];
              return Expanded(
                child: Semantics(
                  button: true,
                  selected: on,
                  enabled: can,
                  child: Pressable(
                    scale: 1,
                    focusRadius: TRadius.full,
                    onTap: can ? () => onChanged(i) : null,
                    child: Center(
                      child: AnimatedDefaultTextStyle(
                        duration: TMotion.stateChange,
                        style: TText.labelLg.tint(!can ? TColors.outlineVariant : !on ? TColors.onSurfaceVariant : tonal ? TColors.onSecondaryContainer : Colors.white),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Flexible(child: Text(labels[i], maxLines: 1, overflow: TextOverflow.ellipsis)),
                          if (n > 0) ...[
                            const SizedBox(width: TSpace.sm),
                            AnimatedContainer(
                              duration: TMotion.stateChange,
                              padding: const EdgeInsets.symmetric(horizontal: TSpace.sm, vertical: 1),
                              decoration: BoxDecoration(color: on ? Colors.white.withValues(alpha: .22) : TColors.secondaryContainer, borderRadius: TRadius.pill),
                              child: Text('$n', style: TText.caption.strong.tint(on ? Colors.white : TColors.primary)),
                            ),
                          ],
                        ]),
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ]);
      }),
    );
  }
}

/// Small step indicator "Step 1 of 2" bar used in onboarding/checkout.
class StepProgress extends StatelessWidget {
  const StepProgress({super.key, required this.step, required this.total, this.labels});
  final int step; // 1-based
  final int total;
  final List<String>? labels;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(
          children: List.generate(total, (i) => Expanded(
                child: AnimatedContainer(
                  duration: TMotion.surfaceEnter,
                  height: 4,
                  margin: EdgeInsets.only(right: i == total - 1 ? 0 : TSpace.xs),
                  decoration: BoxDecoration(color: i < step ? TColors.primary : TColors.surfaceHigh, borderRadius: TRadius.pill),
                ),
              )),
        ),
        if (labels != null) ...[
          const SizedBox(height: TSpace.sm),
          Row(children: List.generate(total, (i) => Expanded(child: Text(labels![i], style: TText.caption.medium.tint(i < step ? TColors.primary : TColors.outline))))),
        ],
      ]);
}

extension NavX on BuildContext {
  Future<T?> push<T>(Widget page) => Navigator.of(this).push<T>(MaterialPageRoute(builder: (_) => page));
  Future<T?> replace<T>(Widget page) => Navigator.of(this).pushReplacement<T, void>(MaterialPageRoute(builder: (_) => page));
  Future<T?> resetTo<T>(Widget page) => Navigator.of(this).pushAndRemoveUntil<T>(MaterialPageRoute(builder: (_) => page), (_) => false);
}
