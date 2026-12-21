import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../tokens.dart';

/// Slide-to-confirm for irreversible partner actions (pickup, COD collected).
/// Prevents accidental taps while riding. Snaps back if released early.
/// Accessibility: double-tap (semantic tap) also confirms.
class SlideToConfirm extends StatefulWidget {
  const SlideToConfirm({super.key, required this.label, required this.onConfirmed, this.color = TColors.primary, this.icon = Icons.arrow_forward_rounded, this.enabled = true});
  final String label;
  final VoidCallback onConfirmed;
  final Color color;
  final IconData icon;
  final bool enabled;

  @override
  State<SlideToConfirm> createState() => _SlideToConfirmState();
}

class _SlideToConfirmState extends State<SlideToConfirm> with SingleTickerProviderStateMixin {
  double _x = 0;
  bool _done = false;
  late final _snap = AnimationController(vsync: this, duration: TMotion.surfaceEnter);
  double _from = 0;

  @override
  void initState() {
    super.initState();
    _snap.addListener(() => setState(() => _x = _from * (1 - TMotion.enterCurve.transform(_snap.value))));
  }

  @override
  void dispose() {
    _snap.dispose();
    super.dispose();
  }

  void _confirm() {
    if (_done) return;
    HapticFeedback.heavyImpact();
    setState(() => _done = true);
    Future.delayed(TMotion.surfaceEnter, () {
      widget.onConfirmed();
      if (mounted) {
        setState(() {
          _done = false;
          _x = 0;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    const h = 60.0;
    const knob = 52.0;
    return Semantics(
      button: true,
      enabled: widget.enabled,
      label: widget.label,
      onTap: widget.enabled ? _confirm : null,
      child: Opacity(
        opacity: widget.enabled ? 1 : .45,
        child: LayoutBuilder(builder: (context, c) {
          final max = c.maxWidth - knob - 8;
          final p = max <= 0 ? 0.0 : (_x / max).clamp(0.0, 1.0);
          return Container(
            height: h,
            decoration: BoxDecoration(color: Color.lerp(widget.color.withValues(alpha: .14), widget.color, p), borderRadius: TRadius.pill),
            child: Stack(alignment: Alignment.centerLeft, children: [
              // Clear of the knob at rest, so the first word is never covered.
              Positioned.fill(
                left: h,
                right: TSpace.md,
                child: Center(
                child: Opacity(
                  opacity: (1 - p * 1.6).clamp(0, 1),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(widget.label, style: TText.labelLg.tint(widget.color)))),
                    const SizedBox(width: TSpace.sm),
                    Icon(Icons.keyboard_double_arrow_right_rounded, color: widget.color.withValues(alpha: .6)),
                  ]),
                ),
              )),
              Positioned(
                left: 4 + (_done ? max : _x),
                child: GestureDetector(
                  onHorizontalDragUpdate: !widget.enabled || _done ? null : (d) => setState(() => _x = (_x + d.delta.dx).clamp(0, max)),
                  onHorizontalDragEnd: !widget.enabled || _done
                      ? null
                      : (_) {
                          if (_x > max * .85) {
                            _confirm();
                          } else {
                            _from = _x;
                            _snap.forward(from: 0);
                          }
                        },
                  child: AnimatedContainer(
                    duration: TMotion.stateChange,
                    width: knob,
                    height: knob,
                    decoration: BoxDecoration(color: _done ? Colors.white : widget.color, shape: BoxShape.circle),
                    child: Icon(_done ? Icons.check_rounded : widget.icon, color: _done ? widget.color : Colors.white),
                  ),
                ),
              ),
            ]),
          );
        }),
      ),
    );
  }
}
