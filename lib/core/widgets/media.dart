import 'dart:math';

import 'package:flutter/material.dart';

import '../../data/models.dart';
import '../tokens.dart';
import 'badges.dart';
import 'feedback.dart';

/// Food photo. Network images fade in over a shimmer; if a photo is missing
/// or fails, a branded "food art" tile is shown so cards never look broken.
class FoodImage extends StatelessWidget {
  const FoodImage(this.image, {super.key, this.width, this.height, this.radius = 0, this.semanticLabel});
  final ImageRef image;
  final double? width;
  final double? height;
  final double radius;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final Widget child;
    if (image.path != null) {
      child = Image.asset(
        image.path!,
        fit: BoxFit.cover,
        width: width,
        height: height,
        semanticLabel: semanticLabel,
        frameBuilder: (context, c, frame, sync) => sync
            ? c
            : AnimatedSwitcher(duration: TMotion.surfaceEnter, child: frame == null ? Skeleton(width: width, height: height, radius: 0) : c),
        errorBuilder: (_, _, _) => FoodArt(seed: 0, width: width, height: height),
      );
    } else if (image.url != null) {
      child = Image.network(
        image.url!,
        fit: BoxFit.cover,
        width: width,
        height: height,
        semanticLabel: semanticLabel,
        frameBuilder: (context, c, frame, sync) => sync
            ? c
            : AnimatedSwitcher(duration: TMotion.surfaceEnter, child: frame == null ? Skeleton(width: width, height: height, radius: 0) : c),
        errorBuilder: (_, _, _) => FoodArt(seed: image.url.hashCode, width: width, height: height),
      );
    } else {
      child = FoodArt(seed: image.art ?? 0, width: width, height: height, semanticLabel: semanticLabel);
    }
    return ClipRRect(borderRadius: BorderRadius.circular(radius), child: SizedBox(width: width, height: height, child: child));
  }
}

/// Original TIFBOX food art, drawn in code: a steel thali seen from above
/// with rice, rotis and three katoris. The seed varies the curries and the
/// table colour, so neighbouring cards look like different meals. Shown
/// while a kitchen has no photo, or when one fails to load.
class FoodArt extends StatelessWidget {
  const FoodArt({super.key, required this.seed, this.width, this.height, this.semanticLabel});
  final int seed;
  final double? width;
  final double? height;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) => Semantics(
        image: true,
        label: semanticLabel,
        child: SizedBox(width: width, height: height, child: RepaintBoundary(child: CustomPaint(painter: _ThaliPainter(seed.abs()), size: Size.infinite))),
      );
}

class _ThaliPainter extends CustomPainter {
  const _ThaliPainter(this.seed);
  final int seed;

  static const _tables = [Color(0xFFF7D9BE), Color(0xFFF3E3CB), Color(0xFFDDE8CF), Color(0xFFFFD9C9), Color(0xFFF1D9C6), Color(0xFFF9E3B4)];
  static const _curries = [
    Color(0xFFD9822B), // dal
    Color(0xFFB5391F), // paneer gravy
    Color(0xFF5E7F33), // palak
    Color(0xFFE3A32B), // sambar
    Color(0xFF8A3B1C), // rajma
    Color(0xFFF6EFE2), // curd
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final r = Random(seed * 7 + 3);
    final table = _tables[seed % _tables.length];
    canvas.drawRect(Offset.zero & size, Paint()..shader = RadialGradient(center: const Alignment(-.3, -.5), radius: 1.3, colors: [Color.lerp(table, Colors.white, .35)!, table]).createShader(Offset.zero & size));
    final c = size.center(Offset.zero);
    final R = size.shortestSide * .43;
    void disc(Offset o, double rad, Color col) => canvas.drawCircle(o, rad, Paint()..color = col);

    // Plate
    canvas.drawCircle(c + Offset(0, R * .07), R, Paint()
      ..color = const Color(0x33251914)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, R * .1));
    canvas.drawCircle(c, R, Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFFDFCFB), Color(0xFFC9C3BE)]).createShader(Rect.fromCircle(center: c, radius: R)));
    disc(c, R * .9, const Color(0xFFE7E2DE));
    disc(c, R * .87, const Color(0xFFF3F0ED));

    // Rotis, bottom right
    for (var i = 1; i >= 0; i--) {
      final o = c + Offset(R * (.33 + i * .09), R * (.33 - i * .06));
      disc(o + Offset(0, R * .02), R * .37, const Color(0x22251914));
      disc(o, R * .37, const Color(0xFFE9C793));
      disc(o, R * .33, const Color(0xFFF1D6A8));
      if (i == 0) {
        for (var k = 0; k < 7; k++) {
          final a = r.nextDouble() * pi * 2, d = r.nextDouble() * R * .25;
          disc(o + Offset(cos(a) * d, sin(a) * d), R * (.02 + r.nextDouble() * .025), const Color(0x99A9682F));
        }
      }
    }

    // Rice, bottom left
    final rice = c + Offset(-R * .4, R * .36);
    disc(rice + Offset(0, R * .02), R * .31, const Color(0x22251914));
    disc(rice, R * .31, const Color(0xFFFFFCF5));
    final grain = Paint()
      ..color = const Color(0xFFE4DAC6)
      ..strokeWidth = max(.8, R * .016)
      ..strokeCap = StrokeCap.round;
    for (var k = 0; k < 24; k++) {
      final a = r.nextDouble() * pi * 2, d = sqrt(r.nextDouble()) * R * .26, t = r.nextDouble() * pi;
      final o = rice + Offset(cos(a) * d, sin(a) * d);
      canvas.drawLine(o, o + Offset(cos(t), sin(t)) * R * .05, grain);
    }

    // Three katoris along the top
    final first = seed % _curries.length;
    for (var i = 0; i < 3; i++) {
      final a = -pi / 2 + (i - 1) * .98;
      final o = c + Offset(cos(a), sin(a)) * R * .55;
      disc(o + Offset(0, R * .03), R * .255, const Color(0x2E251914));
      canvas.drawCircle(o, R * .255, Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFFFFFFF), Color(0xFFB9B2AC)]).createShader(Rect.fromCircle(center: o, radius: R * .255)));
      final col = _curries[(first + i * 2 + (seed.isOdd && i == 2 ? 1 : 0)) % _curries.length];
      disc(o, R * .205, Color.lerp(col, Colors.black, .12)!);
      disc(o - Offset(0, R * .008), R * .19, col);
      final dark = col.computeLuminance() > .7;
      for (var k = 0; k < 5; k++) {
        final b = r.nextDouble() * pi * 2, d = r.nextDouble() * R * .13;
        final p = o + Offset(cos(b) * d, sin(b) * d);
        disc(p, R * (.014 + r.nextDouble() * .02), k.isEven ? const Color(0xFF4F8A3A) : (dark ? const Color(0x55B5391F) : const Color(0x66FFF3DC)));
      }
    }

    // Lime wedge
    final lime = c + Offset(-R * .02, R * .66);
    canvas.drawArc(Rect.fromCircle(center: lime, radius: R * .13), pi, pi, true, Paint()..color = const Color(0xFF7DA63B));
    canvas.drawArc(Rect.fromCircle(center: lime, radius: R * .1), pi, pi, true, Paint()..color = const Color(0xFFDDEB9B));
  }

  @override
  bool shouldRepaint(_ThaliPainter old) => old.seed != seed;
}

/// Swipeable photo carousel with page dots and "1/3" counter. Used by the
/// kitchen card (3–5 photos) and the kitchen detail hero.
class ImageCarousel extends StatefulWidget {
  const ImageCarousel({super.key, required this.images, required this.height, this.radius = 0, this.overlay, this.label, this.showCounter = true, this.onTap, this.bottomInset = 0, this.dotsRight = false});
  final List<ImageRef> images;
  /// Tucks the page dots into the right corner so offer text can own the left.
  final bool dotsRight;
  /// Lifts dots and counter when a card overlaps the bottom of the photo.
  final double bottomInset;
  final double height;
  final double radius;
  final List<Widget> Function(int index)? overlay;
  final String? label;
  final bool showCounter;
  final VoidCallback? onTap;

  @override
  State<ImageCarousel> createState() => _ImageCarouselState();
}

class _ImageCarouselState extends State<ImageCarousel> {
  final _page = PageController();
  int _i = 0;

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.images.length;
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius),
      child: SizedBox(
        height: widget.height,
        child: Stack(children: [
          PageView.builder(
            controller: _page,
            itemCount: n,
            onPageChanged: (i) => setState(() => _i = i),
            itemBuilder: (_, i) => GestureDetector(
              onTap: widget.onTap,
              child: FoodImage(widget.images[i], height: widget.height, width: double.infinity, semanticLabel: '${widget.label ?? 'Photo'} ${i + 1} of $n'),
            ),
          ),
          // bottom scrim for legibility of pills/dots
          const Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 72,
            child: IgnorePointer(
              child: DecoratedBox(decoration: BoxDecoration(gradient: TColors.photoScrim)),
            ),
          ),
          if (n > 1)
            Positioned(
              bottom: 10 + widget.bottomInset,
              left: widget.dotsRight ? null : 0,
              right: widget.dotsRight ? 10 : 0,
              child: IgnorePointer(child: PageDots(count: n, index: _i, light: true)),
            ),
          if (widget.showCounter && n > 1)
            Positioned(bottom: 10 + widget.bottomInset, right: TSpace.page, child: PhotoPill('${_i + 1}/$n', icon: Icons.photo_library_rounded)),
          ...?widget.overlay?.call(_i),
        ]),
      ),
    );
  }
}

/// Pill-shaped active dot + small inactive dots (web banner indicator).
class PageDots extends StatelessWidget {
  const PageDots({super.key, required this.count, required this.index, this.light = false});
  final int count;
  final int index;
  final bool light;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(count, (i) {
          final on = i == index;
          return AnimatedContainer(
            duration: TMotion.surfaceEnter,
            curve: TMotion.enterCurve,
            margin: EdgeInsets.only(left: i == 0 ? 0 : TSpace.xs),
            width: on ? 20 : 6,
            height: 6,
            decoration: BoxDecoration(
              color: on ? (light ? Colors.white : TColors.primary) : (light ? TColors.onDarkMuted : TColors.outlineVariant),
              borderRadius: TRadius.pill,
            ),
          );
        }),
      );
}

class Initials extends StatelessWidget {
  const Initials(this.name, {super.key, this.size = 40});
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final parts = name.trim().split(RegExp(r'\s+'));
    final txt = parts.take(2).map((p) => p.isEmpty ? '' : p[0]).join().toUpperCase();
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(color: TColors.secondaryContainer, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: Text(txt, style: TText.titleSm.copyWith(fontSize: size * .36, color: TColors.onSecondaryContainer)),
    );
  }
}

/// TIFBOX logo lock-up (bento icon tile + wordmark).
class TifboxLogo extends StatelessWidget {
  const TifboxLogo({super.key, this.size = 40, this.wordmark = true, this.light = false});
  final double size;
  final bool wordmark;
  final bool light;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(color: TColors.primary, borderRadius: BorderRadius.circular(size * .26)),
          child: Icon(Icons.bento_rounded, color: Colors.white, size: size * .58),
        ),
        if (wordmark) ...[
          SizedBox(width: size * .25),
          Text('TIFBOX', style: TText.headline.copyWith(fontSize: size * .5, letterSpacing: -.3, color: light ? Colors.white : TColors.onSurface)),
        ],
      ]);
}
