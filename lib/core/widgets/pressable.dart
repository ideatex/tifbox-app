import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../tokens.dart';

/// Micro-interaction: "Button press". Scales the child to [scale] while the
/// finger is down (120ms, state-change token), fires a light haptic on tap.
/// Use for every tappable card, tile and custom button.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.onTap, this.onLongPress, this.scale = 0.97, this.haptic = true, this.semanticLabel, this.focusRadius = TRadius.md});

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;
  final bool haptic;
  final String? semanticLabel;

  /// Corner radius of the focus ring; match the child's shape.
  final double focusRadius;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;
  bool _focused = false;

  void _set(bool v) {
    if (widget.onTap == null && widget.onLongPress == null) return;
    if (_down != v) setState(() => _down = v);
  }

  void _tap() {
    if (widget.haptic) HapticFeedback.selectionClick();
    widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null || widget.onLongPress != null;
    return Semantics(
      button: enabled,
      label: widget.semanticLabel,
      // Keyboard, D-pad and switch access: focusable, ring when focused,
      // Enter/Space activates.
      child: Actions(
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => _tap())},
        child: Focus(
          canRequestFocus: widget.onTap != null,
          onFocusChange: (v) => setState(() => _focused = v && FocusManager.instance.highlightMode == FocusHighlightMode.traditional),
          child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _set(true),
        onTapUp: (_) => _set(false),
        onTapCancel: () => _set(false),
        onLongPress: widget.onLongPress,
        onTap: widget.onTap == null
            ? null
            : _tap,
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: _focused ? BoxDecoration(borderRadius: BorderRadius.circular(widget.focusRadius), border: Border.all(color: TColors.focus, width: 2)) : const BoxDecoration(),
          child: AnimatedScale(
          scale: _down && !TMotion.reduced(context) ? widget.scale : 1,
          duration: TMotion.stateChange,
          curve: TMotion.stateCurve,
          child: AnimatedOpacity(
            opacity: _down ? 0.92 : 1,
            duration: TMotion.stateChange,
            child: widget.child,
          ),
        ),
        ),
      ),
        ),
      ),
    );
  }
}
