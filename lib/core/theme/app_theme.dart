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
    systemNavigationBarIconBrightness:
        dark ? Brightness.light : Brightness.dark,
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
  static const double input = 12; // .modern-input
  static const double section = 18; // .floater-section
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
      // .mobile-top-bar: translucent white, a soft shadow instead of a rule.
      appBarTheme: AppBarTheme(
        backgroundColor: c.bgNav,
        foregroundColor: c.textMain,
        elevation: 0,
        scrolledUnderElevation: 2,
        shadowColor: const Color(0x14000000),
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        toolbarHeight: 64,
        titleTextStyle: TextStyle(
          color: c.textMain,
          fontSize: 18,
          fontWeight: FontWeight.w800,
        ),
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
        // .modern-input: 48px tall, 14px side padding.
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: _inputBorder(c.border),
        enabledBorder: _inputBorder(c.border),
        focusedBorder: _inputBorder(c.primary, width: 1.6),
        errorBorder: _inputBorder(c.danger),
        focusedErrorBorder: _inputBorder(c.danger, width: 1.6),
      ),
      // .btn-prime: the web's coral call to action (Next, Save quote,
      // Start a Quote), 48px, 14px corners, heavy label, coral glow.
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: c.shellAccent,
          foregroundColor: Colors.white,
          disabledBackgroundColor: c.shellAccent.withValues(alpha: 0.5),
          disabledForegroundColor: Colors.white,
          elevation: 4,
          shadowColor: c.shellAccent.withValues(alpha: 0.55),
          minimumSize: const Size.fromHeight(48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          textStyle: const TextStyle(
            fontSize: 15.2,
            fontWeight: FontWeight.w800,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: c.shellAccent.withValues(alpha: 0.64)),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: c.textMain,
          minimumSize: const Size(0, 44),
          textStyle: const TextStyle(
            fontSize: 14.08,
            fontWeight: FontWeight.w700,
          ),
          side: BorderSide(color: c.borderHover),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? c.shellAccent : null,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? c.shellAccent : null,
        ),
      ),
      switchTheme: SwitchThemeData(
        trackColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? c.shellAccent : null,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.bgCard,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: c.bgCard,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.section),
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
