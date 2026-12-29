import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../errors.dart';
import '../../data/models.dart' show ImageRef;
import '../icons.dart';
import '../tokens.dart';
import 'buttons.dart';
import 'layout.dart';
import 'media.dart';

// ============================================================ Skeleton

/// Micro-interaction: "Skeleton". A warm shimmer sweeps across every
/// [SkeletonBox] inside it (one animation per screen, not per box).
class Shimmer extends StatefulWidget {
  const Shimmer({super.key, required this.child});
  final Widget child;

  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: TMotion.shimmer);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Respect "Remove animations": hold still instead of looping.
    if (TMotion.reduced(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }


  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (TMotion.reduced(context)) return Semantics(label: 'Loading', liveRegion: true, child: ExcludeSemantics(child: widget.child));
    return Semantics(
      label: 'Loading',
      liveRegion: true,
      child: ExcludeSemantics(
        child: AnimatedBuilder(
          animation: _c,
          child: widget.child,
          builder: (context, child) => ShaderMask(
            blendMode: BlendMode.srcATop,
            shaderCallback: (r) {
              final dx = (_c.value * 2.4 - 1.2) * r.width;
              return LinearGradient(
                colors: const [TColors.surfaceContainer, TColors.shimmer, TColors.surfaceContainer],
                stops: const [0.35, 0.5, 0.65],
                transform: _Slide(dx),
              ).createShader(r);
            },
            child: child,
          ),
        ),
      ),
    );
  }
}

class _Slide extends GradientTransform {
  const _Slide(this.dx);
  final double dx;
  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) => Matrix4.translationValues(dx, 0, 0);
}

class SkeletonBox extends StatelessWidget {
  const SkeletonBox({super.key, this.width, this.height = 14, this.radius = TRadius.sm, this.circle = false});
  final double? width;
  final double? height;
  final double radius;
  final bool circle;

  @override
  Widget build(BuildContext context) => Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: TColors.surfaceContainer,
          shape: circle ? BoxShape.circle : BoxShape.rectangle,
          borderRadius: circle ? null : BorderRadius.circular(radius),
        ),
      );
}

/// The one waiting spinner, for the few places with nothing to outline yet.
class TSpinner extends StatelessWidget {
  const TSpinner({super.key, this.size = TIcon.lg, this.color = TColors.primary});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox(width: size, height: size, child: CircularProgressIndicator(strokeWidth: 2.4, color: color, semanticsLabel: 'Loading'));
}

/// Single shimmering box (image placeholders).
class Skeleton extends StatelessWidget {
  const Skeleton({super.key, this.width, this.height, this.radius = TRadius.md});
  final double? width;
  final double? height;
  final double radius;

  @override
  Widget build(BuildContext context) => Shimmer(child: SkeletonBox(width: width, height: height, radius: radius));
}

/// Skeleton matching the kitchen card silhouette.
class KitchenCardSkeleton extends StatelessWidget {
  const KitchenCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(color: TColors.surface, borderRadius: TRadius.card, boxShadow: TShadow.soft),
        clipBehavior: Clip.antiAlias,
        child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SkeletonBox(height: 196, radius: 0, width: double.infinity),
          Padding(
            padding: EdgeInsets.all(TSpace.md),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [SkeletonBox(width: 180, height: 18), Spacer(), SkeletonBox(width: 44, height: 24)]),
              SizedBox(height: TSpace.sm),
              SkeletonBox(width: 220, height: 12),
              SizedBox(height: TSpace.md),
              Row(children: [
                SkeletonBox(width: 70, height: 22, radius: 99),
                SizedBox(width: TSpace.sm),
                SkeletonBox(width: 56, height: 22, radius: 99),
                Spacer(),
                SkeletonBox(width: 90, height: 36, radius: 12),
              ]),
            ]),
          ),
        ]),
      );
}

/// Generic list skeleton: icon well + two text lines per row, inside cards.
class ListSkeleton extends StatelessWidget {
  const ListSkeleton({super.key, this.rows = 4, this.height = 84, this.padding = const EdgeInsets.all(TSpace.page)});
  final int rows;
  final double height;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Shimmer(
        child: ListView.separated(
          physics: const NeverScrollableScrollPhysics(),
          padding: padding,
          itemCount: rows,
          separatorBuilder: (_, _) => const SizedBox(height: TSpace.md),
          itemBuilder: (_, i) => Container(
            height: height,
            padding: const EdgeInsets.all(TSpace.md),
            decoration: BoxDecoration(color: TColors.surface, borderRadius: TRadius.card),
            child: Row(children: [
              const SkeletonBox(width: 48, height: 48, radius: TRadius.md),
              const SizedBox(width: TSpace.md),
              Expanded(
                child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SkeletonBox(width: 120 + (i % 3) * 40, height: 14),
                  const SizedBox(height: TSpace.sm),
                  const SkeletonBox(width: 180, height: 10),
                ]),
              ),
            ]),
          ),
        ),
      );
}

// ============================================================ Empty / Error

/// Colour family of an [EmptyState] illustration.
enum StateTone { brand, error, success }

/// Empty state: layered illustration, title, message, a primary action and
/// an optional quieter second action ("Go to Home", "Browse kitchens").
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.secondaryLabel,
    this.onSecondary,
    this.compact = false,
    this.tone = StateTone.brand,
  });
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;
  final bool compact;
  final StateTone tone;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: TSpace.page, vertical: compact ? TSpace.xl : 48),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: TMotion.of(context, TMotion.surfaceEnter),
          curve: TMotion.stateCurve,
          builder: (context, v, child) => Opacity(opacity: v, child: child),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ExcludeSemantics(child: tone == StateTone.brand ? _PlateArt(icon: icon, size: compact ? 104 : 148) : _StateArt(icon: icon, tone: tone, size: compact ? 96 : 132)),
            const SizedBox(height: TSpace.lg),
            Text(title, style: TText.headline, textAlign: TextAlign.center),
            const SizedBox(height: TSpace.xs + 2),
            Text(message, style: TText.body.muted, textAlign: TextAlign.center),
            if (actionLabel != null) ...[
              const SizedBox(height: TSpace.lg + 4),
              TButton(actionLabel!, onPressed: onAction, expand: false, size: TButtonSize.md),
            ],
            if (secondaryLabel != null) ...[
              const SizedBox(height: TSpace.xs),
              TButton.text(secondaryLabel!, onPressed: onSecondary),
            ],
          ]),
        ),
      ),
    );
  }
}

/// Illustration for "nothing here yet": a full plate, with the screen's icon
/// on a coral badge.
class _PlateArt extends StatelessWidget {
  const _PlateArt({required this.icon, required this.size});
  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size * 1.1,
        height: size,
        child: Stack(children: [
          Positioned(
            left: size * .05,
            child: Container(
              padding: const EdgeInsets.all(TSpace.xs + 2),
              decoration: BoxDecoration(color: TColors.surface, shape: BoxShape.circle, border: Border.all(color: TColors.hairline)),
              child: FoodImage(ImageRef.asset(FoodImage.asset('papad_thali')), width: size - 14, height: size - 14, circle: true),
            ),
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: size * .36,
              height: size * .36,
              decoration: BoxDecoration(color: TColors.primary, shape: BoxShape.circle, border: Border.all(color: TColors.canvas, width: 4)),
              child: Icon(icon, size: TIcon.md, color: TColors.onPrimary),
            ),
          ),
        ]),
      );
}

/// Illustration for empty / error states: a tinted halo, a white disc with
/// the icon, and three small brand "crumbs" so it reads as artwork rather
/// than a lone icon. Pure shapes: no image assets, crisp at any density.
class _StateArt extends StatelessWidget {
  const _StateArt({required this.icon, required this.tone, required this.size});
  final IconData icon;
  final StateTone tone;
  final double size;

  @override
  Widget build(BuildContext context) {
    final (halo, ink) = switch (tone) {
      StateTone.brand => (TColors.secondaryContainer, TColors.primary),
      StateTone.error => (TColors.errorContainer, TColors.error),
      StateTone.success => (TColors.successContainer, TColors.success),
    };
    Widget dot(double d, Color c) => Container(width: d, height: d, decoration: BoxDecoration(color: c, shape: BoxShape.circle));
    return SizedBox(
      width: size * 1.3,
      height: size,
      child: Stack(alignment: Alignment.center, children: [
        Container(width: size, height: size, decoration: BoxDecoration(color: halo, shape: BoxShape.circle)),
        Container(
          width: size * .66,
          height: size * .66,
          decoration: BoxDecoration(color: TColors.surface, shape: BoxShape.circle, boxShadow: TShadow.soft),
          child: Icon(icon, size: size * .3, color: ink),
        ),
        Positioned(left: size * .04, top: size * .18, child: dot(size * .09, ink.withValues(alpha: .85))),
        Positioned(right: size * .06, top: size * .08, child: dot(size * .06, TColors.primaryContainer.withValues(alpha: .8))),
        Positioned(right: size * .02, bottom: size * .2, child: dot(size * .11, halo)),
      ]),
    );
  }
}

/// Error state that explains *what* failed. Pass the caught error: offline,
/// timeout and server failures each get their own art and wording.
class ErrorState extends StatelessWidget {
  const ErrorState({super.key, this.message, this.error, required this.onRetry, this.title, this.compact = false, this.icon, this.secondaryLabel, this.onSecondary});

  /// Overrides the wording derived from [error].
  final String? title;
  final String? message;

  /// The caught error. [ApiException.kind] selects the variant; anything
  /// else is treated as a server failure (never shown raw to the customer).
  final Object? error;
  final VoidCallback onRetry;
  final bool compact;
  final IconData? icon;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  @override
  Widget build(BuildContext context) {
    final kind = error is ApiException ? (error as ApiException).kind : (error == null ? null : ApiFailure.server);
    final (IconData i, String t, String m) = switch (kind) {
      ApiFailure.offline => (TIcons.wifiOff, "You're offline", 'Check your mobile data or Wi-Fi. Your choices are saved, so pick up where you left off.'),
      ApiFailure.timeout => (TIcons.hourglass, 'This is taking too long', 'The network seems slow right now. Give it another go.'),
      ApiFailure.server => (TIcons.cloudOff, "Our kitchen's server hiccuped", "It's not you, it's us. Please try again in a moment."),
      ApiFailure.rejected => (TIcons.info, "That didn't go through", '$error'),
      null => (TIcons.alert, 'Something went wrong', 'Please try again.'),
    };
    return EmptyState(
      icon: icon ?? i,
      tone: StateTone.error,
      title: title ?? t,
      message: message ?? m,
      actionLabel: 'Try again',
      onAction: onRetry,
      secondaryLabel: secondaryLabel,
      onSecondary: onSecondary,
      compact: compact,
    );
  }
}

/// Loads [load] and renders skeleton → data / empty / error, with
/// pull-to-refresh on the data state. Every data-driven screen uses this.
///
/// When [cached] already has an answer it is on screen from the first frame
/// and [load] only brings it up to date: placeholders are for data the app has
/// never seen. Loaded content is never replaced by a failed refresh, unless
/// the server refused it.
class AsyncView<T> extends StatefulWidget {
  const AsyncView({
    super.key,
    required this.load,
    required this.builder,
    this.cached,
    this.onRefresh,
    this.skeleton,
    this.isEmpty,
    this.empty,
    this.refreshable = true,
    this.errorCompact = false,
  });

  final Future<T> Function() load;

  /// What is known already, or null.
  final T? Function()? cached;

  /// Runs before a pull to refresh: forget what was kept, so it is asked anew.
  final VoidCallback? onRefresh;
  final Widget Function(BuildContext context, T data, Future<void> Function() refresh) builder;
  final Widget? skeleton;
  final bool Function(T data)? isEmpty;
  final Widget? empty;
  final bool refreshable;
  final bool errorCompact;

  @override
  State<AsyncView<T>> createState() => AsyncViewState<T>();
}

class AsyncViewState<T> extends State<AsyncView<T>> {
  late T? _data = widget.cached?.call();
  Object? _error;
  late bool _loading = _data == null;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  /// Starts over with placeholders ("Try again").
  Future<void> reload() {
    setState(() {
      _loading = true;
      _error = null;
    });
    return _load();
  }

  Future<void> _load({bool asked = false}) async {
    try {
      final d = await widget.load();
      if (!mounted) return;
      setState(() {
        _data = d;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      final refused = e is ApiException && e.kind == ApiFailure.rejected;
      if (_data != null && !refused) {
        if (asked) showTSnack(context, e is ApiException ? e.message : 'Something went wrong. Please try again.', tone: SnackTone.error);
        return;
      }
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  Future<void> _refresh() {
    HapticFeedback.mediumImpact();
    widget.onRefresh?.call();
    return _load(asked: true);
  }

  @override
  Widget build(BuildContext context) {
    final Widget child;
    if (_loading) {
      child = KeyedSubtree(key: const ValueKey('loading'), child: widget.skeleton ?? const ListSkeleton());
    } else if (_error != null) {
      child = KeyedSubtree(
        key: const ValueKey('error'),
        child: widget.refreshable
            ? RefreshIndicator(
                onRefresh: _refresh,
                child: LayoutBuilder(
                  builder: (context, c) => SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: c.maxHeight),
                      child: ErrorState(error: _error, onRetry: reload, compact: widget.errorCompact),
                    ),
                  ),
                ),
              )
            : ErrorState(error: _error, onRetry: reload, compact: widget.errorCompact),
      );
    } else if (widget.isEmpty?.call(_data as T) ?? false) {
      child = KeyedSubtree(
        key: const ValueKey('empty'),
        child: widget.refreshable
            ? RefreshIndicator(
                onRefresh: _refresh,
                child: LayoutBuilder(
                  builder: (context, c) => SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    child: ConstrainedBox(constraints: BoxConstraints(minHeight: c.maxHeight), child: widget.empty ?? const SizedBox()),
                  ),
                ),
              )
            : widget.empty ?? const SizedBox(),
      );
    } else {
      final body = widget.builder(context, _data as T, _refresh);
      child = KeyedSubtree(
        key: const ValueKey('data'),
        child: widget.refreshable ? RefreshIndicator(onRefresh: _refresh, color: TColors.primary, child: body) : body,
      );
    }
    return AnimatedSwitcher(duration: TMotion.of(context, TMotion.surfaceExit), child: child);
  }
}

// ============================================================ Snackbars

enum SnackTone { info, success, error }

/// Snackbar: dark floating bar with a tone icon and optional action.
void showTSnack(BuildContext context, String message, {SnackTone tone = SnackTone.info, String? action, VoidCallback? onAction}) {
  final icon = switch (tone) {
    SnackTone.info => TIcons.info,
    SnackTone.success => TIcons.checkCircle,
    SnackTone.error => TIcons.alert,
  };
  final color = switch (tone) {
    SnackTone.info => TColors.inversePrimary,
    SnackTone.success => TColors.inverseSuccess,
    SnackTone.error => TColors.inverseError,
  };
  if (tone == SnackTone.error) HapticFeedback.heavyImpact();
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Row(children: [Icon(icon, color: color, size: TIcon.md), const SizedBox(width: TSpace.md), Expanded(child: Text(message))]),
      action: action == null ? null : SnackBarAction(label: action, onPressed: onAction ?? () {}),
      duration: const Duration(seconds: 3),
    ));
}

// ============================================================ Sheets & dialogs

/// Bottom sheet with drag handle, title row and safe-area padding.
Future<T?> showTSheet<T>(BuildContext context, {required String title, required Widget Function(BuildContext) builder, String? subtitle, bool scrollable = false}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => Padding(
      // Above the keyboard when it is up, above the gesture bar when not.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom + MediaQuery.paddingOf(ctx).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .88),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Center(
            child: Container(
              width: 44,
              height: 5,
              margin: const EdgeInsets.only(top: TSpace.md, bottom: TSpace.xs),
              decoration: BoxDecoration(color: TColors.outlineVariant, borderRadius: TRadius.pill),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(TSpace.page, TSpace.xs, TSpace.page, TSpace.md),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: TText.headline),
                  if (subtitle != null) ...[const SizedBox(height: TSpace.xxs), Text(subtitle, style: TText.body.muted)],
                ]),
              ),
              TIconButton(TIcons.close, tooltip: 'Close', background: TColors.surfaceContainer, size: 38, edge: TButtonEdge.end, onPressed: () => Navigator.pop(ctx)),
            ]),
          ),
          Flexible(
            child: scrollable
                ? SingleChildScrollView(padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.page), child: builder(ctx))
                : Padding(padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.page), child: builder(ctx)),
          ),
        ]),
      ),
    ),
  );
}

/// A question over the page: icon, title, message, an optional [detail] line
/// and full-width [actions].
Future<T?> showTDialog<T>(BuildContext context,
        {required String title, required String message, String? detail, required IconData icon, bool destructive = false, required List<Widget> Function(BuildContext ctx) actions}) =>
    showDialog<T>(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: TSpace.page),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(TSpace.xl),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            IconWell(icon, size: 64, color: destructive ? TColors.error : TColors.primary, background: destructive ? TColors.errorContainer : TColors.secondaryContainer),
            const SizedBox(height: TSpace.lg),
            Text(title, style: TText.headline, textAlign: TextAlign.center),
            const SizedBox(height: TSpace.sm),
            Text(message, style: TText.body.muted, textAlign: TextAlign.center),
            if (detail != null) ...[const SizedBox(height: TSpace.md), Text(detail, style: TText.titleSm, textAlign: TextAlign.center)],
            const SizedBox(height: TSpace.xl),
            for (final (i, a) in actions(ctx).indexed) ...[if (i > 0) const SizedBox(height: TSpace.sm), a],
          ]),
        ),
      ),
    );

/// Confirmation dialog with icon, title, message and two pill actions.
Future<bool> showTConfirm(BuildContext context,
    {required String title, required String message, String confirm = 'Confirm', String cancel = 'Cancel', IconData icon = TIcons.help, bool destructive = false}) async {
  final r = await showTDialog<bool>(context, title: title, message: message, icon: icon, destructive: destructive, actions: (ctx) => [
        TButton(confirm, variant: destructive ? TButtonVariant.danger : TButtonVariant.primary, onPressed: () => Navigator.pop(ctx, true)),
        TButton.text(cancel, onPressed: () => Navigator.pop(ctx, false)),
      ]);
  return r ?? false;
}

// ============================================================ Success / pulse

/// Micro-interaction: "Success". Circle pops, check draws, a ring of brand
/// dots bursts outward. Plays once on mount.
class SuccessCheck extends StatefulWidget {
  const SuccessCheck({super.key, this.size = 112});
  final double size;

  @override
  State<SuccessCheck> createState() => _SuccessCheckState();
}

class _SuccessCheckState extends State<SuccessCheck> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));

  @override
  void initState() {
    super.initState();
    HapticFeedback.mediumImpact();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Reduced motion: show the finished tick straight away.
    if (TMotion.reduced(context)) {
      _c.value = 1;
    } else if (_c.value == 0 && !_c.isAnimating) {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Success',
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) => CustomPaint(size: Size.square(widget.size * 1.7), painter: _SuccessPainter(_c.value, widget.size)),
        ),
      );
}

class _SuccessPainter extends CustomPainter {
  _SuccessPainter(this.t, this.size);
  final double t;
  final double size;

  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    final pop = Curves.elasticOut.transform((t / .55).clamp(0, 1));
    final r = size / 2 * pop;
    // halo
    canvas.drawCircle(c, r * 1.22, Paint()..color = TColors.success.withValues(alpha: .12 * pop));
    canvas.drawCircle(c, r, Paint()..color = TColors.success);
    // check
    final ct = Curves.easeOut.transform(((t - .3) / .4).clamp(0, 1));
    if (ct > 0) {
      final p = Path()
        ..moveTo(c.dx - size * .2, c.dy + size * .01)
        ..lineTo(c.dx - size * .05, c.dy + size * .15)
        ..lineTo(c.dx + size * .22, c.dy - size * .13);
      final m = p.computeMetrics().first;
      canvas.drawPath(
        m.extractPath(0, m.length * ct),
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = size * .085
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
    // burst
    final bt = ((t - .35) / .65).clamp(0.0, 1.0);
    if (bt > 0 && bt < 1) {
      const colors = [TColors.primary, TColors.primaryContainer, TColors.success, TColors.inversePrimary];
      for (var i = 0; i < 12; i++) {
        final a = i * pi / 6;
        final d = size * (.62 + .3 * Curves.easeOut.transform(bt));
        canvas.drawCircle(c + Offset(cos(a), sin(a)) * d, size * .035 * (1 - bt), Paint()..color = colors[i % 4]);
      }
    }
  }

  @override
  bool shouldRepaint(_SuccessPainter o) => o.t != t;
}

/// Pulsing dot for the "current" step and LIVE badges.
class PulseDot extends StatefulWidget {
  const PulseDot({super.key, this.color = TColors.primary, this.size = 10});
  final Color color;
  final double size;

  @override
  State<PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<PulseDot> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Respect "Remove animations": hold still instead of looping.
    if (TMotion.reduced(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }


  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        // Sized to the dot; the halo paints outside so the dot itself aligns.
        width: widget.size,
        height: widget.size,
        child: OverflowBox(
          maxWidth: widget.size * 2.4,
          maxHeight: widget.size * 2.4,
          child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) => Stack(alignment: Alignment.center, children: [
            Container(
              width: widget.size * (1 + 1.4 * _c.value),
              height: widget.size * (1 + 1.4 * _c.value),
              decoration: BoxDecoration(shape: BoxShape.circle, color: widget.color.withValues(alpha: .35 * (1 - _c.value))),
            ),
            Container(width: widget.size, height: widget.size, decoration: BoxDecoration(shape: BoxShape.circle, color: widget.color)),
          ]),
        )),
      );
}
