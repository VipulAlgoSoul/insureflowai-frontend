import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// The logo tile, matching `.auth-logo` at the mobile breakpoint (52x52,
/// 16px radius, cyan glow).
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.size = 52});

  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.3),
        boxShadow: [
          BoxShadow(
            color: colors.accentCyan.withValues(alpha: 0.28),
            blurRadius: 34,
            spreadRadius: -12,
            offset: const Offset(0, 16),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Image.asset(
        'assets/images/insureflow_logo.png',
        width: size,
        height: size,
        fit: BoxFit.cover,
        // The web UI hides the <img> on error; do the equivalent rather than
        // showing Flutter's broken-image glyph.
        errorBuilder:
            (context, _, __) => Container(
              color: colors.primary,
              alignment: Alignment.center,
              child: Icon(
                Icons.shield_outlined,
                size: size * 0.55,
                color: Colors.white,
              ),
            ),
      ),
    );
  }
}

/// The wordmark "Insure**Flow**AI", with `Flow` in `--accent-blue` exactly as
/// `.brand-flow` does on the web.
class BrandWordmark extends StatelessWidget {
  const BrandWordmark({super.key, this.fontSize = 21});

  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final base = TextStyle(
      fontSize: fontSize,
      fontWeight: FontWeight.w700,
      color: colors.textMain,
      height: 1.1,
    );

    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: 'Insure', style: base),
          TextSpan(
            text: 'Flow',
            style: base.copyWith(color: colors.accentBlue),
          ),
          TextSpan(text: 'AI', style: base),
        ],
      ),
    );
  }
}

/// A bordered surface matching the mobile `.auth-panel` / `.auth-form-panel`
/// and the dashboard's card role: `--bg-card`, 1px `--border`, 24px radius.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 24,
    this.color,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? colors.bgCard,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: colors.border),
      ),
      child: child,
    );
  }
}
