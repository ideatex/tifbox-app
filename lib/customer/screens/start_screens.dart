import 'dart:async';

import 'package:flutter/services.dart';

import '../../core/ui.dart';
import '../../data/app_state.dart';
import 'auth_screens.dart';
import 'journey_screen.dart';
import 'shell.dart';

const _plate = 'assets/food/thali_round.jpg';

// ============================================================ 01 App loader

/// First screen: connects, restores the session and any unfinished journey,
/// then opens the right place. It stays only as long as that takes.
class LoaderScreen extends StatefulWidget {
  const LoaderScreen({super.key});

  @override
  State<LoaderScreen> createState() => _LoaderScreenState();
}

class _LoaderScreenState extends State<LoaderScreen> {
  Object? _error;
  bool _warmed = false;

  /// Decodes the splash pictures now, so the splash opens complete.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_warmed) return;
    _warmed = true;
    for (final a in const [_plate, 'assets/brand/logo_mark.png', 'assets/brand/logo_word.png']) {
      unawaited(precacheImage(AssetImage(a), context, onError: (_, _) {}));
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _boot());
  }

  Future<void> _boot() async {
    if (_error != null) setState(() => _error = null);
    final app = context.appRead;
    try {
      final target = await app.boot();
      if (!mounted) return;
      unawaited(context.resetTo(switch (target) {
        BootTarget.signIn => const SplashScreen(),
        BootTarget.name => const NameScreen(),
        BootTarget.journey => const JourneyScreen(),
        BootTarget.home => const CustomerShell(),
        BootTarget.placed => OrderPlacedScreen(app.recovered!),
      }));
    } catch (e) {
      if (!mounted) return;
      // Signed out or blocked: only signing in again can help.
      if (e is ApiException && e.kind == ApiFailure.rejected) {
        unawaited(context.resetTo(const LoginScreen()));
        return;
      }
      setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: _error != null
              ? Center(child: SingleChildScrollView(child: ErrorState(error: _error, onRetry: _boot)))
              : const Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    TifboxLogo(size: 64),
                    SizedBox(height: TSpace.xl),
                    TSpinner(),
                  ]),
                ),
        ),
      );
}

/// Shown by a release build that was made without its Supabase settings, so
/// the mistake is caught at once and nobody mistakes demo data for real.
class SetupNeededScreen extends StatelessWidget {
  const SetupNeededScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              child: EmptyState(
                icon: TIcons.settings,
                tone: StateTone.error,
                title: 'This build is not connected',
                message: 'Build it again with SUPABASE_URL and SUPABASE_ANON_KEY. The README has the exact command.',
              ),
            ),
          ),
        ),
      );
}

// ============================================================ 02 Splash

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer(const Duration(milliseconds: 900), () {
      if (mounted) context.replace(const LoginScreen());
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.isDismissed) TMotion.reduced(context) ? _c.value = 1 : _c.forward();
  }

  @override
  void dispose() {
    _t?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Animation<double> part(double a, double b, Curve c) => CurvedAnimation(parent: _c, curve: Interval(a, b, curve: c));
    final logo = part(0, .5, Curves.easeOutBack), words = part(.3, .7, Curves.easeOutCubic), plate = part(.1, 1, Curves.easeOutCubic);
    final w = MediaQuery.sizeOf(context).shortestSide * 1.3;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: ClipRect(
          child: Stack(children: [
            // A full thali rises from the bottom edge, turning into place.
            Positioned(
              left: (MediaQuery.sizeOf(context).width - w) / 2,
              bottom: -w * .42,
              child: AnimatedBuilder(
                animation: plate,
                builder: (_, child) => Transform.translate(offset: Offset(0, w * .5 * (1 - plate.value)), child: Transform.rotate(angle: -.7 * (1 - plate.value), child: child)),
                child: ClipOval(child: Image.asset(_plate, width: w, height: w, fit: BoxFit.cover, excludeFromSemantics: true)),
              ),
            ),
            SafeArea(
              child: Align(
                alignment: const Alignment(0, -.62),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  ScaleTransition(scale: logo, child: const TifboxLogo(size: 104, wordmark: false)),
                  const SizedBox(height: TSpace.lg),
                  FadeTransition(
                    opacity: words,
                    child: SlideTransition(
                      position: Tween(begin: const Offset(0, .3), end: Offset.zero).animate(words),
                      child: Column(children: [
                        Image.asset('assets/brand/logo_word.png', height: 40, excludeFromSemantics: true),
                        const SizedBox(height: TSpace.md),
                        Text('Home-cooked tiffins, at your door', style: TText.bodyLg.muted, textAlign: TextAlign.center),
                      ]),
                    ),
                  ),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
