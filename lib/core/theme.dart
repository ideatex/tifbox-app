import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'tokens.dart';

/// Material 3 theme built from TIFBOX tokens.
abstract final class TTheme {
  static ThemeData light() {
    const scheme = ColorScheme(
      brightness: Brightness.light,
      primary: TColors.primary,
      onPrimary: TColors.onPrimary,
      primaryContainer: TColors.primaryContainer,
      onPrimaryContainer: TColors.onPrimaryContainer,
      secondary: TColors.secondary,
      onSecondary: Colors.white,
      secondaryContainer: TColors.secondaryContainer,
      onSecondaryContainer: TColors.onSecondaryContainer,
      tertiary: TColors.tertiary,
      onTertiary: Colors.white,
      error: TColors.error,
      onError: Colors.white,
      errorContainer: TColors.errorContainer,
      onErrorContainer: TColors.onErrorContainer,
      surface: TColors.surface,
      onSurface: TColors.onSurface,
      onSurfaceVariant: TColors.onSurfaceVariant,
      surfaceDim: TColors.surfaceDim,
      surfaceBright: TColors.surface,
      surfaceContainerLowest: TColors.surface,
      surfaceContainerLow: TColors.surfaceLow,
      surfaceContainer: TColors.surfaceContainer,
      surfaceContainerHigh: TColors.surfaceHigh,
      surfaceContainerHighest: TColors.surfaceHighest,
      outline: TColors.outline,
      outlineVariant: TColors.outlineVariant,
      inverseSurface: TColors.espresso,
      onInverseSurface: Colors.white,
      inversePrimary: TColors.inversePrimary,
      shadow: TColors.onSurface,
      scrim: TColors.espressoDeep,
    );

    final textTheme = TextTheme(
      displayLarge: TText.displayLg,
      displayMedium: TText.display,
      headlineLarge: TText.headlineLg,
      headlineMedium: TText.headline,
      headlineSmall: TText.headlineSm,
      titleLarge: TText.sectionTitle,
      titleMedium: TText.titleMd,
      titleSmall: TText.titleSm,
      bodyLarge: TText.bodyLg,
      bodyMedium: TText.body,
      bodySmall: TText.bodySm,
      labelLarge: TText.labelLg,
      labelMedium: TText.label,
      labelSmall: TText.caption,
    );

    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(TRadius.md),
          borderSide: BorderSide(color: c, width: w),
        );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      textTheme: textTheme,
      scaffoldBackgroundColor: TColors.surfaceLow,
      splashFactory: InkSparkle.splashFactory,
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: TPageTransitions(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.windows: TPageTransitions(),
        TargetPlatform.macOS: TPageTransitions(),
        TargetPlatform.linux: TPageTransitions(),
      }),
      appBarTheme: AppBarTheme(
        backgroundColor: TColors.surfaceLow,
        surfaceTintColor: Colors.transparent,
        foregroundColor: TColors.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TText.headlineSm,
        systemOverlayStyle: SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent),
      ),
      cardTheme: CardThemeData(
        color: TColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: TRadius.card),
      ),
      focusColor: TColors.primary.withValues(alpha: .10),
      iconTheme: const IconThemeData(size: TIcon.lg, color: TColors.onSurface),
      dividerTheme: const DividerThemeData(color: TColors.hairline, thickness: 1, space: 1),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: WidgetStateColor.resolveWith((s) => s.contains(WidgetState.disabled) ? TColors.surfaceContainer : TColors.surface),
        contentPadding: const EdgeInsets.symmetric(horizontal: TSpace.lg, vertical: 15),
        hintStyle: TText.body.muted,
        labelStyle: TText.label.muted,
        floatingLabelStyle: TText.label.brand,
        prefixIconColor: TColors.onSurfaceVariant,
        suffixIconColor: TColors.onSurfaceVariant,
        border: border(TColors.outlineVariant),
        enabledBorder: border(TColors.outlineVariant),
        focusedBorder: border(TColors.primary, 1.6),
        disabledBorder: border(TColors.hairline),
        errorBorder: border(TColors.error),
        focusedErrorBorder: border(TColors.error, 1.6),
        errorStyle: TText.bodySm.tint(TColors.error),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: TColors.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: false,
        dragHandleColor: TColors.outlineVariant,
        dragHandleSize: Size(40, 4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(TRadius.xl))),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: TColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(TRadius.xl)),
        titleTextStyle: TText.headline,
        contentTextStyle: TText.body.muted,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: TColors.espresso,
        contentTextStyle: TText.titleSm.tint(Colors.white),
        actionTextColor: TColors.inversePrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(TRadius.lg)),
        elevation: 6,
        insetPadding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.lg),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 68,
        backgroundColor: TColors.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: TColors.secondaryContainer,
        elevation: 0,
        labelTextStyle: WidgetStateProperty.resolveWith((s) =>
            TText.label.tint(s.contains(WidgetState.selected) ? TColors.primary : TColors.onSurfaceVariant)),
        iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
            size: 24, color: s.contains(WidgetState.selected) ? TColors.primary : TColors.onSurfaceVariant)),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? TColors.surface : s.contains(WidgetState.selected) ? Colors.white : TColors.outline),
        trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? TColors.disabled : s.contains(WidgetState.selected) ? TColors.primary : TColors.surfaceHigh),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
        // Material pads the track by 4; ours ends on the card's own margin.
        padding: EdgeInsets.zero,
      ),
      sliderTheme: const SliderThemeData(
        activeTrackColor: TColors.primary,
        inactiveTrackColor: TColors.surfaceHigh,
        thumbColor: TColors.primary,
        overlayColor: TColors.hairline,
        trackHeight: 4,
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: TColors.primary,
        linearTrackColor: TColors.surfaceHigh,
        refreshBackgroundColor: TColors.surface,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: TColors.primary,
        unselectedLabelColor: TColors.onSurfaceVariant,
        labelStyle: TText.labelLg,
        unselectedLabelStyle: TText.labelLg,
        indicatorColor: TColors.primary,
        dividerColor: TColors.outlineVariant,
        indicatorSize: TabBarIndicatorSize.label,
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? TColors.primary : TColors.outline),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((s) => !s.contains(WidgetState.selected) ? Colors.transparent : s.contains(WidgetState.disabled) ? TColors.onDisabled : TColors.primary),
        side: const BorderSide(color: TColors.outline, width: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      ),
    );
  }
}

/// Shared-axis style transition: incoming page fades and slides 24px using
/// the `surface-enter` curve; outgoing page fades slightly.
class TPageTransitions extends PageTransitionsBuilder {
  const TPageTransitions();

  @override
  Duration get transitionDuration => TMotion.surfaceEnter + const Duration(milliseconds: 60);

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation,
      Animation<double> secondaryAnimation, Widget child) {
    // Reduced motion: a plain crossfade, no sliding.
    if (TMotion.reduced(context)) return FadeTransition(opacity: animation, child: child);
    final enter = CurvedAnimation(parent: animation, curve: TMotion.enterCurve, reverseCurve: TMotion.exitCurve);
    final exit = CurvedAnimation(parent: secondaryAnimation, curve: TMotion.enterCurve);
    return FadeTransition(
      opacity: Tween(begin: 1.0, end: 0.92).animate(exit),
      child: SlideTransition(
        position: Tween(begin: const Offset(0.06, 0), end: Offset.zero).animate(enter),
        child: FadeTransition(opacity: enter, child: child),
      ),
    );
  }
}
