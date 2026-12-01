import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../core/theme/app_colors.dart';

/// `.m-phone-inspections-card`.
///
/// Deliberately *not* a rounded card: on the phone the web UI strips the
/// background and radius and leaves only a hairline rule above and below, so
/// this reads as a divider-bounded band rather than a surface.
class InspectionsCard extends StatelessWidget {
  const InspectionsCard({
    super.key,
    required this.onOpen,
    this.hasPendingInspections = false,
  });

  final VoidCallback onOpen;

  /// Drives the same copy swap as the template's `{% if pending_inspections %}`.
  final bool hasPendingInspections;

  // .m-phone-inspections-card
  static const _topMargin = 29.0;
  static const _paddingVertical = 16.0;
  static const _paddingHorizontal = 14.0;
  static const _columnGap = 12.0;

  // .m-phone-inspections-card .m-phone-feature-icon
  static const _iconSize = 54.0;
  static const _iconRadius = 14.0;
  static const _glyphSize = 43.0;

  // .m-phone-feature-copy
  static const _copyGap = 2.0;
  static const _eyebrowFontSize = 8.8; // 0.55rem
  static const _eyebrowTracking = 0.704; // 0.08em
  static const _titleFontSize = 14.4; // 0.9rem
  static const _bodyFontSize = 9.92; // 0.62rem

  // .m-phone-inspections-card > a
  static const _openMinHeight = 38.0;
  static const _openInlinePadding = 10.0;
  static const _openGap = 6.0;
  static const _openRadius = 12.0;
  static const _openFontSize = 10.88; // 0.68rem

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hairline = BorderSide(color: colors.border);

    return Container(
      margin: const EdgeInsets.only(top: _topMargin),
      padding: const EdgeInsets.symmetric(
        vertical: _paddingVertical,
        horizontal: _paddingHorizontal,
      ),
      decoration: BoxDecoration(
        border: Border(top: hairline, bottom: hairline),
      ),
      child: Row(
        children: [
          Container(
            width: _iconSize,
            height: _iconSize,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.tileLilac,
              borderRadius: BorderRadius.circular(_iconRadius),
              border: Border.all(color: colors.tileBorder),
            ),
            child: SvgPicture.asset(
              'assets/icons/feature-inspections.svg',
              width: _glyphSize,
              height: _glyphSize,
            ),
          ),
          const SizedBox(width: _columnGap),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'VEHICLE REVIEW',
                  style: TextStyle(
                    color: colors.shellAccent,
                    fontSize: _eyebrowFontSize,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                    letterSpacing: _eyebrowTracking,
                  ),
                ),
                const SizedBox(height: _copyGap),
                Text(
                  'Inspections',
                  style: TextStyle(
                    color: colors.textMain,
                    fontSize: _titleFontSize,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: _copyGap),
                Text(
                  hasPendingInspections
                      ? 'Pending requests are ready for review.'
                      : 'Capture photos and manage inspection requests.',
                  style: TextStyle(
                    color: colors.textMuted,
                    fontSize: _bodyFontSize,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: _columnGap),
          InkWell(
            onTap: onOpen,
            borderRadius: BorderRadius.circular(_openRadius),
            child: Container(
              constraints: const BoxConstraints(minHeight: _openMinHeight),
              padding: const EdgeInsets.symmetric(
                horizontal: _openInlinePadding,
              ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(_openRadius),
                border: Border.all(color: colors.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Open',
                    style: TextStyle(
                      color: colors.textMain,
                      fontSize: _openFontSize,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: _openGap),
                  Icon(Icons.arrow_right_alt, size: 13, color: colors.textMain),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
