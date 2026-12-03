import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/dashboard_tool.dart';

/// Metrics transcribed from `dashboard.css`'s `@media (max-width: 480px)`
/// block, where `1rem == 16px` (nothing overrides the root font size).
///
/// Named so each value can be traced back to the declaration it came from.
class _Spec {
  const _Spec._();

  // .m-phone-tools-flow
  static const flowTopMargin = 10.0;
  static const flowInlinePadding = 1.0;

  // .m-phone-tools-heading / h3
  static const headingBottomMargin = 19.0;
  static const headingInlineMargin = 1.0;
  static const headingFontSize = 19.2; // 1.2rem
  static const headingLineHeight = 1.2;

  // .m-phone-tools-grid
  static const gridInlinePadding = 8.0;
  static const columnGap = 11.0;
  static const rowGap = 25.0;
  static const columns = 4;

  // .m-phone-tool
  static const tileLabelGap = 9.0;

  // .m-phone-tool-tile
  static const tileSize = 60.0;
  static const tileRadius = 14.0;
  static const tileBorderWidth = 1.0;
  static const glyphSize = 43.0;

  // .m-phone-tool-label
  static const labelFontSize = 11.84; // 0.74rem
  static const labelLineHeight = 1.32;
  static const labelMinHeightEm = 2.65;
  static const labelMinHeight = labelFontSize * labelMinHeightEm;

  // .m-phone-more-tools
  static const moreTopMargin = 28.0;
  static const moreGridTopMargin = 28.0;
  static const moreGridBottomPadding = 8.0;

  // .m-phone-more-tools summary
  static const summaryMinHeight = 46.0;
  static const summaryInlinePadding = 22.0;
  static const summaryGap = 12.0;
  static const summaryBorderWidth = 1.5;
  static const summaryRadius = 16.0;
  static const summaryFontSize = 12.8; // 0.8rem
  static const summaryIconSize = 12.0; // 0.75rem
  static const summaryAnimation = Duration(milliseconds: 160);
}

/// The phone dashboard's "All Tools" section — `.m-phone-tools-flow`.
///
/// Mirrors the `<details class="m-phone-more-tools">` disclosure: the primary
/// tiles are always shown, the rest sit behind a centred "View all tools" pill.
class ToolsGrid extends StatefulWidget {
  const ToolsGrid({
    super.key,
    required this.primary,
    required this.secondary,
    required this.onToolTap,
  });

  final List<DashboardTool> primary;
  final List<DashboardTool> secondary;
  final ValueChanged<DashboardTool> onToolTap;

  @override
  State<ToolsGrid> createState() => _ToolsGridState();
}

class _ToolsGridState extends State<ToolsGrid> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Padding(
      padding: const EdgeInsets.only(
        top: _Spec.flowTopMargin,
        left: _Spec.flowInlinePadding,
        right: _Spec.flowInlinePadding,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(
              left: _Spec.headingInlineMargin,
              right: _Spec.headingInlineMargin,
              bottom: _Spec.headingBottomMargin,
            ),
            child: Text(
              'All Tools',
              style: TextStyle(
                color: colors.textMain,
                fontSize: _Spec.headingFontSize,
                fontWeight: FontWeight.w700,
                height: _Spec.headingLineHeight,
              ),
            ),
          ),
          _ToolTileGrid(tools: widget.primary, onToolTap: widget.onToolTap),
          if (widget.secondary.isNotEmpty) ...[
            const SizedBox(height: _Spec.moreTopMargin),
            _MoreToolsSummary(
              open: _open,
              onTap: () => setState(() => _open = !_open),
            ),
            AnimatedSize(
              duration: _Spec.summaryAnimation,
              curve: Curves.easeOut,
              alignment: Alignment.topCenter,
              child:
                  _open
                      ? Padding(
                        padding: const EdgeInsets.only(
                          top: _Spec.moreGridTopMargin,
                          bottom: _Spec.moreGridBottomPadding,
                        ),
                        child: _ToolTileGrid(
                          tools: widget.secondary,
                          onToolTap: widget.onToolTap,
                        ),
                      )
                      : const SizedBox(width: double.infinity),
            ),
          ],
        ],
      ),
    );
  }
}

/// `.m-phone-tools-grid` — four equal columns with independent column and row
/// gaps and content-driven row heights, which is why this is laid out as rows
/// of [Expanded] cells rather than a [GridView].
class _ToolTileGrid extends StatelessWidget {
  const _ToolTileGrid({required this.tools, required this.onToolTap});

  final List<DashboardTool> tools;
  final ValueChanged<DashboardTool> onToolTap;

  @override
  Widget build(BuildContext context) {
    final rows = <List<DashboardTool>>[];
    for (var i = 0; i < tools.length; i += _Spec.columns) {
      rows.add(tools.sublist(i, (i + _Spec.columns).clamp(0, tools.length)));
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: _Spec.gridInlinePadding),
      child: Column(
        children: [
          for (var r = 0; r < rows.length; r++) ...[
            if (r > 0) const SizedBox(height: _Spec.rowGap),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var c = 0; c < _Spec.columns; c++) ...[
                  if (c > 0) const SizedBox(width: _Spec.columnGap),
                  Expanded(
                    child:
                        c < rows[r].length
                            // The last row is left-aligned, matching how a CSS
                            // grid leaves trailing columns empty.
                            ? _ToolTile(
                              tool: rows[r][c],
                              onTap: () => onToolTap(rows[r][c]),
                            )
                            : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// A single `a.m-phone-tool`: tinted 60x60 tile over a two-line label.
class _ToolTile extends StatelessWidget {
  const _ToolTile({required this.tool, required this.onTap});

  final DashboardTool tool;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(_Spec.tileRadius),
      child: Column(
        children: [
          Container(
            width: _Spec.tileSize,
            height: _Spec.tileSize,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.tileBackgrounds[tool.tint.index],
              borderRadius: BorderRadius.circular(_Spec.tileRadius),
              border: Border.all(
                color: colors.tileBorder,
                width: _Spec.tileBorderWidth,
              ),
            ),
            // The sprite symbols are full-colour illustrations, so they are
            // drawn as authored — no ColorFilter.
            child: SvgPicture.asset(
              tool.assetPath,
              width: _Spec.glyphSize,
              height: _Spec.glyphSize,
            ),
          ),
          const SizedBox(height: _Spec.tileLabelGap),
          ConstrainedBox(
            // `min-height: 2.65em` reserves two lines so tiles in a row keep
            // a common baseline even when only one label wraps.
            constraints: const BoxConstraints(minHeight: _Spec.labelMinHeight),
            child: LayoutBuilder(
              builder: (context, box) {
                final style = _fitLongestWord(
                  context,
                  tool.label,
                  box.maxWidth,
                  TextStyle(
                    color: colors.toolLabel,
                    fontSize: _Spec.labelFontSize,
                    fontWeight: FontWeight.w500,
                    height: _Spec.labelLineHeight,
                  ),
                );
                return Text(
                  tool.label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: style,
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// [style], made just small enough that the longest word of [text] fits in
/// [maxWidth]. A tile is narrow, so on a small phone or with a large font a
/// word such as "Calculators" would otherwise break mid-word.
TextStyle _fitLongestWord(
  BuildContext context,
  String text,
  double maxWidth,
  TextStyle style,
) {
  if (!maxWidth.isFinite) return style;
  // Measure in the font the Text will really use (the theme's).
  style = DefaultTextStyle.of(context).style.merge(style);
  final scaler = MediaQuery.textScalerOf(context);
  var widest = 0.0;
  for (final word in text.split(RegExp(r'\s+'))) {
    final painter = TextPainter(
      text: TextSpan(text: word, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    if (painter.width > widest) widest = painter.width;
    painter.dispose();
  }
  if (widest <= maxWidth) return style;
  // A hair under the exact ratio, so rounding never tips it over.
  return style.copyWith(fontSize: style.fontSize! * (maxWidth / widest) * 0.98);
}

/// `.m-phone-more-tools summary` — a centred, outlined pill sized to its
/// content, with the arrow rotating 180° once open.
class _MoreToolsSummary extends StatelessWidget {
  const _MoreToolsSummary({required this.open, required this.onTap});

  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Align(
      alignment: Alignment.center,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(_Spec.summaryRadius),
        child: Container(
          constraints: const BoxConstraints(minHeight: _Spec.summaryMinHeight),
          padding: const EdgeInsets.symmetric(
            horizontal: _Spec.summaryInlinePadding,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(_Spec.summaryRadius),
            border: Border.all(
              color: colors.moreToolsBorder,
              width: _Spec.summaryBorderWidth,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                open ? 'Show fewer tools' : 'View all tools',
                style: TextStyle(
                  color: colors.moreToolsBorder,
                  fontSize: _Spec.summaryFontSize,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(width: _Spec.summaryGap),
              AnimatedRotation(
                turns: open ? 0.5 : 0,
                duration: _Spec.summaryAnimation,
                curve: Curves.easeOut,
                child: Icon(
                  Icons.arrow_right_alt,
                  size: _Spec.summaryIconSize,
                  color: colors.moreToolsBorder,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
