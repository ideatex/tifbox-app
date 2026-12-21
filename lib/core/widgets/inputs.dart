import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../tokens.dart';
import 'feedback.dart';
import 'pressable.dart';

/// Labelled text field: label sits above the field (as on the website),
/// 12px radius, terracotta focus ring, inline error text.
class TTextField extends StatelessWidget {
  const TTextField({
    super.key,
    this.label,
    this.hint,
    this.controller,
    this.icon,
    this.keyboardType,
    this.obscure = false,
    this.suffix,
    this.prefixText,
    this.validator,
    this.onChanged,
    this.maxLines = 1,
    this.textInputAction,
    this.inputFormatters,
    this.autofillHints,
    this.initialValue,
    this.readOnly = false,
    this.onTap,
    this.enabled = true,
    this.helper,
    this.errorText,
    this.success = false,
    this.maxLength,
    this.autofocus = false,
    this.onSubmitted,
    this.textCapitalization = TextCapitalization.none,
  });

  /// Null for a field whose section title already names it.
  final String? label;
  final String? hint;
  final TextEditingController? controller;
  final IconData? icon;
  final TextInputType? keyboardType;
  final bool obscure;
  final Widget? suffix;
  final String? prefixText;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onChanged;
  final int maxLines;
  final TextInputAction? textInputAction;
  final List<TextInputFormatter>? inputFormatters;
  final Iterable<String>? autofillHints;
  final String? initialValue;
  final bool readOnly;
  final VoidCallback? onTap;
  final bool enabled;

  /// Hint under the field; [errorText] replaces it.
  final String? helper;
  final String? errorText;

  /// Green border and tick once the value is known to be right.
  final bool success;
  final int? maxLength;
  final bool autofocus;
  final ValueChanged<String>? onSubmitted;
  final TextCapitalization textCapitalization;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label != null) ...[
          Text(label!, style: TText.label),
          const SizedBox(height: TSpace.sm),
        ],
        TextFormField(
          enabled: enabled,
          maxLength: maxLength,
          autofocus: autofocus,
          onFieldSubmitted: onSubmitted,
          textCapitalization: textCapitalization,
          controller: controller,
          initialValue: initialValue,
          keyboardType: keyboardType,
          obscureText: obscure,
          validator: validator,
          onChanged: onChanged,
          maxLines: maxLines,
          readOnly: readOnly,
          onTap: onTap,
          textInputAction: textInputAction,
          inputFormatters: inputFormatters,
          autofillHints: autofillHints,
          style: TText.bodyLg.tint(enabled ? TColors.onSurface : TColors.onDisabled),
          cursorColor: TColors.primary,
          decoration: InputDecoration(
            hintText: hint,
            helperText: helper,
            errorText: errorText,
            enabledBorder: success ? OutlineInputBorder(borderRadius: BorderRadius.circular(TRadius.md), borderSide: const BorderSide(color: TColors.success, width: 1.4)) : null,
            // Prefix (e.g. +91) is always visible, not only on focus.
            prefixIcon: icon == null && prefixText == null
                ? null
                : Padding(
                    padding: const EdgeInsets.only(left: TSpace.md, right: TSpace.sm),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (icon != null) Icon(icon, size: TIcon.md),
                        if (icon != null && prefixText != null) const SizedBox(width: TSpace.md),
                        if (prefixText != null) Text(prefixText!, style: TText.titleMd),
                        if (prefixText != null) Container(width: 1, height: 20, margin: const EdgeInsets.only(left: TSpace.md), color: TColors.outlineVariant),
                      ],
                    ),
                  ),
            suffixIcon: suffix ?? (success ? const Icon(Icons.check_circle_rounded, size: TIcon.md, color: TColors.success) : null),
          ),
        ),
      ],
    );
  }
}

class PasswordField extends StatefulWidget {
  const PasswordField({super.key, this.label = 'Password', this.hint = 'Enter your password', this.controller, this.validator, this.icon = Icons.lock_rounded});
  final String label;
  final String hint;
  final TextEditingController? controller;
  final String? Function(String?)? validator;
  final IconData icon;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) => TTextField(
    label: widget.label,
    hint: widget.hint,
    controller: widget.controller,
    validator: widget.validator,
    icon: widget.icon,
    obscure: _hidden,
    autofillHints: const [AutofillHints.password],
    suffix: IconButton(
      tooltip: _hidden ? 'Show password' : 'Hide password',
      icon: Icon(_hidden ? Icons.visibility_rounded : Icons.visibility_off_rounded, size: TIcon.md),
      onPressed: () => setState(() => _hidden = !_hidden),
    ),
  );
}

/// Fake search field used as a button on Home (opens Search screen).
class SearchLauncher extends StatefulWidget {
  const SearchLauncher({super.key, required this.onTap, this.hint = 'Search kitchens, thalis, or dishes...', this.ideas = const [], this.heroTag});
  final VoidCallback onTap;
  final String hint;

  /// When set, the hint cycles through these ("Search for “Healthy Thali”")
  /// to teach what can be searched. Shows the first one under reduced motion.
  final List<String> ideas;

  /// Set on the Home bar only: it morphs into the Search screen's field.
  final Object? heroTag;

  @override
  State<SearchLauncher> createState() => _SearchLauncherState();
}

class _SearchLauncherState extends State<SearchLauncher> {
  int _i = 0;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    if (widget.ideas.length > 1) {
      _t = Timer.periodic(const Duration(seconds: 3), (_) {
        if (mounted && !TMotion.reduced(context) && TickerMode.valuesOf(context).enabled) setState(() => _i = (_i + 1) % widget.ideas.length);
      });
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hint = widget.ideas.isEmpty ? widget.hint : 'Search for “${widget.ideas[_i]}”';
    return Pressable(
      onTap: widget.onTap,
      scale: 0.985,
      semanticLabel: 'Search',
      child: ExcludeSemantics(
        child: HeroMode(
          enabled: widget.heroTag != null,
          // Shared with the Search screen's field: the bar "becomes" the input.
          child: Hero(
            tag: widget.heroTag ?? 'search-launcher',
            child: Material(
              type: MaterialType.transparency,
              child: Container(
                height: 50,
                padding: const EdgeInsets.symmetric(horizontal: TSpace.lg),
                decoration: BoxDecoration(color: TColors.surface, borderRadius: BorderRadius.circular(TRadius.md), border: Border.all(color: TColors.outlineVariant), boxShadow: TShadow.soft),
                child: Row(children: [
                  Expanded(
                    child: ClipRect(
                      child: AnimatedSwitcher(
                        duration: TMotion.of(context, TMotion.emphasis),
                        layoutBuilder: (c, p) => Stack(alignment: Alignment.centerLeft, children: [...p, ?c]),
                        transitionBuilder: (c, a) => SlideTransition(
                          position: Tween(begin: Offset(0, c.key == ValueKey(hint) ? 1 : -1), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: TMotion.enterCurve)),
                          child: FadeTransition(opacity: a, child: c),
                        ),
                        child: Text(hint, key: ValueKey(hint), style: TText.body.muted, maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                  ),
                  const SizedBox(width: TSpace.sm),
                  const Icon(Icons.search_rounded, size: TIcon.lg, color: TColors.primary),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Text with every case-insensitive occurrence of [query] emphasised in the
/// brand colour: search results show *why* they matched.
class HighlightText extends StatelessWidget {
  const HighlightText(this.text, {super.key, required this.query, required this.style, this.maxLines = 1});
  final String text;
  final String query;
  final TextStyle style;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final q = query.trim().toLowerCase();
    final spans = <TextSpan>[];
    if (q.isEmpty) {
      spans.add(TextSpan(text: text));
    } else {
      final lower = text.toLowerCase();
      var i = 0;
      while (true) {
        final j = lower.indexOf(q, i);
        if (j < 0) break;
        if (j > i) spans.add(TextSpan(text: text.substring(i, j)));
        spans.add(
          TextSpan(
            text: text.substring(j, j + q.length),
            style: style.strong.brand,
          ),
        );
        i = j + q.length;
      }
      if (i < text.length) spans.add(TextSpan(text: text.substring(i)));
    }
    return Text.rich(
      TextSpan(style: style, children: spans),
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      semanticsLabel: text,
    );
  }
}

/// Live search input (Search screen, location search).
class TSearchField extends StatelessWidget {
  const TSearchField({super.key, this.controller, this.hint = 'Search kitchens or meals', this.onChanged, this.autofocus = false, this.onSubmitted});
  final TextEditingController? controller;
  final String hint;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(color: TColors.surface, borderRadius: BorderRadius.circular(TRadius.md), boxShadow: TShadow.soft),
    child: TextField(
      controller: controller,
      autofocus: autofocus,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      textInputAction: TextInputAction.search,
      style: TText.bodyLg,
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: const Icon(Icons.search_rounded, color: TColors.primary),
        suffixIcon: controller == null
            ? null
            : ListenableBuilder(
                listenable: controller!,
                builder: (_, _) => controller!.text.isEmpty
                    ? const SizedBox.shrink()
                    : IconButton(
                        tooltip: 'Clear',
                        icon: const Icon(Icons.close_rounded, size: TIcon.md),
                        onPressed: () {
                          controller!.clear();
                          onChanged?.call('');
                        },
                      ),
              ),
      ),
    ),
  );
}

/// 6-box OTP input. Shakes and turns red when [error] is set.
class OtpInput extends StatefulWidget {
  const OtpInput({super.key, required this.onCompleted, this.length = 6, this.error, this.onChanged});
  final ValueChanged<String> onCompleted;
  final ValueChanged<String>? onChanged;
  final int length;
  final String? error;

  @override
  State<OtpInput> createState() => _OtpInputState();
}

class _OtpInputState extends State<OtpInput> {
  final _ctrl = TextEditingController();
  final _focus = FocusNode();
  final _shake = ShakeController();

  @override
  void didUpdateWidget(OtpInput old) {
    super.didUpdateWidget(old);
    if (widget.error != null && widget.error != old.error) {
      _shake.shake();
      HapticFeedback.heavyImpact();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasError = widget.error != null;
    return Column(
      children: [
        Shake(
          controller: _shake,
          child: Stack(
            children: [
              // Hidden real field keeps native paste + SMS autofill working.
              Opacity(
                opacity: 0,
                child: SizedBox(
                  height: 56,
                  child: TextField(
                    controller: _ctrl,
                    focusNode: _focus,
                    autofocus: true,
                    keyboardType: TextInputType.number,
                    autofillHints: const [AutofillHints.oneTimeCode],
                    maxLength: widget.length,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (v) {
                      setState(() {});
                      widget.onChanged?.call(v);
                      if (v.length == widget.length) widget.onCompleted(v);
                    },
                  ),
                ),
              ),
              GestureDetector(
                onTap: () => _focus.requestFocus(),
                child: ListenableBuilder(
                  listenable: _focus,
                  builder: (context, _) => Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: List.generate(widget.length, (i) {
                      final t = _ctrl.text;
                      final filled = i < t.length;
                      final active = _focus.hasFocus && i == t.length.clamp(0, widget.length - 1);
                      return AnimatedContainer(
                        duration: TMotion.stateChange,
                        width: 48,
                        height: 56,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: filled ? TColors.surface : TColors.surfaceContainer,
                          borderRadius: BorderRadius.circular(TRadius.md),
                          border: Border.all(
                            color: hasError
                                ? TColors.error
                                : active
                                ? TColors.primary
                                : filled
                                ? TColors.outlineVariant
                                : Colors.transparent,
                            width: active || hasError ? 1.6 : 1,
                          ),
                        ),
                        child: AnimatedSwitcher(
                          duration: TMotion.stateChange,
                          transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                          child: Text(filled ? t[i] : '', key: ValueKey('$i${filled ? t[i] : ''}'), style: TText.headline),
                        ),
                      );
                    }),
                  ),
                ),
              ),
            ],
          ),
        ),
        AnimatedSize(
          duration: TMotion.surfaceEnter,
          child: hasError
              ? Padding(
                  padding: const EdgeInsets.only(top: TSpace.sm),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.error_rounded, size: TIcon.sm, color: TColors.error),
                      const SizedBox(width: TSpace.xs),
                      Text(widget.error!, style: TText.bodySm.tint(TColors.error)),
                    ],
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

/// The one quantity control in the app. At zero it is an ADD button; the
/// first tap turns the same box into − n +, in place, so the thumb never has
/// to move. Terracotta on white with a hairline lift: readable on a photo
/// and in a list.
class QuantityStepper extends StatelessWidget {
  const QuantityStepper({super.key, required this.value, required this.onChanged, this.addLabel = 'ADD', this.min = 0, this.max = 9, this.compact = false, this.lifted = false, this.width});
  final int value;
  final ValueChanged<int> onChanged;
  final String addLabel;
  final int min;
  final int max;
  final bool compact;

  /// Overrides the box width where it only ever shows ADD (search results).
  final double? width;

  /// Adds a shadow, for use on top of a photo.
  final bool lifted;

  @override
  Widget build(BuildContext context) {
    final h = compact ? 36.0 : 40.0;
    final w = width ?? (compact ? 92.0 : 112.0);
    final adding = value <= 0 && min == 0;
    return SizedBox(
      width: w,
      height: h,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: TColors.surface,
          borderRadius: BorderRadius.circular(TRadius.sm),
          border: Border.all(color: adding ? TColors.outlineVariant : TColors.primary, width: 1.2),
          boxShadow: lifted ? TShadow.lifted : null,
        ),
        child: AnimatedSwitcher(
          duration: TMotion.of(context, TMotion.surfaceEnter),
          switchInCurve: TMotion.enterCurve,
          transitionBuilder: (c, a) => FadeTransition(opacity: a, child: ScaleTransition(scale: Tween(begin: 0.85, end: 1.0).animate(a), child: c)),
          child: adding
              ? Pressable(
                  key: const ValueKey('add'),
                  onTap: () => onChanged(1),
                  semanticLabel: 'Add to cart',
                  child: ExcludeSemantics(
                    child: SizedBox.expand(
                      child: Center(child: FittedBox(child: Text(addLabel, style: TText.labelLg.strong.brand))),
                    ),
                  ),
                )
              : Row(key: const ValueKey('stepper'), children: [
                  _StepBtn(icon: Icons.remove_rounded, label: 'Decrease', onTap: value > min ? () => onChanged(value - 1) : null),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: TMotion.of(context, TMotion.stateChange),
                      transitionBuilder: (c, a) => SlideTransition(
                        position: Tween(begin: const Offset(0, .4), end: Offset.zero).animate(a),
                        child: FadeTransition(opacity: a, child: c),
                      ),
                      child: FittedBox(key: ValueKey(value), child: Text('$value', textAlign: TextAlign.center, style: TText.labelLg.strong.tint(TColors.primary))),
                    ),
                  ),
                  _StepBtn(icon: Icons.add_rounded, label: 'Increase', onTap: value < max ? () => onChanged(value + 1) : null),
                ]),
        ),
      ),
    );
  }
}

class _StepBtn extends StatelessWidget {
  const _StepBtn({required this.icon, required this.onTap, required this.label});
  final IconData icon;
  final VoidCallback? onTap;
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        enabled: onTap != null,
        label: label,
        child: Pressable(
          onTap: onTap,
          scale: .85,
          focusRadius: TRadius.sm,
          child: SizedBox(width: 34, height: double.infinity, child: Icon(icon, size: TIcon.md, color: onTap == null ? TColors.outlineVariant : TColors.primary)),
        ),
      );
}
