import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// LashwanaAI's own accent (the mock's indigo), set against the app's coral
/// so the assistant reads as one thing wherever it appears. Surfaces still
/// come from [AppColors], so dark mode works.
class LashwanaBrand {
  const LashwanaBrand._();

  static const indigo = Color(0xFF4338CA);
  static const indigoInk = Color(0xFF3730A3);
  static const indigoDeep = Color(0xFF1E1B4B);
  static const indigoBorder = Color(0xFFC7D2FE);
  static const indigoMuted = Color(0xFFC7D2FE);
  static const online = Color(0xFF16A34A);
  static const badge = Color(0xFFE0443B);

  static bool _dark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  /// Chip / soft-button fill.
  static Color soft(BuildContext context) =>
      _dark(context) ? const Color(0xFF2B2A55) : const Color(0xFFEEF2FF);

  static Color softBorder(BuildContext context) =>
      _dark(context) ? const Color(0xFF4338CA) : indigoBorder;

  static Color softInk(BuildContext context) =>
      _dark(context) ? const Color(0xFFC7D2FE) : indigoInk;

  static Color panel(BuildContext context) => context.colors.bgSurface;

  static Color messagesBg(BuildContext context) =>
      _dark(context) ? context.colors.bgMain : const Color(0xFFFAFAFB);

  static Color bubble(BuildContext context) => context.colors.bgCard;

  static Color inset(BuildContext context) =>
      _dark(context) ? context.colors.bgControl : const Color(0xFFF9FAFB);

  static ({Color fg, Color bg}) tone(BuildContext context, String tone) {
    final dark = _dark(context);
    return switch (tone) {
      'warning' => (
        fg: dark ? const Color(0xFFFBBF24) : const Color(0xFFB45309),
        bg: dark ? const Color(0x33F59E0B) : const Color(0xFFFEF3E2),
      ),
      'danger' => (
        fg: dark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C),
        bg: dark ? const Color(0x33EF4444) : const Color(0xFFFDECEA),
      ),
      'success' => (
        fg: dark ? const Color(0xFF86EFAC) : const Color(0xFF15803D),
        bg: dark ? const Color(0x3322C55E) : const Color(0xFFE9F6EE),
      ),
      _ => (fg: softInk(context), bg: soft(context)),
    };
  }
}

/// The sparkle mark on the button, the header and the minimised bar.
class LashwanaMark extends StatelessWidget {
  const LashwanaMark({super.key, this.size = 40, this.radius = 14});

  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: LashwanaBrand.indigo,
      borderRadius: BorderRadius.circular(radius),
    ),
    child: Icon(Icons.auto_awesome, color: Colors.white, size: size * 0.55),
  );
}
