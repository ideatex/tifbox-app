// TIFBOX design tokens: colours, type, spacing, corners, shadows and motion.
// Widgets read from here and never hard-code a value.
import 'package:flutter/material.dart';

/// Brand + Material 3 colour roles.
///
/// Coral acts, logo green reassures (prices per meal, veg, verified, done),
/// logo orange adds warmth in artwork. Pages are cream, cards are white, text
/// is navy ink so food photos stay the most colourful thing on screen.
abstract final class TColors {
  // Brand
  static const primary = Color(0xFFD23F2B); // Coral: actions, selection, prices
  static const primaryDeep = Color(0xFFAE2A1B); // gradient end
  static const onPrimary = Color(0xFFFFFFFF);
  static const primaryContainer = Color(0xFFF36C21); // Logo orange, artwork only
  static const onPrimaryContainer = Color(0xFFFFFFFF);
  static const secondary = Color(0xFF14702F); // Logo green
  static const secondaryContainer = Color(0xFFFCE1DB); // Blush: icon wells, tints
  static const onSecondaryContainer = Color(0xFF9A2616);
  static const amber = Color(0xFFFFF1C9); // tip gradient end
  static const tertiary = Color(0xFF2456C7);
  static const tertiaryContainer = Color(0xFFE2EAFD);

  // Ink (snackbars, pills on photos)
  static const espresso = Color(0xFF171A2B);
  static const onEspresso = Color(0xFFFFFFFF);
  static const inversePrimary = Color(0xFFFFE4DE); // text on the coral gradient
  static const inverseSuccess = Color(0xFF7BE0A0);
  static const inverseError = Color(0xFFFFB4AB);
  static const onDarkMuted = Color(0x8AFFFFFF);
  static const onDarkFaint = Color(0x3DFFFFFF);

  // Over photos
  static const scrim = Color(0xCC0D0F1A);
  static const photoScrim = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x000D0F1A), Color(0x660D0F1A), scrim], stops: [0, .45, 1]);
  static const topScrim = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x800D0F1A), Color(0x000D0F1A)]);
  static const contactShadow = Color(0x42000000);

  // Loading shimmer highlight
  static const shimmer = Color(0xFFFFFFFF);

  // Shown until map tiles arrive, and offline
  static const mapLand = Color(0xFFF1EEE8);
  static const mapBlock = Color(0xFFE6E2DA);
  static const mapPark = Color(0xFFD3E8CC);
  static const mapRoad = Color(0xFFFFFFFF);

  // Status
  static const success = Color(0xFF147A36);
  static const successContainer = Color(0xFFDDF4E4);
  static const warning = Color(0xFF8F5200);
  static const warningContainer = Color(0xFFFFEFD0);
  static const error = Color(0xFFB3182D);
  static const errorContainer = Color(0xFFFCDDE1);
  static const onErrorContainer = Color(0xFF8E0F22);
  static const nonVeg = Color(0xFFA5281B);

  static const primaryTint = Color(0xFFFFF4F1);
  static const successTint = Color(0xFFF1FBF4);

  // Disabled: solid, not see-through, so it reads the same on any background.
  static const disabled = Color(0xFFE9E8EE);
  static const onDisabled = Color(0xFF717587);

  /// Keyboard and switch-access focus ring.
  static const focus = Color(0xFF2456C7);

  /// Page background everywhere; cards and docked bars are [surface].
  static const canvas = Color(0xFFFFF5EB);

  static const surface = Color(0xFFFFFFFF);
  static const surfaceDim = Color(0xFFF6EBE0);
  static const surfaceLow = canvas;
  static const surfaceContainer = Color(0xFFF3F4FA); // quiet wells, tracks
  static const surfaceHigh = Color(0xFFE7E8F1);
  static const surfaceHighest = Color(0xFFDADCE8);

  // Content
  static const onSurface = Color(0xFF171A2B);
  static const onSurfaceVariant = Color(0xFF5B6073);
  static const outline = Color(0xFF6D7286);
  static const outlineVariant = Color(0xFFDCDEE9);
  static const hairline = Color(0xFFEBEAF0); // 1px card, field and control borders

  /// The trial card, live status and plan summary.
  static const brandGradient = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFDA4833), primaryDeep]);

  /// Tips that explain how something works.
  static const tipGradient = LinearGradient(colors: [secondaryContainer, amber]);
}

/// 4-pt spacing scale (gutter-* and page-margin from the web config).
abstract final class TSpace {
  static const xxs = 2.0;
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;
  static const page = 20.0; // horizontal page margin
  static const section = 28.0; // gap between home sections
  static const minTouch = 48.0; // Android minimum touch target
}

/// Four corner steps plus the pill. Pick by role, never by eye.
abstract final class TRadius {
  static const sm = 10.0; // tags, small thumbnails
  static const md = 16.0; // buttons, inputs, chips, images inside cards
  static const lg = 22.0; // cards, food photos
  static const xl = 30.0; // sheets, dialogs, hero panels
  static const full = 999.0; // chips, badges, segmented controls

  static BorderRadius get card => BorderRadius.circular(lg);
  static BorderRadius get pill => BorderRadius.circular(full);
}

/// Icon sizes, for [TIcons].
abstract final class TIcon {
  static const xs = 14.0; // inline with captions, badges
  static const sm = 16.0; // inline with body text, chips
  static const md = 20.0; // list tiles, buttons, header buttons
  static const lg = 23.0; // navigation, radio and checkbox marks
  static const xl = 32.0; // large icon wells
  static const xxl = 48.0; // hero icons: splash, map pin, rating stars
}

abstract final class TOpacity {
  /// Whole cards that cannot be chosen right now. Buttons, chips and fields
  /// use the solid [TColors.disabled] pair instead.
  static const disabled = .45;

  /// Anything tappable while the finger is on it.
  static const pressed = .8;
}

/// Three elevations. Everything else is flat with a hairline border.
abstract final class TShadow {
  /// Resting surfaces: cards, header buttons, search.
  static const soft = [BoxShadow(color: Color(0x0A171A2B), blurRadius: 16, offset: Offset(0, 4))];

  /// Floating over content: map controls.
  static const lifted = [BoxShadow(color: Color(0x2E171A2B), blurRadius: 20, offset: Offset(0, 8))];

  /// Docked to the bottom edge, cast upwards: navigation bar.
  static const up = [BoxShadow(color: Color(0x0F171A2B), blurRadius: 24, offset: Offset(0, -6))];
}

/// Motion tokens (transitionDuration / transitionTimingFunction on the web).
abstract final class TMotion {
  static const stateChange = Duration(milliseconds: 120);
  static const surfaceEnter = Duration(milliseconds: 280);
  static const surfaceExit = Duration(milliseconds: 160);
  static const emphasis = Duration(milliseconds: 420);
  static const shimmer = Duration(milliseconds: 1300);

  /// True when the user turned on "Remove animations" (Android) or
  /// "Reduce Motion" (iOS). Decorative motion must skip to its end state.
  static bool reduced(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// [d], or zero when motion is reduced.
  static Duration of(BuildContext context, Duration d) => reduced(context) ? Duration.zero : d;

  static const stateCurve = Curves.easeOut;
  static const enterCurve = Cubic(0.2, 0, 0, 1);
  static const exitCurve = Cubic(0.3, 0, 1, 1);
}

/// Type scale. Poppins everywhere: one friendly geometric voice, with weight
/// and colour doing the work that a second typeface used to do.
abstract final class TText {
  // Bundled (assets/fonts), so text renders offline with no swap.
  static const family = 'Poppins';
  // Arrows, stars and other scripts.
  static const fallback = ['Noto Sans'];

  static TextStyle _t(double size, double height, FontWeight w, [double ls = 0]) =>
      TextStyle(fontFamily: family, fontFamilyFallback: fallback, fontSize: size, height: height / size, letterSpacing: ls, fontWeight: w, color: TColors.onSurface);

  static final displayLg = _t(38, 46, FontWeight.w700, -0.8);
  static final display = _t(27, 35, FontWeight.w700, -0.5);
  static final headlineLg = _t(23, 30, FontWeight.w700, -0.4);
  static final headline = _t(19, 26, FontWeight.w700, -0.2);
  static final headlineSm = _t(17, 24, FontWeight.w600, -0.2);
  static final sectionTitle = _t(16, 23, FontWeight.w600, -0.1); // heading inside a card
  static final cardTitle = _t(15, 21, FontWeight.w600, -0.1);

  static final titleMd = _t(15, 21, FontWeight.w600);
  static final titleSm = _t(14, 20, FontWeight.w600);
  static final bodyLg = _t(14, 22, FontWeight.w400);
  static final body = _t(13, 20, FontWeight.w400);
  static final bodySm = _t(12, 18, FontWeight.w400);
  static final labelLg = _t(14, 20, FontWeight.w600);
  static final label = _t(12, 17, FontWeight.w600);

  /// Page section labels: "PICK A CATEGORY".
  static final overline = _t(12, 17, FontWeight.w600, 0.9);

  /// Captions and meta lines: timestamps, distances, step labels.
  static final caption = _t(11, 16, FontWeight.w500);

  /// Smallest allowed text (counters). Never go below 10 sp.
  static final micro = _t(10, 13, FontWeight.w700, 0.2);

  /// References and times: figures share one width, so columns line up.
  static final mono = _t(12, 17, FontWeight.w500).copyWith(color: TColors.onSurfaceVariant, fontFeatures: const [FontFeature.tabularFigures()]);
}

extension TextStyleX on TextStyle {
  /// Emphasis within a role: [strong] for prices and counts, [medium] for tags.
  TextStyle get strong => copyWith(fontWeight: FontWeight.w700);
  TextStyle get medium => copyWith(fontWeight: FontWeight.w600);
  TextStyle get muted => copyWith(color: TColors.onSurfaceVariant);
  TextStyle get onPrimary => copyWith(color: TColors.onPrimary);
  TextStyle get brand => copyWith(color: TColors.primary);
  TextStyle tint(Color c) => copyWith(color: c);
}

/// Rupee formatting with Indian digit grouping (₹1,590 · ₹12,40,000).
String rupees(num value) {
  final neg = value < 0;
  final s = value.abs().round().toString();
  String out;
  if (s.length <= 3) {
    out = s;
  } else {
    final last3 = s.substring(s.length - 3);
    var rest = s.substring(0, s.length - 3);
    final parts = <String>[];
    while (rest.length > 2) {
      parts.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) parts.insert(0, rest);
    out = '${parts.join(',')},$last3';
  }
  return '${neg ? '−' : ''}₹$out';
}
