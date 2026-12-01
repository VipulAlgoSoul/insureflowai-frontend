import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../core/theme/app_colors.dart';

/// `.m-whatsapp-hub`.
///
/// The phone block repaints this flat (`!important` background, border and
/// radius), so none of the gradient treatment from the ≤768px layer survives.
/// The Font Awesome WhatsApp glyph is hidden on phone and the 52px
/// `#feature-whatsapp` illustration takes its place.
class WhatsappHub extends StatelessWidget {
  const WhatsappHub({super.key});

  static const _topMargin = 15.0;
  static const _minHeight = 116.0;
  static const _radius = 15.0;
  static const _paddingVertical = 15.0;
  static const _paddingHorizontal = 14.0;

  /// Between the copy block and the trailing pill.
  static const _gap = 14.0;

  /// `.m-wa-left` — between the illustration and the text.
  static const _leftGap = 12.0;
  static const _illustrationSize = 52.0;

  static const _titleFontSize = 16.32; // 1.02rem
  static const _bodyFontSize = 12.8; // 0.8rem
  static const _bodyTopMargin = 6.0;
  static const _bodyMaxWidth = 180.0;

  static const _pillPaddingVertical = 10.0;
  static const _pillPaddingHorizontal = 14.0;
  static const _pillRadius = 12.0;
  static const _pillFontSize = 12.48; // 0.78rem

  /// The template sets `style="opacity: 0.55"` inline on the pill.
  static const _pillOpacity = 0.55;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      margin: const EdgeInsets.only(top: _topMargin),
      constraints: const BoxConstraints(minHeight: _minHeight),
      padding: const EdgeInsets.symmetric(
        vertical: _paddingVertical,
        horizontal: _paddingHorizontal,
      ),
      decoration: BoxDecoration(
        color: colors.whatsappBg,
        borderRadius: BorderRadius.circular(_radius),
        border: Border.all(color: colors.whatsappBorder),
      ),
      child: Row(
        children: [
          SvgPicture.asset(
            'assets/icons/feature-whatsapp.svg',
            width: _illustrationSize,
            height: _illustrationSize,
          ),
          const SizedBox(width: _leftGap),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'WhatsApp Campaign Hub',
                  style: TextStyle(
                    color: colors.textMain,
                    fontSize: _titleFontSize,
                    fontWeight: FontWeight.w900,
                    height: 1.1,
                  ),
                ),
                const SizedBox(height: _bodyTopMargin),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: _bodyMaxWidth),
                  child: Text(
                    'Interact with your customers directly via WhatsApp '
                    'campaigns. Coming soon.',
                    style: TextStyle(
                      color: colors.textMuted,
                      fontSize: _bodyFontSize,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: _gap),
          Opacity(
            opacity: _pillOpacity,
            child: Container(
              padding: const EdgeInsets.symmetric(
                vertical: _pillPaddingVertical,
                horizontal: _pillPaddingHorizontal,
              ),
              decoration: BoxDecoration(
                // --success-bg / --success-border, whose alphas differ between
                // the two themes over the same base hue.
                color: colors.success.withValues(alpha: isDark ? 0.12 : 0.08),
                borderRadius: BorderRadius.circular(_pillRadius),
                border: Border.all(
                  color: colors.success.withValues(alpha: isDark ? 0.25 : 0.20),
                ),
              ),
              child: Text(
                'Coming Soon',
                style: TextStyle(
                  color: colors.success,
                  fontSize: _pillFontSize,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
