import 'package:flutter/material.dart';

import '../icons.dart';
import '../tokens.dart';
import 'buttons.dart';
import 'layout.dart';
import 'pressable.dart';

/// Opens a step: what to do, and why.
class StepHeader extends StatelessWidget {
  const StepHeader({super.key, required this.icon, required this.title, required this.subtitle});
  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: TSpace.lg),
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          IconWell(icon, size: 46),
          const SizedBox(width: TSpace.lg),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Semantics(header: true, child: Text(title, style: TText.headlineLg)),
              const SizedBox(height: TSpace.xxs),
              Text(subtitle, style: TText.body.muted),
            ]),
          ),
        ]),
      );
}

/// Fixed bottom bar of a step: square back button and one wide action, under
/// one line that says what is chosen or still missing. The line always takes
/// the same height, so the page above it is never resized.
class StepBar extends StatelessWidget {
  const StepBar({super.key, required this.label, required this.onNext, this.onBack, this.loading = false, this.trailingText, required this.top});
  final String label;
  final VoidCallback? onNext;
  final VoidCallback? onBack;
  final bool loading;
  final String? trailingText;
  final Widget top;

  @override
  Widget build(BuildContext context) => StickyBar(
        top: SizedBox(height: MediaQuery.textScalerOf(context).scale(22), child: Align(alignment: Alignment.centerLeft, child: top)),
        child: Row(children: [
          if (onBack != null) ...[
            Pressable(
              onTap: loading ? null : onBack,
              semanticLabel: 'Previous step',
              child: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(color: TColors.surface, borderRadius: BorderRadius.circular(TRadius.md), border: Border.all(color: TColors.outlineVariant)),
                child: const Icon(TIcons.back, size: TIcon.md, color: TColors.onSurface),
              ),
            ),
            const SizedBox(width: TSpace.md),
          ],
          Expanded(child: TButton(label, loading: loading, trailingText: trailingText, trailingIcon: trailingText == null ? TIcons.chevronRight : null, onPressed: onNext)),
        ]),
      );
}
