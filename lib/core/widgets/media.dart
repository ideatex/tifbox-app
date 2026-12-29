import 'dart:math';

import 'package:flutter/material.dart';

import '../../data/models.dart';
import '../icons.dart';
import '../tokens.dart';
import 'badges.dart';
import 'pressable.dart';

/// Food photo, decoded at the size it is shown and faded in when ready. A dish without its own
/// photo shows a typical one; a kitchen without photos shows a branded tile,
/// so nobody mistakes a stock picture for that kitchen's food.
class FoodImage extends StatelessWidget {
  const FoodImage(this.image, {super.key, this.width, this.height, this.radius = 0, this.semanticLabel, this.circle = false});
  final ImageRef image;
  final double? width;
  final double? height;
  final double radius;
  final String? semanticLabel;
  final bool circle;

  /// Vegetarian dishes only, so a stand-in never contradicts a veg mark. The
  /// first three match the order of [ThaliType].
  static const _dishes = ['papad_thali', 'curries', 'salad_bowl', 'paneer', 'thali_north', 'pulao', 'dosa', 'idli_vada', 'thali_dark', 'leaf_meal'];

  static String asset(String name) => 'assets/food/$name.jpg';

  /// A dish that says what a cuisine is at a glance.
  static ImageRef cuisine(String name) {
    final n = name.toLowerCase();
    for (final (word, photo) in const [
      ('pure veg', 'thali_round'),
      ('south', 'dosa'),
      ('udupi', 'idli_vada'),
      ('kerala', 'leaf_meal'),
      ('andhra', 'leaf_meal'),
      ('tamil', 'idli'),
      ('punjab', 'paneer'),
      ('north', 'thali_north'),
      ('mughlai', 'curries'),
      ('maharash', 'masala'),
      ('healthy', 'salad_bowl'),
      ('continental', 'greens'),
      ('gujarat', 'papad_thali'),
      ('rajasthan', 'thali_north'),
      ('bengal', 'curry_rice'),
      ('mangal', 'idli'),
      ('biryani', 'pulao'),
      ('hyderabad', 'pulao'),
    ]) {
      if (n.contains(word)) return ImageRef.asset(asset(photo));
    }
    return ImageRef.art(n.codeUnits.fold<int>(0, (a, b) => a + b));
  }

  /// Widths photos are decoded at. A few steps instead of exact sizes, so one
  /// copy in memory serves every card that is about as big.
  static const _steps = [160, 320, 640, 960, 1280];

  /// The decode width for a box: enough pixels to cover it, never more. A
  /// photo is decoded at full size otherwise, whatever size it is shown at.
  static int decodeWidth(double? width, double? height, double screen, double ratio) {
    final w = width != null && width.isFinite ? width : screen;
    // A landscape photo that covers a tall box is wider than the box.
    final need = max(w, (height != null && height.isFinite ? height : 0) * 1.8) * ratio;
    return _steps.firstWhere((s) => s >= need, orElse: () => _steps.last);
  }

  @override
  Widget build(BuildContext context) {
    final Widget child;
    final ImageProvider? photo = image.path != null
        ? AssetImage(image.path!)
        : image.url != null
            ? NetworkImage(image.url!)
            : image.art != null
                ? AssetImage(asset(_dishes[image.art!.abs() % _dishes.length]))
                : null;
    if (photo == null) {
      child = const _NoPhoto();
    } else {
      final ratio = (MediaQuery.maybeDevicePixelRatioOf(context) ?? 1).clamp(1.0, 3.0);
      child = Image(
        image: ResizeImage(photo, width: decodeWidth(width, height, MediaQuery.sizeOf(context).width, ratio)),
        fit: BoxFit.cover,
        width: width,
        height: height,
        semanticLabel: semanticLabel,
        // A new size or photo replaces the old one without a blank between.
        gaplessPlayback: true,
        // A plain tint until the photo is there. Many photos load at once, so
        // they do not each run a shimmer.
        frameBuilder: (context, c, frame, sync) => sync
            ? c
            : DecoratedBox(
                decoration: const BoxDecoration(color: TColors.surfaceContainer),
                child: AnimatedOpacity(opacity: frame == null ? 0 : 1, duration: TMotion.of(context, TMotion.surfaceExit), child: c),
              ),
        errorBuilder: (_, _, _) => const _NoPhoto(),
      );
    }
    final box = SizedBox(width: width, height: height, child: child);
    return circle ? ClipOval(child: box) : ClipRRect(borderRadius: BorderRadius.circular(radius), child: box);
  }
}

/// Stands in for a kitchen that has not added photos.
class _NoPhoto extends StatelessWidget {
  const _NoPhoto();

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'No photo yet',
        child: DecoratedBox(
          decoration: const BoxDecoration(gradient: TColors.tipGradient),
          child: Center(child: FractionallySizedBox(heightFactor: .46, child: Image.asset('assets/brand/logo_mark.png', excludeFromSemantics: true))),
        ),
      );
}

/// A photo with words on it: the reference design's signature. White title
/// and one or two lines sit on a dark fade at the bottom.
class PhotoCard extends StatelessWidget {
  const PhotoCard({super.key, required this.image, required this.title, this.text, this.height = 176, this.width, this.onTap, this.footer, this.topLeft, this.topRight, this.selected = false, this.radius = TRadius.lg, this.titleStyle, this.maxLines = 2});
  final ImageRef image;
  final String title;
  final String? text;
  final double height;
  final double? width;
  final VoidCallback? onTap;
  final Widget? footer;
  final Widget? topLeft;
  final Widget? topRight;
  final bool selected;
  final double radius;
  final TextStyle? titleStyle;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final card = AnimatedContainer(
      duration: TMotion.of(context, TMotion.surfaceExit),
      width: width,
      constraints: BoxConstraints(minHeight: height),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: TColors.espresso, borderRadius: BorderRadius.circular(radius)),
      foregroundDecoration: selected ? BoxDecoration(borderRadius: BorderRadius.circular(radius), border: Border.all(color: TColors.primary, width: 3)) : null,
      child: Stack(children: [
        Positioned.fill(child: FoodImage(image)),
        const Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(gradient: TColors.photoScrim))),
        ConstrainedBox(
          constraints: BoxConstraints(minHeight: height),
          child: Padding(
            padding: const EdgeInsets.all(TSpace.lg),
            child: Column(mainAxisAlignment: MainAxisAlignment.end, mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const SizedBox(width: double.infinity, height: TSpace.xl),
              Text(title, style: (titleStyle ?? TText.headline).tint(Colors.white), maxLines: 2, overflow: TextOverflow.ellipsis),
              if (text != null) ...[const SizedBox(height: TSpace.xxs), Text(text!, style: TText.bodySm.tint(Colors.white), maxLines: maxLines, overflow: TextOverflow.ellipsis)],
              if (footer != null) ...[const SizedBox(height: TSpace.md), footer!],
            ]),
          ),
        ),
        if (topLeft != null) Positioned(top: TSpace.md, left: TSpace.md, child: topLeft!),
        if (topRight != null) Positioned(top: TSpace.md, right: TSpace.md, child: topRight!),
      ]),
    );
    return onTap == null ? card : Pressable(onTap: onTap, focusRadius: radius, child: card);
  }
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
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: (widget.height * .66).clamp(96, 240),
            child: const IgnorePointer(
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
            Positioned(bottom: 10 + widget.bottomInset, right: TSpace.page, child: PhotoPill('${_i + 1}/$n', icon: TIcons.photos)),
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

/// The TIFBOX logo: tiffin-carrier mark, with or without the wordmark.
class TifboxLogo extends StatelessWidget {
  const TifboxLogo({super.key, this.size = 40, this.wordmark = true, this.tile = false});
  final double size;
  final bool wordmark;

  /// White tile behind the mark, for photos and the coral gradient.
  final bool tile;

  @override
  Widget build(BuildContext context) {
    final mark = Image.asset('assets/brand/logo_mark.png', height: tile ? size * .72 : size, semanticLabel: 'TIFBOX');
    return Row(mainAxisSize: MainAxisSize.min, children: [
      if (tile) Container(width: size, height: size, alignment: Alignment.center, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(size * .28)), child: mark) else mark,
      if (wordmark) ...[SizedBox(width: size * .22), Image.asset('assets/brand/logo_word.png', height: size * .5, excludeFromSemantics: true)],
    ]);
  }
}
