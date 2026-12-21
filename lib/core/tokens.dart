// TIFBOX design tokens.
//
// Every value here is lifted from the TIFBOX web design system (the
// `tailwind.config` shipped with the website screens): colours, radii,
// spacing, type scale and motion. Widgets must read from these tokens and
// never hard-code a hex value or a magic number.
import 'package:flutter/material.dart';

/// Brand + Material 3 colour roles (light scheme is the primary experience).
abstract final class TColors {
  // Brand
  static const primary = Color(0xFFA23700); // Terracotta (CTA, links)
  static const onPrimary = Color(0xFFFFFFFF);
  static const primaryContainer = Color(0xFFC84B0F); // Logo orange
  static const onPrimaryContainer = Color(0xFFFFFFFF);
  static const secondary = Color(0xFF8F4C31);
  static const secondaryContainer = Color(0xFFFFDBCE); // Peach highlight
  static const onSecondaryContainer = Color(0xFF5A1B00);
  static const tertiary = Color(0xFF005BB0); // Information, offers in Alerts
  static const tertiaryContainer = Color(0xFFDDE9FB);

  // Espresso (dark hero surfaces, pills on photos)
  static const espresso = Color(0xFF251208);
  static const espressoGlow = Color(0xFF4A2511);
  static const espressoDeep = Color(0xFF1C110C);
  static const onEspresso = Color(0xFFFFFFFF);
  static const inversePrimary = Color(0xFFFFB59A);
  static const inverseSuccess = Color(0xFF7BD3A0); // snackbar icons
  static const inverseError = Color(0xFFFFB4AB);
  static const onDarkMuted = Color(0x8AFFFFFF); // idle page dots
  static const onDarkFaint = Color(0x24FFFFFF); // dividers, progress tracks

  // Over photos
  static const scrim = Color(0x99000000);
  static const photoScrim = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00000000), scrim]);
  static const contactShadow = Color(0x42000000); // under the map pin

  // Loading shimmer highlight
  static const shimmer = Color(0xFFFFF8F4);

  // Map canvas (until the real map view replaces it)
  static const mapLand = Color(0xFFF2EBE4);
  static const mapBlock = Color(0xFFE9DFD6);
  static const mapPark = Color(0xFFD7E8CF);
  static const mapRoad = Color(0xFFFFD9B8);

  // Status
  static const success = Color(0xFF1E7A46); // Verified, veg, rating, done
  static const successContainer = Color(0xFFDCF1E3);
  static const warning = Color(0xFF9A4A00); // On hold, scheduled
  static const warningContainer = Color(0xFFFFE6CC);
  static const error = Color(0xFFBA1A1A);
  static const errorContainer = Color(0xFFFFDAD6);
  static const onErrorContainer = Color(0xFF93000A);
  static const nonVeg = Color(0xFFB3261E);

  // Faint tints: a selected or unread card, an applied offer.
  static const primaryTint = Color(0xFFFFF7F3);
  static const successTint = Color(0xFFF2FAF5);

  // Disabled: solid, not see-through, so it reads the same on any background.
  static const disabled = Color(0xFFEFE2DA);
  static const onDisabled = Color(0xFF8C7167);

  /// Keyboard and switch-access focus ring.
  static const focus = Color(0xFF005BB0);

  // Canvas: white where customers browse food (photos and prices pop), the
  // cream [surfaceLow] where cards group a task (cart, checkout, account).
  static const canvas = Color(0xFFFFFFFF);

  // Surfaces (warm cream ladder)
  static const surface = Color(0xFFFFFFFF); // container-lowest: cards
  static const surfaceDim = Color(0xFFF3EAE4);
  static const surfaceLow = Color(0xFFFAF5F2); // page background
  static const surfaceContainer = Color(0xFFF5ECE6); // chips, icon wells
  static const surfaceHigh = Color(0xFFEFE2DA);
  static const surfaceHighest = Color(0xFFE8D7CE);
  static const surfaceVariant = Color(0xFFFFEDE7);

  // Content
  static const onSurface = Color(0xFF251914);
  static const onSurfaceVariant = Color(0xFF594139);
  static const outline = Color(0xFF8C7167);
  static const outlineVariant = Color(0xFFE6D8D1);
  static const hairline = Color(0xFFEFE5DF); // 1px card, field and control borders

  // Dark scheme (splash + optional dark mode)
  static const darkBackground = Color(0xFF1C110C);
  static const darkSurfaceHighest = Color(0xFF40312C);
  static const darkOnSurface = Color(0xFFF6DDD5);
  static const darkOnSurfaceVariant = Color(0xFFE0BFB4);

  /// `radial-gradient(circle at top right, #4A2511, #1C110C)` from the web hero.
  static const espressoGradient = RadialGradient(
    center: Alignment.topRight,
    radius: 1.4,
    colors: [espressoGlow, espressoDeep],
  );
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
  static const sm = 8.0; // rating block, ADD button, small thumbnails
  static const md = 12.0; // buttons, inputs, search, images inside cards
  static const lg = 16.0; // cards, food photos
  static const xl = 24.0; // sheets, dialogs, hero panels
  static const full = 999.0; // chips, badges, segmented controls

  static BorderRadius get card => BorderRadius.circular(lg);
  static BorderRadius get pill => BorderRadius.circular(full);
}

/// Icon sizes. Material Symbols "rounded" is the only icon style in the app.
abstract final class TIcon {
  static const xs = 14.0; // inline with captions, badges
  static const sm = 16.0; // inline with body text, chips
  static const md = 20.0; // list tiles, buttons, header buttons
  static const lg = 24.0; // navigation, radio and checkbox marks
  static const xl = 32.0; // large icon wells
  static const xxl = 48.0; // hero icons: splash, map pin, rating stars
}

abstract final class TOpacity {
  /// Whole cards that cannot be chosen right now. Buttons, chips and fields
  /// use the solid [TColors.disabled] pair instead.
  static const disabled = .45;
}

/// Three elevations. Everything else is flat with a hairline border.
abstract final class TShadow {
  /// Resting surfaces: cards, header buttons, search.
  static const soft = [BoxShadow(color: Color(0x0D251914), blurRadius: 12, offset: Offset(0, 2))];

  /// Floating over content: ADD on a photo, cart bar, map controls.
  static const lifted = [BoxShadow(color: Color(0x24251914), blurRadius: 12, offset: Offset(0, 4))];

  /// Docked to the bottom edge, cast upwards: navigation bar.
  static const up = [BoxShadow(color: Color(0x12251914), blurRadius: 18, offset: Offset(0, -4))];
}

/// Motion tokens (transitionDuration / transitionTimingFunction on the web).
abstract final class TMotion {
  static const stateChange = Duration(milliseconds: 120);
  static const surfaceEnter = Duration(milliseconds: 240);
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

/// Type scale. Display/Headline use Radio Canada Big, everything else Red Hat
/// Text, numbers/timestamps use Source Code Pro (as on the website).
abstract final class TText {
  // Fonts are bundled (assets/fonts) so text renders offline with no swap.
  static const rcbFamily = 'Radio Canada Big';
  static const rhtFamily = 'Red Hat Text';
  static const monoFamily = 'Source Code Pro';
  // The brand fonts have no ₹ glyph; Noto Sans supplies it everywhere.
  static const fallback = ['Noto Sans'];

  static TextStyle _rcb(double size, double height, double ls, FontWeight w) =>
      TextStyle(fontFamily: rcbFamily, fontFamilyFallback: fallback, fontSize: size, height: height / size, letterSpacing: ls, fontWeight: w, color: TColors.onSurface);
  static TextStyle _rht(double size, double height, double ls, FontWeight w) =>
      TextStyle(fontFamily: rhtFamily, fontFamilyFallback: fallback, fontSize: size, height: height / size, letterSpacing: ls, fontWeight: w, color: TColors.onSurface);

  static final displayLg = _rcb(36, 42, -0.75, FontWeight.w700);
  static final display = _rcb(28, 34, -0.5, FontWeight.w700); // display-lg-mobile
  static final headlineLg = _rcb(24, 30, -0.3, FontWeight.w700); // headline-lg-mobile
  static final headline = _rcb(20, 26, -0.2, FontWeight.w700); // headline-md
  static final headlineSm = _rcb(18, 24, -0.15, FontWeight.w600);
  static final sectionTitle = _rcb(16, 22, 0, FontWeight.w600); // font-headline text-title-lg
  static final cardTitle = _rcb(15, 20, 0, FontWeight.w600); // font-headline text-title-md

  static final titleMd = _rht(15, 20, 0, FontWeight.w600);
  static final titleSm = _rht(14, 18, 0, FontWeight.w600);
  static final bodyLg = _rht(15, 22, 0, FontWeight.w400);
  static final body = _rht(14, 20, 0, FontWeight.w400);
  static final bodySm = _rht(12, 16, 0.1, FontWeight.w500);
  static final labelLg = _rht(14, 18, 0.1, FontWeight.w600);
  static final label = _rht(12, 16, 0.2, FontWeight.w600);
  static final overline = _rht(11, 14, 0.8, FontWeight.w700);

  /// Captions and meta lines: timestamps, distances, "from", step labels.
  static final caption = _rht(11, 14, 0.2, FontWeight.w500);

  /// Smallest allowed text (counters, nav labels). Never go below 10 sp.
  static final micro = _rht(10, 12, 0.3, FontWeight.w700);

  static const mono = TextStyle(fontFamily: monoFamily, fontFamilyFallback: fallback, fontSize: 12, height: 16 / 12, letterSpacing: 0.4, fontWeight: FontWeight.w600, color: TColors.onSurfaceVariant);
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
