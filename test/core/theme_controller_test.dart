import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insureflowai/core/theme/theme_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('ThemeController', () {
    test('defaults to light when nothing is stored', () async {
      SharedPreferences.setMockInitialValues({});
      final controller = ThemeController();
      await controller.load();

      // The web shell resolves a phone viewport to light; this app is always
      // a phone viewport, so that is the matching default.
      expect(controller.mode, ThemeMode.light);
      expect(controller.isDark, isFalse);
    });

    test('restores a stored dark choice', () async {
      SharedPreferences.setMockInitialValues({
        ThemeController.storageKey: 'dark',
      });
      final controller = ThemeController();
      await controller.load();

      expect(controller.mode, ThemeMode.dark);
    });

    test(
      'a value the web shell would never write falls back to light',
      () async {
        // `base.html` guards with `saved === 'light' || saved === 'dark'`, so a
        // stale or hand-edited value must not leave the app themeless.
        SharedPreferences.setMockInitialValues({
          ThemeController.storageKey: 'system',
        });
        final controller = ThemeController();
        await controller.load();

        expect(controller.mode, ThemeMode.light);
      },
    );

    test('toggle flips the mode and persists the web shell spelling', () async {
      SharedPreferences.setMockInitialValues({});
      final controller = ThemeController();
      await controller.load();

      await controller.toggle();
      expect(controller.mode, ThemeMode.dark);

      final prefs = await SharedPreferences.getInstance();
      // The literal string matters: the web side reads these exact values.
      expect(prefs.getString(ThemeController.storageKey), 'dark');

      await controller.toggle();
      expect(controller.mode, ThemeMode.light);
      expect(prefs.getString(ThemeController.storageKey), 'light');
    });

    test('a stored choice survives a fresh controller', () async {
      SharedPreferences.setMockInitialValues({});
      final first = ThemeController();
      await first.load();
      await first.toggle();

      final second = ThemeController();
      await second.load();
      expect(second.mode, ThemeMode.dark);
    });

    test('notifies listeners on a real change but not on a no-op', () async {
      SharedPreferences.setMockInitialValues({});
      final controller = ThemeController();
      await controller.load();

      var notifications = 0;
      controller.addListener(() => notifications++);

      await controller.setMode(ThemeMode.dark);
      expect(notifications, 1);

      // Re-selecting the current mode would otherwise rebuild the whole app
      // and write to disk for nothing.
      await controller.setMode(ThemeMode.dark);
      expect(notifications, 1);
    });
  });
}
