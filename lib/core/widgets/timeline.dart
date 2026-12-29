import 'package:flutter/material.dart';

import '../icons.dart';
import '../tokens.dart';
import 'feedback.dart';

enum TStepState { done, current, pending }

class TimelineStep {
  const TimelineStep({required this.title, required this.state, this.time, this.subtitle, this.icon});
  final String title;
  final TStepState state;
  final String? time;
  final String? subtitle;
  final IconData? icon;
}

/// Vertical status timeline (order tracking). Done steps are green checks
/// joined by a solid line, the current step pulses in coral, pending
/// steps are hollow with a dashed connector. Timestamps use the mono font.
class TrackingTimeline extends StatelessWidget {
  const TrackingTimeline({super.key, required this.steps});
  final List<TimelineStep> steps;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: List.generate(steps.length, (i) {
        final s = steps[i];
        final last = i == steps.length - 1;
        final nextDone = !last && steps[i + 1].state != TStepState.pending;
        return TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: Duration(milliseconds: 260 + i * 60),
          curve: TMotion.enterCurve,
          builder: (context, v, child) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 8 * (1 - v)), child: child)),
          child: Semantics(
            label: '${s.title}, ${s.state == TStepState.done ? 'completed' : s.state == TStepState.current ? 'in progress' : 'pending'}${s.time != null ? ', ${s.time}' : ''}',
            excludeSemantics: true,
            child: IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SizedBox(
                  width: 32,
                  child: Column(children: [
                    _Node(s),
                    if (!last)
                      Expanded(
                        child: Container(
                          width: 2,
                          margin: const EdgeInsets.symmetric(vertical: TSpace.xxs),
                          decoration: BoxDecoration(
                            color: nextDone ? TColors.success : TColors.outlineVariant,
                            borderRadius: TRadius.pill,
                          ),
                        ),
                      ),
                  ]),
                ),
                const SizedBox(width: TSpace.md),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(bottom: last ? 0 : TSpace.lg, top: TSpace.xs),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(s.title,
                              style: TText.titleSm.copyWith(
                                color: s.state == TStepState.pending ? TColors.outline : s.state == TStepState.current ? TColors.primary : TColors.onSurface,
                              )),
                          if (s.subtitle != null) ...[const SizedBox(height: TSpace.xxs), Text(s.subtitle!, style: TText.bodySm.muted)],
                        ]),
                      ),
                      if (s.time != null)
                        Text(s.time!, style: TText.mono.copyWith(color: s.state == TStepState.current ? TColors.primary : TColors.onSurfaceVariant)),
                    ]),
                  ),
                ),
              ]),
            ),
          ),
        );
      }),
    );
  }
}

class _Node extends StatelessWidget {
  const _Node(this.s);
  final TimelineStep s;

  @override
  Widget build(BuildContext context) {
    switch (s.state) {
      case TStepState.done:
        return Container(
          width: 26,
          height: 26,
          decoration: const BoxDecoration(color: TColors.success, shape: BoxShape.circle),
          child: const Icon(TIcons.check, size: TIcon.sm, color: Colors.white),
        );
      case TStepState.current:
        return SizedBox(
          width: 30,
          height: 30,
          child: Stack(alignment: Alignment.center, children: [
            const PulseDot(color: TColors.primary, size: 14),
            Container(
              width: 28,
              height: 28,
              decoration: const BoxDecoration(color: TColors.primary, shape: BoxShape.circle),
              child: Icon(s.icon ?? TIcons.more, size: TIcon.sm, color: Colors.white),
            ),
          ]),
        );
      case TStepState.pending:
        return Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(color: TColors.surface, shape: BoxShape.circle, border: Border.all(color: TColors.outlineVariant, width: 2)),
        );
    }
  }
}

/// Compact segmented progress (8 segments) for order cards.
class SegmentProgress extends StatelessWidget {
  const SegmentProgress({super.key, required this.done, required this.total, this.color = TColors.success, this.track = TColors.surfaceHigh});
  final int done;
  final int total;
  final Color color;
  final Color track;

  @override
  Widget build(BuildContext context) => Semantics(
        label: '$done of $total steps complete',
        child: Row(
          children: List.generate(total, (i) => Expanded(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: i < done ? 1 : 0),
                  duration: Duration(milliseconds: 300 + i * 50),
                  builder: (context, v, _) => Container(
                    height: 5,
                    margin: EdgeInsets.only(right: i == total - 1 ? 0 : TSpace.xxs),
                    decoration: BoxDecoration(color: Color.lerp(track, color, v), borderRadius: TRadius.pill),
                  ),
                ),
              )),
        ),
      );
}
