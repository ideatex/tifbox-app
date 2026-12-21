import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';

import '../../core/ui.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import 'auth_screens.dart';
import 'shell.dart';

// ============================================================ 01 Splash

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with TickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..forward();
  late final _dots = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat();
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer(const Duration(milliseconds: 2200), () {
      if (!mounted) return;
      context.replace(context.appRead.loggedIn ? const CustomerShell() : const WelcomeScreen());
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    _c.dispose();
    _dots.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scale = CurvedAnimation(parent: _c, curve: Curves.elasticOut);
    final fade = CurvedAnimation(parent: _c, curve: const Interval(.3, 1, curve: Curves.easeOut));
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: Container(
          decoration: const BoxDecoration(gradient: TColors.espressoGradient),
          child: SafeArea(
            child: Column(children: [
              const Spacer(flex: 5),
              ScaleTransition(
                scale: scale,
                child: Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(
                    color: TColors.primary,
                    borderRadius: BorderRadius.circular(TRadius.xl),
                  ),
                  child: const Icon(Icons.bento_rounded, size: TIcon.xxl, color: Colors.white),
                ),
              ),
              const SizedBox(height: TSpace.lg),
              FadeTransition(
                opacity: fade,
                child: Column(children: [
                  Text('TIFBOX', style: TText.display.tint(Colors.white)),
                  const SizedBox(height: TSpace.xs),
                  Text('Homemade tiffin delivery', style: TText.body.tint(TColors.darkOnSurfaceVariant)),
                ]),
              ),
              const Spacer(flex: 6),
              AnimatedBuilder(
                animation: _dots,
                builder: (context, _) => Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(3, (i) {
                    final on = (_dots.value * 3).floor() == i;
                    return AnimatedContainer(
                      duration: TMotion.surfaceEnter,
                      margin: const EdgeInsets.symmetric(horizontal: TSpace.xxs),
                      width: on ? 24 : 6,
                      height: 6,
                      decoration: BoxDecoration(color: on ? TColors.primaryContainer : TColors.darkSurfaceHighest, borderRadius: TRadius.pill),
                    );
                  }),
                ),
              ),
              const SizedBox(height: TSpace.sm),
              Text('Finding nearby kitchens...', style: TText.label.tint(TColors.darkOnSurfaceVariant)),
              const SizedBox(height: TSpace.xl),
            ]),
          ),
        ),
      ),
    );
  }
}

// ============================================================ 02 Welcome

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: TColors.surface,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: TSpace.page),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SizedBox(height: TSpace.sm),
            Row(children: [
              const TifboxLogo(size: 36),
              const Spacer(),
              TButton.text('Sign in', edge: TButtonEdge.end, onPressed: () => context.push(const LoginScreen())),
            ]),
            const SizedBox(height: TSpace.lg),
            Expanded(
              child: Stack(clipBehavior: Clip.none, children: [
                const Positioned.fill(child: FoodImage(ImageRef.asset('assets/images/curry_bowl.png'), radius: TRadius.xl, semanticLabel: 'Freshly prepared home-cooked Indian thali and curries')),
                Positioned(
                  left: 14,
                  right: 14,
                  bottom: 14,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: const Duration(milliseconds: 700),
                    curve: TMotion.enterCurve,
                    builder: (context, v, child) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 20 * (1 - v)), child: child)),
                    child: Container(
                      padding: const EdgeInsets.all(TSpace.md),
                      decoration: BoxDecoration(color: TColors.surface, borderRadius: TRadius.card, boxShadow: TShadow.soft),
                      child: Row(children: [
                        const FoodImage(ImageRef.art(9), width: 44, height: 44, radius: 22, semanticLabel: 'Verified home cook'),
                        const SizedBox(width: TSpace.md),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('Verified Home Kitchens', style: TText.titleSm),
                            Text('Freshly cooked daily nearby', style: TText.bodySm.muted),
                          ]),
                        ),
                        const VerifiedBadge(size: 24),
                      ]),
                    ),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: TSpace.xl),
            Text('Wholesome home food, every single day.', style: TText.display),
            const SizedBox(height: TSpace.sm),
            Text('Discover verified local kitchens near you for Breakfast, Lunch, and Dinner—single orders or flexible tiffin plans.', style: TText.bodyLg.muted),
            const SizedBox(height: TSpace.xl),
            TButton('Get started', trailingIcon: Icons.arrow_forward_rounded, onPressed: () => context.push(const OnboardingScreen())),
            const SizedBox(height: TSpace.lg),
          ]),
        ),
      ),
    );
  }
}

// ============================================================ 03–04 Onboarding

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _pc = PageController();
  int _i = 0;

  void _next() {
    if (_i == 1) {
      context.push(const LocationPermissionScreen());
    } else {
      _pc.nextPage(duration: TMotion.surfaceEnter + const Duration(milliseconds: 120), curve: TMotion.enterCurve);
    }
  }

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: TColors.surface,
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(TSpace.page, TSpace.sm, TSpace.page, 0),
            child: Row(children: [
              PageDots(count: 2, index: _i),
              const Spacer(),
              TButton.text('Skip', edge: TButtonEdge.end, onPressed: () => context.push(const LocationPermissionScreen())),
            ]),
          ),
          Expanded(
            child: PageView(
              controller: _pc,
              onPageChanged: (i) => setState(() => _i = i),
              children: const [_DiscoverPage(), _ChooseMealsPage()],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.lg),
            child: Row(children: [
              // No Back on the first page, so Next spans both margins.
              AnimatedSize(
                duration: TMotion.of(context, TMotion.stateChange),
                curve: TMotion.enterCurve,
                child: _i == 0
                    ? const SizedBox(height: TSpace.minTouch)
                    : Padding(
                        padding: const EdgeInsets.only(right: TSpace.md),
                        child: TButton.secondary('Back', expand: false, onPressed: () => _pc.previousPage(duration: TMotion.surfaceEnter, curve: TMotion.enterCurve)),
                      ),
              ),
              Expanded(child: TButton(_i == 0 ? 'Next' : 'Continue', trailingIcon: Icons.arrow_forward_rounded, onPressed: _next)),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _OnbPage extends StatelessWidget {
  const _OnbPage({required this.visual, required this.title, required this.body});
  final Widget visual;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: TSpace.page),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SizedBox(height: TSpace.lg),
          // Short phones scale the picture instead of overflowing.
          Expanded(
            child: LayoutBuilder(
              builder: (_, c) => Center(child: FittedBox(fit: BoxFit.scaleDown, child: SizedBox(width: c.maxWidth, child: visual))),
            ),
          ),
          const SizedBox(height: TSpace.xl),
          Text(title, style: TText.display),
          const SizedBox(height: TSpace.sm),
          Text(body, style: TText.bodyLg.muted),
          const SizedBox(height: TSpace.xl),
        ]),
      );
}

class _DiscoverPage extends StatelessWidget {
  const _DiscoverPage();

  @override
  Widget build(BuildContext context) => _OnbPage(
        title: 'Discover kitchens right around your corner',
        body: 'Browse verified home kitchens within up to 10 km of your location, complete with hygiene ratings, cuisine tags, and real customer reviews.',
        visual: Container(
          decoration: BoxDecoration(color: TColors.surfaceLow, borderRadius: BorderRadius.circular(TRadius.xl)),
          padding: const EdgeInsets.all(TSpace.lg),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              const TBadge('Within 5 km', tone: Tone.peach, icon: Icons.near_me_rounded),
              const Spacer(),
              const VerifiedBadge(withLabel: true),
            ]),
            const SizedBox(height: TSpace.md),
            Container(
              decoration: BoxDecoration(color: TColors.surface, borderRadius: TRadius.card, boxShadow: TShadow.soft),
              clipBehavior: Clip.antiAlias,
              child: Column(children: [
                const FoodImage(ImageRef.art(8), height: 150, width: double.infinity, semanticLabel: 'Local neighborhood kitchen'),
                Padding(
                  padding: const EdgeInsets.all(TSpace.md),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Annapurna Home Kitchen', style: TText.cardTitle),
                        Text('1.2 km away · North Indian · Veg & Non-Veg', style: TText.bodySm.muted),
                      ]),
                    ),
                    const RatingPill(4.9),
                  ]),
                ),
              ]),
            ),
          ]),
        ),
      );
}

class _ChooseMealsPage extends StatelessWidget {
  const _ChooseMealsPage();

  @override
  Widget build(BuildContext context) => _OnbPage(
        title: 'Flexible slots, thalis & tiffin plans',
        body: 'Mix Breakfast, Lunch, and Dinner slots, choose Student, Office, or Healthy Thalis, and pay easily with Cash on Delivery.',
        visual: Column(mainAxisSize: MainAxisSize.min, children: [
          TCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Meal Slots', style: TText.sectionTitle),
              const SizedBox(height: TSpace.md),
              Row(children: [
                for (final s in MealSlot.values) ...[
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: TSpace.md),
                      decoration: BoxDecoration(color: s == MealSlot.lunch ? TColors.secondaryContainer : TColors.surfaceLow, borderRadius: BorderRadius.circular(TRadius.md)),
                      child: Column(children: [Icon(s.icon, color: TColors.primary), const SizedBox(height: TSpace.xs), Text(s.label, style: TText.label)]),
                    ),
                  ),
                  if (s != MealSlot.dinner) const SizedBox(width: TSpace.sm),
                ],
              ]),
            ]),
          ),
          const SizedBox(height: TSpace.md),
          TCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Thali Types & Plans', style: TText.sectionTitle),
              const SizedBox(height: TSpace.md),
              Wrap(spacing: TSpace.sm, runSpacing: TSpace.sm, children: [for (final t in ThaliType.values) TBadge(t.label, tone: Tone.neutral, icon: t.icon)]),
              const SizedBox(height: TSpace.md),
              Text('Pick Trial, Weekly, Half-Monthly, or Monthly plans across 1, 2, or 3 daily slots.', style: TText.bodySm.muted),
            ]),
          ),
        ]),
      );
}

// ============================================================ 05 Location permission

class LocationPermissionScreen extends StatefulWidget {
  const LocationPermissionScreen({super.key});

  @override
  State<LocationPermissionScreen> createState() => _LocationPermissionScreenState();
}

class _LocationPermissionScreenState extends State<LocationPermissionScreen> with SingleTickerProviderStateMixin {
  late final _radar = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))..repeat();
  bool _asking = false;

  @override
  void dispose() {
    _radar.dispose();
    super.dispose();
  }

  Future<void> _allow() async {
    setState(() => _asking = true);
    // Real app: geolocator.requestPermission(); then getCurrentPosition().
    final ok = await showTConfirm(
      context,
      icon: Icons.location_on_rounded,
      title: "Allow TIFBOX to use this device's location?",
      message: 'We use it to find kitchens near you and guide your delivery.',
      confirm: 'While using the app',
      cancel: "Don't allow",
    );
    if (!mounted) return;
    setState(() => _asking = false);
    if (ok == true) {
      context.push(const SelectLocationScreen(fromGps: true));
    } else {
      showTSnack(context, 'No problem: search for your area instead.', action: 'Enter manually', onAction: () => context.push(const SelectLocationScreen()));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: TColors.surface,
      appBar: const TAppBar(background: TColors.surface),
      body: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: TSpace.page),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const StepProgress(step: 1, total: 2, labels: ['Location', 'Address']),
            Expanded(
              child: Container(
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(vertical: TSpace.lg),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: AnimatedBuilder(
                  animation: _radar,
                  builder: (context, _) => SizedBox(
                    width: 240,
                    height: 240,
                    child: Stack(alignment: Alignment.center, children: [
                      for (var k = 0; k < 3; k++)
                        Builder(builder: (_) {
                          final t = (_radar.value + k / 3) % 1;
                          return Container(
                            width: 80 + 160 * t,
                            height: 80 + 160 * t,
                            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: TColors.primary.withValues(alpha: .35 * (1 - t)), width: 2)),
                          );
                        }),
                      Container(
                        width: 96,
                        height: 96,
                        decoration: BoxDecoration(color: TColors.primary, shape: BoxShape.circle),
                        child: const Icon(Icons.location_on_rounded, color: Colors.white, size: TIcon.xxl),
                      ),
                    ]),
                  ),
                )),
              ),
            ),
            Text('Allow location access', style: TText.display),
            const SizedBox(height: TSpace.sm),
            Text('TIFBOX uses your location to show verified kitchens within your delivery radius and ensure hot tiffins arrive on time.', style: TText.bodyLg.muted),
            const SizedBox(height: TSpace.lg),
            for (final (icon, text) in const [
              (Icons.radar_rounded, 'Find kitchens within 1–10 km'),
              (Icons.local_shipping_rounded, 'Accurate doorstep & tiffin pickup'),
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: TSpace.sm),
                child: Row(children: [IconWell(icon), const SizedBox(width: TSpace.md), Text(text, style: TText.titleSm)]),
              ),
            const SizedBox(height: TSpace.lg),
            TButton('Allow location access', icon: Icons.my_location_rounded, loading: _asking, onPressed: _allow),
            const SizedBox(height: TSpace.sm),
            Center(child: TButton.text('Enter location manually', onPressed: () => context.push(const SelectLocationScreen()))),
            const SizedBox(height: TSpace.sm),
          ]),
        ),
      ),
    );
  }
}

// ============================================================ 06 Select delivery location

class SelectLocationScreen extends StatefulWidget {
  const SelectLocationScreen({super.key, this.fromGps = false, this.returnOnConfirm = false});
  final bool fromGps;
  final bool returnOnConfirm;

  @override
  State<SelectLocationScreen> createState() => _SelectLocationScreenState();
}

class _SelectLocationScreenState extends State<SelectLocationScreen> {
  Offset _map = Offset.zero;
  bool _dragging = false;
  bool _resolving = false;
  String _area = 'Indiranagar 100 Feet Road, Bengaluru';
  String _meta = 'HAL 2nd Stage · 560038 · 18 kitchens available';
  final _flat = TextEditingController();

  static const _areas = [
    ('Indiranagar 100 Feet Road, Bengaluru', 'HAL 2nd Stage · 560038 · 18 kitchens available'),
    ('12th Main Road, Indiranagar', 'HAL 2nd Stage · 560008 · 16 kitchens available'),
    ('CMH Road, Indiranagar, Bengaluru', 'Indiranagar · 560038 · 14 kitchens available'),
    ('Domlur Layout, Bengaluru', 'Domlur · 560071 · 11 kitchens available'),
  ];

  @override
  void dispose() {
    _flat.dispose();
    super.dispose();
  }

  Future<void> _resolve() async {
    setState(() => _resolving = true);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (!mounted) return;
    final a = _areas[(_map.dx.abs() + _map.dy.abs()).round() ~/ 40 % _areas.length];
    setState(() {
      _area = a.$1;
      _meta = a.$2;
      _resolving = false;
    });
  }

  void _confirm() {
    final app = context.appRead;
    app.update(() => app.deliveryAddress = Address(id: 'current', label: 'Current', line: [if (_flat.text.isNotEmpty) _flat.text, _area].join(', ')));
    if (widget.returnOnConfirm) {
      Navigator.pop(context, true);
    } else {
      context.resetTo(const CustomerShell());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: Stack(children: [
        // Map (replace with GoogleMap widget; camera idle → reverse geocode)
        Positioned.fill(
          child: GestureDetector(
            onPanStart: (_) => setState(() => _dragging = true),
            onPanUpdate: (d) => setState(() => _map += d.delta),
            onPanEnd: (_) {
              setState(() => _dragging = false);
              _resolve();
            },
            child: CustomPaint(painter: _MapPainter(_map)),
          ),
        ),
        // Center pin: lifts while dragging
        Positioned.fill(
          bottom: 260,
          child: IgnorePointer(
            child: Center(
              child: AnimatedSlide(
                duration: TMotion.stateChange,
                offset: Offset(0, _dragging ? -.25 : 0),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: TSpace.md, vertical: TSpace.sm),
                    decoration: BoxDecoration(color: TColors.espresso, borderRadius: TRadius.pill),
                    child: Text(_dragging ? 'Release to set' : 'Deliver here', style: TText.label.tint(Colors.white)),
                  ),
                  const Icon(Icons.location_on_rounded, size: TIcon.xxl, color: TColors.primary, shadows: [Shadow(color: TColors.contactShadow, blurRadius: 8, offset: Offset(0, 4))]),
                  AnimatedContainer(
                    duration: TMotion.stateChange,
                    width: _dragging ? 8 : 14,
                    height: 5,
                    decoration: BoxDecoration(color: TColors.contactShadow, borderRadius: TRadius.pill),
                  ),
                ]),
              ),
            ),
          ),
        ),
        // Top search
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(TSpace.lg, TSpace.sm, TSpace.page, 0),
            child: Row(children: [
              TIconButton(Icons.arrow_back_rounded, tooltip: 'Back', onPressed: () => Navigator.maybePop(context)),
              const SizedBox(width: TSpace.sm),
              Expanded(
                child: TSearchField(
                  hint: 'Search area, street, pincode...',
                  autofocus: !widget.fromGps && !widget.returnOnConfirm,
                  onSubmitted: (q) {
                    if (q.trim().isEmpty) return;
                    setState(() {
                      _area = '${q.trim()}, Bengaluru';
                      _meta = 'Bengaluru · 12 kitchens available';
                      _map += const Offset(60, -40);
                    });
                  },
                ),
              ),
            ]),
          ),
        ),
        // Bottom sheet
        Align(
          alignment: Alignment.bottomCenter,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
            Padding(
              padding: const EdgeInsets.only(right: TSpace.page, bottom: TSpace.md),
              child: Pressable(
                onTap: () {
                  setState(() => _map = Offset.zero);
                  _resolve();
                },
                child: Container(
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: TSpace.md),
                  decoration: BoxDecoration(color: TColors.surface, borderRadius: TRadius.pill, boxShadow: TShadow.lifted),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.my_location_rounded, size: TIcon.md, color: TColors.primary),
                    const SizedBox(width: TSpace.sm),
                    Text('Current location', style: TText.label.brand),
                  ]),
                ),
              ),
            ),
            StickyBar(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('SELECTED DELIVERY LOCATION', style: TText.overline.muted),
                const SizedBox(height: TSpace.sm),
                AnimatedSwitcher(
                  duration: TMotion.stateChange,
                  child: _resolving
                      ? const Shimmer(
                          key: ValueKey('s'),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [SkeletonBox(width: 240, height: 18), SizedBox(height: TSpace.sm), SkeletonBox(width: 200, height: 12)]),
                        )
                      : Row(key: ValueKey(_area), children: [
                          const IconWell(Icons.location_on_rounded),
                          const SizedBox(width: TSpace.md),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(_area, style: TText.titleMd),
                              Text(_meta, style: TText.bodySm.muted),
                            ]),
                          ),
                        ]),
                ),
                const SizedBox(height: TSpace.lg),
                TTextField(label: 'Flat / House No. & Landmark (Optional)', hint: 'Apt 4B, Maple Residency, Near Metro', controller: _flat, icon: Icons.apartment_rounded),
                const SizedBox(height: TSpace.lg),
                TButton('Confirm location', onPressed: _resolving ? null : _confirm),
              ]),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// Stylised map: cream blocks, white roads, green parks (placeholder for
/// Google Maps with a custom TIFBOX map style).
class _MapPainter extends CustomPainter {
  _MapPainter(this.o);
  final Offset o;

  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawRect(Offset.zero & s, Paint()..color = TColors.mapLand);
    final r = Random(7);
    const step = 120.0;
    final ox = o.dx % step, oy = o.dy % step;
    final block = Paint()..color = TColors.mapBlock;
    final park = Paint()..color = TColors.mapPark;
    for (var x = -step; x < s.width + step; x += step) {
      for (var y = -step; y < s.height + step; y += step) {
        final isPark = r.nextInt(7) == 0;
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x + ox + 12, y + oy + 12, step - 24, step - 24), const Radius.circular(TRadius.sm)), isPark ? park : block);
      }
    }
    final road = Paint()
      ..color = Colors.white
      ..strokeWidth = 14;
    for (var x = -step; x < s.width + step; x += step) {
      canvas.drawLine(Offset(x + ox, 0), Offset(x + ox, s.height), road);
    }
    for (var y = -step; y < s.height + step; y += step) {
      canvas.drawLine(Offset(0, y + oy), Offset(s.width, y + oy), road);
    }
    final main = Paint()
      ..color = TColors.mapRoad
      ..strokeWidth = 20;
    canvas.drawLine(Offset(0, s.height * .3 + o.dy * .5), Offset(s.width, s.height * .45 + o.dy * .5), main);
    // radius ring
    canvas.drawCircle(Offset(s.width / 2, (s.height - 260) / 2 + 26), 110, Paint()..color = TColors.primary.withValues(alpha: .07));
  }

  @override
  bool shouldRepaint(_MapPainter old) => old.o != o;
}
