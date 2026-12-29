import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../icons.dart';
import '../tokens.dart';
import 'buttons.dart';
import 'pressable.dart';

/// Labelled text field: label sits above the field (as on the website),
/// soft corners, coral focus ring, inline error text.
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
            suffixIcon: suffix ?? (success ? const Icon(TIcons.checkCircle, size: TIcon.md, color: TColors.success) : null),
          ),
        ),
      ],
    );
  }
}

class PasswordField extends StatefulWidget {
  const PasswordField({super.key, this.label = 'Password', this.hint = 'Enter your password', this.controller, this.validator, this.icon = TIcons.lock});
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
      icon: Icon(_hidden ? TIcons.eye : TIcons.eyeOff, size: TIcon.md),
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
                height: 54,
                padding: const EdgeInsets.symmetric(horizontal: TSpace.lg),
                decoration: BoxDecoration(color: TColors.surface, borderRadius: BorderRadius.circular(TRadius.md), border: Border.all(color: TColors.hairline)),
                child: Row(children: [
                  const Icon(TIcons.search, size: TIcon.md, color: TColors.primary),
                  const SizedBox(width: TSpace.md),
                  Expanded(
                    child: ClipRect(
                      child: AnimatedSwitcher(
                        duration: TMotion.of(context, TMotion.emphasis),
                        layoutBuilder: (c, p) => Stack(alignment: Alignment.centerLeft, children: [...p, ?c]),
                        child: Text(hint, key: ValueKey(hint), style: TText.body.muted, maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                  ),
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
  const TSearchField({super.key, this.controller, this.hint = 'Kitchens or meals', this.onChanged, this.autofocus = false, this.onSubmitted});
  final TextEditingController? controller;
  final String hint;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(color: TColors.surface, borderRadius: BorderRadius.circular(TRadius.md)),
    child: TextField(
      controller: controller,
      autofocus: autofocus,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      textInputAction: TextInputAction.search,
      style: TText.bodyLg,
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: const Icon(TIcons.search, color: TColors.primary),
        suffixIcon: controller == null
            ? null
            : ListenableBuilder(
                listenable: controller!,
                builder: (_, _) => controller!.text.isEmpty
                    ? const SizedBox.shrink()
                    : IconButton(
                        tooltip: 'Clear',
                        icon: const Icon(TIcons.close, size: TIcon.md),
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

/// 6-box OTP input. Turns red with a buzz when [error] is set.
class OtpInput extends StatefulWidget {
  const OtpInput({super.key, required this.onCompleted, this.length = 6, this.error, this.onChanged, this.demoCode});

  /// Demo builds only: shows this code with a button that fills it in.
  final String? demoCode;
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

  void _changed(String v) {
    setState(() {});
    widget.onChanged?.call(v);
    if (v.length == widget.length) widget.onCompleted(v);
  }

  void _fill(String code) {
    _ctrl.value = TextEditingValue(text: code, selection: TextSelection.collapsed(offset: code.length));
    _changed(code);
  }

  @override
  void didUpdateWidget(OtpInput old) {
    super.didUpdateWidget(old);
    if (widget.error != null && widget.error != old.error) {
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
        Stack(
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
                    onChanged: _changed,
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
                        width: 46,
                        height: 58,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: filled ? TColors.primaryTint : TColors.surface,
                          borderRadius: BorderRadius.circular(TRadius.md),
                          border: Border.all(
                            color: hasError
                                ? TColors.error
                                : active
                                ? TColors.primary
                                : filled
                                ? TColors.primary
                                : TColors.hairline,
                            width: active || hasError ? 1.6 : 1,
                          ),
                        ),
                        child: AnimatedSwitcher(
                          duration: TMotion.stateChange,
                          child: Text(filled ? t[i] : '', key: ValueKey('$i${filled ? t[i] : ''}'), style: TText.headline),
                        ),
                      );
                    }),
                  ),
                ),
              ),
            ],
          ),
        // Two lines are kept free for the message, so it never moves the page.
        Container(
          height: TSpace.sm + MediaQuery.textScalerOf(context).scale(36),
          padding: const EdgeInsets.only(top: TSpace.sm),
          alignment: Alignment.topCenter,
          child: !hasError
              ? null
              : Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Icon(TIcons.alert, size: TIcon.sm, color: TColors.error),
                  const SizedBox(width: TSpace.xs),
                  Flexible(child: Semantics(liveRegion: true, child: Text(widget.error!, style: TText.bodySm.tint(TColors.error), maxLines: 2, overflow: TextOverflow.ellipsis))),
                ]),
        ),
        if (widget.demoCode case final code?)
          Container(
            margin: const EdgeInsets.only(top: TSpace.lg),
            padding: const EdgeInsets.fromLTRB(TSpace.lg, TSpace.xs, TSpace.sm, TSpace.xs),
            decoration: BoxDecoration(gradient: TColors.tipGradient, borderRadius: BorderRadius.circular(TRadius.md)),
            child: Row(children: [
              Expanded(child: Text('Demo OTP: $code', style: TText.titleSm)),
              TButton.text('Fill in', onPressed: () => _fill(code)),
            ]),
          ),
      ],
    );
  }
}
