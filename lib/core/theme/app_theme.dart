import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_colors.dart';

/// Status- and navigation-bar styling for a theme.
///
/// The system bars sit outside the Flutter theme, so without this a dark theme
/// gets dark icons on a dark status bar (invisible) and a light navigation bar
/// framing a dark page.
SystemUiOverlayStyle appSystemOverlayStyle(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final colors = dark ? AppColors.dark : AppColors.light;

  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    // `statusBarIconBrightness` is the Android spelling and `statusBarBrightness`
    // the iOS one; they are opposites by definition, not a copy-paste slip.
    statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
    statusBarBrightness: dark ? Brightness.dark : Brightness.light,
    systemNavigationBarColor: colors.bgMain,
    systemNavigationBarIconBrightness: dark
        ? Brightness.light
        : Brightness.dark,
  );
}

/// Corner radii from the CSS `--radius-*` scale.
class AppRadius {
  const AppRadius._();
  static const double badge = 12;
  static const double button = 16;
  static const double card = 24;
  static const double dialog = 28;
  static const double tile = 17; // .m-phone-tool-tile
  static const double input = 14;
}

class AppTheme {
  const AppTheme._();

  static ThemeData dark() => _build(AppColors.dark, Brightness.dark);
  static ThemeData light() => _build(AppColors.light, Brightness.light);

  static ThemeData _build(AppColors c, Brightness brightness) {
    final base = ThemeData(brightness: brightness, useMaterial3: true);

    return base.copyWith(
      extensions: <ThemeExtension<dynamic>>[c],
      scaffoldBackgroundColor: c.bgMain,
      canvasColor: c.bgMain,
      colorScheme: ColorScheme.fromSeed(
        seedColor: c.primary,
        brightness: brightness,
      ).copyWith(
        primary: c.primary,
        surface: c.bgCard,
        error: c.danger,
        onPrimary: Colors.white,
        onSurface: c.textMain,
      ),
      // "Segoe UI" is the web stack's first choice but is a Windows face and
      // is absent on Android/iOS, so there is no point bundling it. Leaving
      // fontFamily null uses each platform's own UI face (Roboto / SF), which
      // is what the CSS stack's own fallbacks resolve to on those platforms.
      textTheme: base.textTheme.apply(
        bodyColor: c.textMain,
        displayColor: c.textMain,
      ),
      dividerColor: c.border,
      iconTheme: IconThemeData(color: c.textMuted),
      appBarTheme: AppBarTheme(
        backgroundColor: c.bgNav,
        foregroundColor: c.textMain,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        // Pinned rather than left to Flutter's own guess from the app-bar
        // colour: any AppBar re-asserts this on build, so without it a toggle
        // would be undone the moment a screen with an app bar rebuilt.
        systemOverlayStyle: appSystemOverlayStyle(brightness),
      ),
      cardTheme: CardThemeData(
        color: c.bgCard,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: BorderSide(color: c.border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.inputBg,
        hintStyle: TextStyle(color: c.textMuted, fontSize: 14),
        labelStyle: TextStyle(color: c.textSecondary),
        prefixIconColor: c.textMuted,
        suffixIconColor: c.textMuted,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 16,
        ),
        border: _inputBorder(c.border),
        enabledBorder: _inputBorder(c.border),
        focusedBorder: _inputBorder(c.primary, width: 1.6),
        errorBorder: _inputBorder(c.danger),
        focusedErrorBorder: _inputBorder(c.danger, width: 1.6),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: c.primary,
          foregroundColor: Colors.white,
          disabledBackgroundColor: c.primary.withValues(alpha: 0.45),
          disabledForegroundColor: Colors.white70,
          elevation: 0,
          // .btn-primary-full { min-height: 52px } at the mobile breakpoint.
          minimumSize: const Size.fromHeight(52),
          textStyle: const TextStyle(
            fontSize: 15.5,
            fontWeight: FontWeight.w600,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.button),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: c.accentBlue),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: c.bgCardHover,
        contentTextStyle: TextStyle(color: c.textMain),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.badge),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: c.primary),
    );
  }

  static OutlineInputBorder _inputBorder(Color color, {double width = 1}) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.input),
      borderSide: BorderSide(color: color, width: width),
    );
  }
}
