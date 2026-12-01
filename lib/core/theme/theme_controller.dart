import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Holds the chosen theme and persists it across launches.
///
/// Mirrors the web shell's contract in `apps/core/templates/base/base.html`:
/// the choice is stored under the key `ifa_theme` with the literal values
/// `'light'` / `'dark'`, and an unrecognised or absent value falls back to the
/// viewport default. The web shell resolves that default as
/// `readSavedTheme() || (isPhone ? 'light' : 'dark')`; this app is always a
/// phone viewport, so [_fallback] is light.
///
/// The theme is deliberately *not* synced to the server - the web side keeps it
/// in `localStorage`, so there is no user field to read and nothing for the
/// Django API to serve. Two devices can disagree, exactly as two browsers do.
class ThemeController extends ChangeNotifier {
  ThemeController();

  /// Same key the web shell writes, so the intent stays greppable across the
  /// two codebases. The stores are separate (`localStorage` vs
  /// `SharedPreferences`), so no value is actually shared between them.
  static const String storageKey = 'ifa_theme';

  static const ThemeMode _fallback = ThemeMode.light;

  ThemeMode _mode = _fallback;
  ThemeMode get mode => _mode;

  bool get isDark => _mode == ThemeMode.dark;

  /// Reads the stored choice. Called once at startup, before the first frame,
  /// so the app never paints the wrong theme and then corrects itself.
  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _mode = _decode(prefs.getString(storageKey));
    notifyListeners();
  }

  Future<void> toggle() => setMode(isDark ? ThemeMode.light : ThemeMode.dark);

  Future<void> setMode(ThemeMode mode) async {
    if (mode == _mode) return;
    _mode = mode;
    notifyListeners();

    // The in-memory switch is what the user is waiting on, so it happens
    // first; a failed write costs the preference next launch, not this frame.
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(storageKey, _encode(mode));
  }

  /// Anything other than the two values the web shell writes is treated as
  /// absent - same as its `saved === 'light' || saved === 'dark'` guard.
  static ThemeMode _decode(String? saved) => switch (saved) {
    'dark' => ThemeMode.dark,
    'light' => ThemeMode.light,
    _ => _fallback,
  };

  static String _encode(ThemeMode mode) =>
      mode == ThemeMode.dark ? 'dark' : 'light';
}
