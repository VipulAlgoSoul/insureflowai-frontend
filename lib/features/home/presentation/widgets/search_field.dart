import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// `.m-search-container`.
///
/// On the phone the web UI gives this `order: -1`, which lifts it above the
/// quote hero even though it sits after it in the DOM — hence it is the first
/// thing the home screen builds.
///
/// It is a three-column pill (glyph / field / filter button) rather than a
/// Material `TextField`, so the decoration is drawn here instead of coming
/// from `inputDecorationTheme`.
class SearchField extends StatelessWidget {
  const SearchField({
    super.key,
    required this.controller,
    this.onSubmitted,
    this.onFilterTap,
  });

  final TextEditingController controller;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onFilterTap;

  static const _minHeight = 54.0;
  static const _radius = 16.0;
  static const _paddingLeft = 18.0;
  static const _paddingRight = 8.0;
  static const _columnGap = 8.0;

  static const _glyphColumn = 24.0;
  static const _glyphSize = 16.8; // 1.05rem

  static const _inputFontSize = 11.52; // 0.72rem
  static const _inputLineHeight = 1.1;

  static const _buttonWidth = 42.0;
  static const _buttonHeight = 40.0;
  static const _buttonGlyphSize = 17.92; // 1.12rem

  /// A literal in `dashboard.css:3345`, identical in both themes.
  static const _buttonColor = Color(0xFF5F6E82);

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      constraints: const BoxConstraints(minHeight: _minHeight),
      padding: const EdgeInsets.only(left: _paddingLeft, right: _paddingRight),
      decoration: BoxDecoration(
        color: colors.searchBg,
        borderRadius: BorderRadius.circular(_radius),
        border: Border.all(color: colors.searchBorder),
        boxShadow:
            isDark
                // --shadow-soft
                ? const [
                  BoxShadow(
                    color: Color(0x29000000),
                    offset: Offset(0, 1),
                    blurRadius: 2,
                  ),
                  BoxShadow(
                    color: Color(0x8C000000),
                    offset: Offset(0, 10),
                    blurRadius: 28,
                    spreadRadius: -18,
                  ),
                ]
                // dashboard.css:3513 — 0 12px 28px rgba(15, 23, 42, 0.06)
                : const [
                  BoxShadow(
                    color: Color(0x0F0F172A),
                    offset: Offset(0, 12),
                    blurRadius: 28,
                  ),
                ],
      ),
      child: Row(
        children: [
          SizedBox(
            width: _glyphColumn,
            child: Icon(
              Icons.search,
              size: _glyphSize,
              color: colors.textMuted,
            ),
          ),
          const SizedBox(width: _columnGap),
          Expanded(
            child: TextField(
              controller: controller,
              onSubmitted: onSubmitted,
              textInputAction: TextInputAction.search,
              style: TextStyle(
                color: colors.textMain,
                fontSize: _inputFontSize,
                height: _inputLineHeight,
              ),
              // The pill already draws the fill and border, so the field
              // itself has to be fully transparent and unpadded.
              decoration: InputDecoration(
                isDense: true,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.zero,
                hintText: 'Search customer, policy reference, quote...',
                hintStyle: TextStyle(
                  color: colors.textMuted,
                  fontSize: _inputFontSize,
                  height: _inputLineHeight,
                ),
              ),
            ),
          ),
          const SizedBox(width: _columnGap),
          InkWell(
            onTap: onFilterTap,
            child: Container(
              width: _buttonWidth,
              height: _buttonHeight,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                border: Border(left: BorderSide(color: colors.border)),
              ),
              child: const Icon(
                Icons.tune,
                size: _buttonGlyphSize,
                color: _buttonColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
