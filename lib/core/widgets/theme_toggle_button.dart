import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../theme/app_colors.dart';
import '../theme/theme_controller.dart';

/// Switches between the light and dark themes.
///
/// Mirrors the web shell's `.theme-toggle-btn` (`base.html`), including the
/// icon direction: it shows the theme you would *get* by tapping, not the one
/// you are in - a sun while dark, a moon while light, matching
/// `updateThemeIcons`.
class ThemeToggleButton extends StatelessWidget {
  const ThemeToggleButton({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.select<ThemeController, bool>((c) => c.isDark);

    return IconButton(
      onPressed: context.read<ThemeController>().toggle,
      tooltip: isDark ? 'Switch to light mode' : 'Switch to dark mode',
      visualDensity: VisualDensity.compact,
      icon: Icon(
        isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
        size: 21,
        color: colors.textMuted,
      ),
    );
  }
}
