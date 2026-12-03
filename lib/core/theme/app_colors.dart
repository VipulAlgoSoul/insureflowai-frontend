import 'package:flutter/material.dart';

/// The design tokens from the Django side, transcribed.
///
/// Source of truth is `apps/core/static/core/css/style.css` (`:root` for dark,
/// `[data-theme="light"]` for light) plus the mobile tile tints in
/// `apps/dashboard/static/dashboard/css/dashboard.css`. Values are copied
/// deliberately rather than approximated so the app and the mobile web UI
/// render the same brand. If a token changes there, change it here.
///
/// The web shell boots a phone-width viewport to *light*
/// (`readSavedTheme() || (isPhone ? 'light' : 'dark')`), so [light] is this
/// app's default and [dark] is what a theme toggle would switch to.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.bgMain,
    required this.bgSurface,
    required this.bgCard,
    required this.bgCardHover,
    required this.bgControl,
    required this.bgNav,
    required this.inputBg,
    required this.textMain,
    required this.textMuted,
    required this.textSecondary,
    required this.border,
    required this.borderHover,
    required this.primary,
    required this.primaryHover,
    required this.accentCyan,
    required this.accentBlue,
    required this.shellAccent,
    required this.success,
    required this.warning,
    required this.danger,
    required this.info,
    required this.tileCoral,
    required this.tileLilac,
    required this.tileMint,
    required this.tileBlue,
    required this.tilePeach,
    required this.tileIconCoral,
    required this.tileIconLilac,
    required this.tileIconMint,
    required this.tileIconBlue,
    required this.tileIconPeach,
    required this.tileBorder,
    required this.toolLabel,
    required this.moreToolsBorder,
    required this.whatsappBg,
    required this.whatsappBorder,
    required this.newsCardBg,
    required this.navBg,
    required this.navBorder,
    required this.navItem,
    required this.navItemActive,
    required this.navActivePill,
    required this.searchBg,
    required this.searchBorder,
  });

  final Color bgMain;
  final Color bgSurface;
  final Color bgCard;
  final Color bgCardHover;
  final Color bgControl;
  final Color bgNav;
  final Color inputBg;

  final Color textMain;
  final Color textMuted;
  final Color textSecondary;

  final Color border;
  final Color borderHover;

  final Color primary;
  final Color primaryHover;
  final Color accentCyan;
  final Color accentBlue;
  final Color shellAccent;

  final Color success;
  final Color warning;
  final Color danger;
  final Color info;

  /// Tool-tile backgrounds, matching `.m-phone-tool-tile.tile-*`.
  final Color tileCoral;
  final Color tileLilac;
  final Color tileMint;
  final Color tileBlue;
  final Color tilePeach;

  /// Glyph colour to sit on the matching tile background. The web UI leans on
  /// inherited `currentColor` from an SVG sprite; Flutter needs it explicit.
  final Color tileIconCoral;
  final Color tileIconLilac;
  final Color tileIconMint;
  final Color tileIconBlue;
  final Color tileIconPeach;

  /// Hairline around a tool tile — `.m-phone-tool-tile`'s own border, which is
  /// much fainter than `--border-color`.
  final Color tileBorder;

  /// `.m-phone-tool-label`, which overrides `--text-primary` with a literal.
  final Color toolLabel;

  /// `.m-phone-more-tools summary` border and label.
  final Color moreToolsBorder;

  /// `.m-whatsapp-hub`, which the phone block repaints entirely.
  final Color whatsappBg;
  final Color whatsappBorder;

  /// `.m-news-item-card` background.
  final Color newsCardBg;

  /// `.mobile-bottom-nav`. The phone block forces one dark treatment in both
  /// themes, so these are identical in [dark] and [light].
  final Color navBg;
  final Color navBorder;
  final Color navItem;
  final Color navItemActive;
  final Color navActivePill;

  /// `.m-search-container`. The light theme repaints it as translucent white
  /// glass (dashboard.css:3507) rather than reusing `--bg-card`.
  final Color searchBg;
  final Color searchBorder;

  static const AppColors dark = AppColors(
    bgMain: Color(0xFF08111C),
    bgSurface: Color(0xFF0B1421),
    bgCard: Color(0xFF102033),
    bgCardHover: Color(0xFF14283F),
    bgControl: Color(0xFF13243A),
    bgNav: Color(0xFF0A1220),
    inputBg: Color(0xFF122238),
    textMain: Color(0xFFF3F4F6),
    textMuted: Color(0xFF9BAEC4),
    textSecondary: Color(0xFFCBD5E1),
    // rgba(176, 197, 220, 0.12) / 0.22 flattened to ARGB.
    border: Color(0x1FB0C5DC),
    borderHover: Color(0x38B0C5DC),
    primary: Color(0xFF5D5BF6),
    primaryHover: Color(0xFF4B49DE),
    accentCyan: Color(0xFF46F0FF),
    accentBlue: Color(0xFF3A86FF),
    shellAccent: Color(0xFFFF7567),
    success: Color(0xFF10B981),
    warning: Color(0xFFF59E0B),
    danger: Color(0xFFEF4444),
    info: Color(0xFF3B82F6),
    tileCoral: Color(0xFF2B252C),
    tileLilac: Color(0xFF27263A),
    tileMint: Color(0xFF1C302D),
    tileBlue: Color(0xFF1B2B3C),
    tilePeach: Color(0xFF302A25),
    tileIconCoral: Color(0xFFFF8E80),
    tileIconLilac: Color(0xFFA8A6FF),
    tileIconMint: Color(0xFF4FD1A5),
    tileIconBlue: Color(0xFF6FA8F5),
    tileIconPeach: Color(0xFFF5B266),
    // rgba(231, 237, 247, 0.1).
    tileBorder: Color(0x1AE7EDF7),
    toolLabel: Color(0xFFE8EDF4),
    // rgba(232, 237, 244, 0.72).
    moreToolsBorder: Color(0xB8E8EDF4),
    whatsappBg: Color(0xFF122B29),
    // rgba(56, 195, 125, 0.2).
    whatsappBorder: Color(0x3338C37D),
    newsCardBg: Color(0xFF132135),
    navBg: Color(0xFF17181B),
    // rgba(255, 255, 255, 0.06).
    navBorder: Color(0x0FFFFFFF),
    navItem: Color(0xFFAEB4BF),
    navItemActive: Color(0xFFFF5F52),
    navActivePill: Color(0x29FF7567),
    searchBg: Color(0xFF102033),
    searchBorder: Color(0x1FB0C5DC),
  );

  static const AppColors light = AppColors(
    bgMain: Color(0xFFFBFAF7),
    bgSurface: Color(0xFFFFFFFF),
    bgCard: Color(0xFFFFFFFF),
    bgCardHover: Color(0xFFFFFAF3),
    bgControl: Color(0xFFF4F6FB),
    // `--bg-nav: var(--bg-card)` in the light block.
    bgNav: Color(0xFFFFFFFF),
    // rgba(255, 255, 255, 0.7).
    inputBg: Color(0xB3FFFFFF),
    textMain: Color(0xFF0F172A),
    textMuted: Color(0xFF526173),
    textSecondary: Color(0xFF334155),
    // rgba(24, 35, 52, 0.10) / 0.18 flattened to ARGB.
    border: Color(0x1A182334),
    borderHover: Color(0x2E182334),
    primary: Color(0xFF5D5BF6),
    primaryHover: Color(0xFF4B49DE),
    accentCyan: Color(0xFF0284C7),
    accentBlue: Color(0xFF3A86FF),
    shellAccent: Color(0xFFFF5F52),
    success: Color(0xFF059669),
    warning: Color(0xFFD97706),
    danger: Color(0xFFDC2626),
    info: Color(0xFF2563EB),
    tileCoral: Color(0xFFFFF2EF),
    tileLilac: Color(0xFFF2EFFF),
    tileMint: Color(0xFFEDF8F4),
    tileBlue: Color(0xFFEFF5FC),
    tilePeach: Color(0xFFFFF5EB),
    tileIconCoral: Color(0xFFE2553F),
    tileIconLilac: Color(0xFF5D5BF6),
    tileIconMint: Color(0xFF0D9488),
    tileIconBlue: Color(0xFF2563EB),
    tileIconPeach: Color(0xFFD97706),
    // rgba(81, 94, 126, 0.075).
    tileBorder: Color(0x13515E7E),
    toolLabel: Color(0xFF2D3036),
    moreToolsBorder: Color(0xFF24272D),
    whatsappBg: Color(0xFFF1FBF6),
    // rgba(33, 177, 101, 0.18).
    whatsappBorder: Color(0x2E21B165),
    // `var(--bg-card-hover)`: the phone block's `var(--bg-card)` loses the
    // cascade to the later `.m-news-item-card` rule at dashboard.css:3178.
    newsCardBg: Color(0xFFFFFAF3),
    // The current web nav: a frosted white layer (rgba(255,255,255,0.9))
    // over the dark pill, slate labels, coral active item on a coral tint.
    navBg: Color(0xFAFFFFFF),
    navBorder: Color(0x1A182334),
    navItem: Color(0xFF334155),
    navItemActive: Color(0xFFFF5F52),
    // rgba(255, 117, 103, 0.16).
    navActivePill: Color(0x29FF7567),
    // rgba(255, 255, 255, 0.92) / rgba(15, 23, 42, 0.07).
    searchBg: Color(0xEBFFFFFF),
    searchBorder: Color(0x120F172A),
  );

  /// The five tile tints in the order the web "All Tools" grid cycles them.
  List<Color> get tileBackgrounds => [
    tileCoral,
    tileLilac,
    tileMint,
    tileBlue,
    tilePeach,
  ];

  List<Color> get tileIconColors => [
    tileIconCoral,
    tileIconLilac,
    tileIconMint,
    tileIconBlue,
    tileIconPeach,
  ];

  @override
  AppColors copyWith({
    Color? bgMain,
    Color? bgSurface,
    Color? bgCard,
    Color? bgCardHover,
    Color? bgControl,
    Color? bgNav,
    Color? inputBg,
    Color? textMain,
    Color? textMuted,
    Color? textSecondary,
    Color? border,
    Color? borderHover,
    Color? primary,
    Color? primaryHover,
    Color? accentCyan,
    Color? accentBlue,
    Color? shellAccent,
    Color? success,
    Color? warning,
    Color? danger,
    Color? info,
    Color? tileCoral,
    Color? tileLilac,
    Color? tileMint,
    Color? tileBlue,
    Color? tilePeach,
    Color? tileIconCoral,
    Color? tileIconLilac,
    Color? tileIconMint,
    Color? tileIconBlue,
    Color? tileIconPeach,
    Color? tileBorder,
    Color? toolLabel,
    Color? moreToolsBorder,
    Color? whatsappBg,
    Color? whatsappBorder,
    Color? newsCardBg,
    Color? navBg,
    Color? navBorder,
    Color? navItem,
    Color? navItemActive,
    Color? navActivePill,
    Color? searchBg,
    Color? searchBorder,
  }) {
    return AppColors(
      bgMain: bgMain ?? this.bgMain,
      bgSurface: bgSurface ?? this.bgSurface,
      bgCard: bgCard ?? this.bgCard,
      bgCardHover: bgCardHover ?? this.bgCardHover,
      bgControl: bgControl ?? this.bgControl,
      bgNav: bgNav ?? this.bgNav,
      inputBg: inputBg ?? this.inputBg,
      textMain: textMain ?? this.textMain,
      textMuted: textMuted ?? this.textMuted,
      textSecondary: textSecondary ?? this.textSecondary,
      border: border ?? this.border,
      borderHover: borderHover ?? this.borderHover,
      primary: primary ?? this.primary,
      primaryHover: primaryHover ?? this.primaryHover,
      accentCyan: accentCyan ?? this.accentCyan,
      accentBlue: accentBlue ?? this.accentBlue,
      shellAccent: shellAccent ?? this.shellAccent,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      danger: danger ?? this.danger,
      info: info ?? this.info,
      tileCoral: tileCoral ?? this.tileCoral,
      tileLilac: tileLilac ?? this.tileLilac,
      tileMint: tileMint ?? this.tileMint,
      tileBlue: tileBlue ?? this.tileBlue,
      tilePeach: tilePeach ?? this.tilePeach,
      tileIconCoral: tileIconCoral ?? this.tileIconCoral,
      tileIconLilac: tileIconLilac ?? this.tileIconLilac,
      tileIconMint: tileIconMint ?? this.tileIconMint,
      tileIconBlue: tileIconBlue ?? this.tileIconBlue,
      tileIconPeach: tileIconPeach ?? this.tileIconPeach,
      tileBorder: tileBorder ?? this.tileBorder,
      toolLabel: toolLabel ?? this.toolLabel,
      moreToolsBorder: moreToolsBorder ?? this.moreToolsBorder,
      whatsappBg: whatsappBg ?? this.whatsappBg,
      whatsappBorder: whatsappBorder ?? this.whatsappBorder,
      newsCardBg: newsCardBg ?? this.newsCardBg,
      navBg: navBg ?? this.navBg,
      navBorder: navBorder ?? this.navBorder,
      navItem: navItem ?? this.navItem,
      navItemActive: navItemActive ?? this.navItemActive,
      navActivePill: navActivePill ?? this.navActivePill,
      searchBg: searchBg ?? this.searchBg,
      searchBorder: searchBorder ?? this.searchBorder,
    );
  }

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppColors(
      bgMain: c(bgMain, other.bgMain),
      bgSurface: c(bgSurface, other.bgSurface),
      bgCard: c(bgCard, other.bgCard),
      bgCardHover: c(bgCardHover, other.bgCardHover),
      bgControl: c(bgControl, other.bgControl),
      bgNav: c(bgNav, other.bgNav),
      inputBg: c(inputBg, other.inputBg),
      textMain: c(textMain, other.textMain),
      textMuted: c(textMuted, other.textMuted),
      textSecondary: c(textSecondary, other.textSecondary),
      border: c(border, other.border),
      borderHover: c(borderHover, other.borderHover),
      primary: c(primary, other.primary),
      primaryHover: c(primaryHover, other.primaryHover),
      accentCyan: c(accentCyan, other.accentCyan),
      accentBlue: c(accentBlue, other.accentBlue),
      shellAccent: c(shellAccent, other.shellAccent),
      success: c(success, other.success),
      warning: c(warning, other.warning),
      danger: c(danger, other.danger),
      info: c(info, other.info),
      tileCoral: c(tileCoral, other.tileCoral),
      tileLilac: c(tileLilac, other.tileLilac),
      tileMint: c(tileMint, other.tileMint),
      tileBlue: c(tileBlue, other.tileBlue),
      tilePeach: c(tilePeach, other.tilePeach),
      tileIconCoral: c(tileIconCoral, other.tileIconCoral),
      tileIconLilac: c(tileIconLilac, other.tileIconLilac),
      tileIconMint: c(tileIconMint, other.tileIconMint),
      tileIconBlue: c(tileIconBlue, other.tileIconBlue),
      tileIconPeach: c(tileIconPeach, other.tileIconPeach),
      tileBorder: c(tileBorder, other.tileBorder),
      toolLabel: c(toolLabel, other.toolLabel),
      moreToolsBorder: c(moreToolsBorder, other.moreToolsBorder),
      whatsappBg: c(whatsappBg, other.whatsappBg),
      whatsappBorder: c(whatsappBorder, other.whatsappBorder),
      newsCardBg: c(newsCardBg, other.newsCardBg),
      navBg: c(navBg, other.navBg),
      navBorder: c(navBorder, other.navBorder),
      navItem: c(navItem, other.navItem),
      navItemActive: c(navItemActive, other.navItemActive),
      navActivePill: c(navActivePill, other.navActivePill),
      searchBg: c(searchBg, other.searchBg),
      searchBorder: c(searchBorder, other.searchBorder),
    );
  }
}

/// Shorthand: `context.colors.primary`.
extension AppColorsX on BuildContext {
  AppColors get colors =>
      Theme.of(this).extension<AppColors>() ?? AppColors.dark;
}
