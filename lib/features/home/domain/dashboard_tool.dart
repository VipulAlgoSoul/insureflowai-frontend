import '../../auth/domain/app_user.dart';

/// Which of the five tile tints a tool uses. Index into
/// [AppColors.tileBackgrounds] / [AppColors.tileIconColors].
enum TileTint { coral, lilac, mint, blue, peach }

/// One entry in the home screen's "All Tools" grid.
///
/// The catalog below mirrors `dashboard/agent.html`'s mobile tool grid,
/// including which entries sit behind a role check and which are in the
/// collapsed "View all tools" section.
class DashboardTool {
  const DashboardTool({
    required this.id,
    required this.label,
    required this.asset,
    required this.tint,
    this.visibleTo = UserRole.values,
    this.isSecondary = false,
  });

  final String id;
  final String label;

  /// Symbol name from the web UI's `dashboard/img/mobile_tool_icons.svg`
  /// sprite, split out to `assets/icons/<asset>.svg` so `flutter_svg` can load
  /// it (it cannot resolve cross-file `<use href="...#id">` references).
  ///
  /// These are full-colour illustrations, not monochrome glyphs, so they are
  /// drawn untinted — [AppColors.tileIconColors] does not apply to them.
  final String asset;

  final TileTint tint;

  String get assetPath => 'assets/icons/$asset.svg';

  /// Roles that may see this tool. Defaults to everyone.
  final List<UserRole> visibleTo;

  /// True for tools the web UI hides behind `<details>` ("View all tools").
  final bool isSecondary;

  bool isVisibleTo(UserRole role) => visibleTo.contains(role);
}

/// The tool catalog.
///
/// Routes are deliberately absent: these screens do not exist in the app yet
/// (the brief is sign-in plus home). [HomeScreen] routes every tap through
/// one "not built yet" sheet keyed on [DashboardTool.id], so wiring a tool up
/// later means adding a case there, not editing this list.
class DashboardTools {
  const DashboardTools._();

  static const _agentAndUp = [UserRole.admin, UserRole.staff, UserRole.agent];
  static const _staffAndUp = [UserRole.admin, UserRole.staff];

  /// The eight always-visible tiles, in the web UI's order.
  static const List<DashboardTool> primary = [
    DashboardTool(
      id: 'car',
      label: 'Car',
      asset: 'tool-car',
      tint: TileTint.coral,
      visibleTo: _agentAndUp,
    ),
    DashboardTool(
      id: 'two_wheeler',
      label: 'Two Wheeler',
      asset: 'tool-two-wheeler',
      tint: TileTint.lilac,
      visibleTo: _agentAndUp,
    ),
    DashboardTool(
      id: 'yuva',
      label: 'Yuva',
      asset: 'tool-yuva',
      tint: TileTint.mint,
      visibleTo: _agentAndUp,
    ),
    DashboardTool(
      id: 'calculators',
      label: 'Calculators',
      asset: 'tool-calculators',
      tint: TileTint.blue,
      visibleTo: _agentAndUp,
    ),
    DashboardTool(
      id: 'my_quotes',
      label: 'My Quotes',
      asset: 'tool-quotes',
      tint: TileTint.blue,
    ),
    DashboardTool(
      id: 'renewals',
      label: 'Renewals',
      asset: 'tool-renewals',
      tint: TileTint.mint,
      visibleTo: _agentAndUp,
    ),
    DashboardTool(
      id: 'insuresnap',
      label: 'InsureSnap',
      asset: 'tool-insuresnap',
      tint: TileTint.lilac,
    ),
    DashboardTool(
      id: 'crm',
      label: 'CRM',
      asset: 'tool-crm',
      tint: TileTint.peach,
      visibleTo: _agentAndUp,
    ),
  ];

  /// The collapsed "View all tools" section.
  static const List<DashboardTool> secondary = [
    DashboardTool(
      id: 'ocr_scan',
      label: 'OCR Scan',
      asset: 'tool-ocr',
      tint: TileTint.coral,
      isSecondary: true,
    ),
    DashboardTool(
      id: 'knowledge_base',
      label: 'Knowledge Base',
      asset: 'tool-knowledge',
      tint: TileTint.lilac,
      isSecondary: true,
    ),
    DashboardTool(
      id: 'reports',
      label: 'Reports',
      asset: 'tool-reports',
      tint: TileTint.mint,
      isSecondary: true,
      visibleTo: _staffAndUp,
    ),
    DashboardTool(
      id: 'notifications',
      label: 'Notifications',
      asset: 'tool-notifications',
      tint: TileTint.peach,
      isSecondary: true,
    ),
    DashboardTool(
      id: 'agent_quotes',
      label: 'Agent Quotes',
      asset: 'tool-agent-quotes',
      tint: TileTint.blue,
      isSecondary: true,
      visibleTo: _staffAndUp,
    ),
    DashboardTool(
      id: 'agents',
      label: 'Agents',
      asset: 'tool-agents',
      tint: TileTint.coral,
      isSecondary: true,
      visibleTo: _staffAndUp,
    ),
  ];

  static List<DashboardTool> primaryFor(UserRole role) =>
      primary.where((t) => t.isVisibleTo(role)).toList();

  static List<DashboardTool> secondaryFor(UserRole role) =>
      secondary.where((t) => t.isVisibleTo(role)).toList();
}
