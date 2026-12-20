import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/config/app_config.dart';
import '../../../core/widgets/work_ui.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../calculator/data/calc_product.dart';
import '../../calculator/presentation/calculator_routes.dart';
import '../../calculator/presentation/calculators_hub_screen.dart';
import '../domain/dashboard_tool.dart';
import '../domain/news_item.dart';
import '../../shell/presentation/app_top_bar.dart';
import 'dashboard_controller.dart';
import 'widgets/inspections_card.dart';
import 'widgets/news_section.dart';
import 'widgets/quote_hero_card.dart';
import 'widgets/search_field.dart';
import 'widgets/tools_grid.dart';
import 'widgets/whatsapp_hub.dart';
import '../../crm/presentation/crm_screen.dart';
import '../../ocr/presentation/ocr_scan_screen.dart';
import '../../insuresnap/presentation/insuresnap_screen.dart';
import '../../quotes/presentation/my_quotes_screen.dart';
import '../../renewals/presentation/renewals_screen.dart';

/// The post-login landing page, mirroring the mobile dashboard
/// (`dashboard/agent.html`'s `.mobile-dashboard-wrapper`).
///
/// Sections, in the order a phone actually renders them: the search field
/// (which `order: -1` lifts above everything), the quote hero, the "All Tools"
/// flow with its Inspections card, the WhatsApp hub, and the news feed.
///
/// Quick Actions, the performance metrics deck and the AI Portfolio Health
/// dial are deliberately absent: `dashboard.css:23-32` sets
/// `display: none !important` on all of them at this width.
///
/// Only the numbers are live (via `/api/v1/dashboard/stats/`). Every tool and
/// action is UI-only for now and routes through [_openPlaceholder], which is
/// the single seam to replace as each screen gets built.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  /// `.mobile-dashboard-wrapper { gap: 11px }` at this width.
  static const _wrapperGap = 11.0;

  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    // Deferred to after the first frame: load() calls notifyListeners, which
    // must not fire while the tree is still building.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<DashboardController>().load();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refresh() =>
      context.read<DashboardController>().load(silent: true);

  void _openPlaceholder(String title) {
    final colors = context.colors;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: colors.bgCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.dialog),
        ),
      ),
      builder:
          (context) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 22, 22, 26),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: colors.primary.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(
                      Icons.construction_outlined,
                      color: colors.primary,
                      size: 21,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    title,
                    style: TextStyle(
                      color: colors.textMain,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'This screen is not in the app yet. The sign-in and home '
                    'pages shipped first; the rest arrive as their APIs are '
                    'wired up.',
                    style: TextStyle(
                      color: colors.textMuted,
                      fontSize: 13,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Got it'),
                    ),
                  ),
                ],
              ),
            ),
          ),
    );
  }

  /// The single seam from a tool tile to its screen. Tools without a screen
  /// yet still land on the "not built" sheet.
  void _onToolTap(DashboardTool tool) {
    switch (tool.id) {
      case 'car':
        openCalculator(context, CalcProduct.privateCar);
      case 'two_wheeler':
        openCalculator(context, CalcProduct.twoWheeler);
      case 'yuva':
        openCalculator(context, CalcProduct.yuva);
      case 'my_quotes':
        _push(const MyQuotesScreen());
      case 'renewals':
        _push(const RenewalsScreen());
      case 'insuresnap':
        _push(const InsuresnapScreen());
      case 'crm':
        _push(const CrmScreen());
      case 'ocr_scan':
        _push(const OcrScanScreen());
      case 'reports':
        // Reports are on the website only; it asks to sign in there.
        openLink(context, AppConfig.webReportsUrl);
      case 'calculators':
        Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const CalculatorsHubScreen()),
        );
      default:
        _openPlaceholder(tool.label);
    }
  }

  void _push(Widget screen) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => screen));

  /// The web card links straight out to the publisher. Opening an external URL
  /// needs a launcher plugin the app does not depend on yet, so for now this
  /// lands on the same "not built" sheet as everything else.
  void _openArticle(NewsItem item) => _openPlaceholder('Industry Insights');

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final user = context.watch<AuthController>().user;
    final dashboard = context.watch<DashboardController>();

    // AuthGate only mounts this screen when signed in, so a null user here
    // would be a bug; render nothing rather than crash on it.
    if (user == null) return const SizedBox.shrink();

    final role = user.role;

    return Scaffold(
      backgroundColor: colors.bgMain,
      appBar: const AppTopBar(),
      body: RefreshIndicator(
        onRefresh: _refresh,
        color: colors.primary,
        backgroundColor: colors.bgCard,
        child: ListView(
          // alwaysScrollable so pull-to-refresh works even when the content
          // is shorter than the viewport.
          physics: const AlwaysScrollableScrollPhysics(),
          // .content-slot: `padding: 0 18px calc(112px + safe-area)`. The
          // bottom figure clears the floating bottom nav.
          padding: EdgeInsets.fromLTRB(
            18,
            _wrapperGap,
            18,
            112 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            if (dashboard.errorMessage != null) ...[
              _DashboardErrorStrip(
                message: dashboard.errorMessage!,
                onRetry: () => context.read<DashboardController>().load(),
              ),
              const SizedBox(height: _wrapperGap),
            ],

            SearchField(
              controller: _searchController,
              onSubmitted: (_) => _openPlaceholder('Search'),
              onFilterTap: () => _openPlaceholder('Filters'),
            ),
            const SizedBox(height: _wrapperGap),

            QuoteHeroCard(onStartQuote: () => _openPlaceholder('New Quote')),
            const SizedBox(height: _wrapperGap),

            // Each of the remaining sections carries its own CSS `margin-top`
            // internally, which stacks on top of this flex gap.
            ToolsGrid(
              primary: DashboardTools.primaryFor(role),
              secondary: DashboardTools.secondaryFor(role),
              onToolTap: _onToolTap,
            ),

            InspectionsCard(onOpen: () => _openPlaceholder('InsureSnap')),
            const SizedBox(height: _wrapperGap),

            const WhatsappHub(),
            const SizedBox(height: _wrapperGap),

            NewsSection(
              items: dashboard.news,
              isLoading: dashboard.isLoading,
              onViewAll: () => _openPlaceholder('Knowledge Base'),
              onOpenArticle: _openArticle,
            ),
          ],
        ),
      ),
    );
  }
}

/// Non-blocking banner for a failed stats fetch. The rest of the dashboard
/// stays usable - only the numbers are missing.
class _DashboardErrorStrip extends StatelessWidget {
  const _DashboardErrorStrip({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: colors.warning.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.badge),
        border: Border.all(color: colors.warning.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Icon(Icons.cloud_off_outlined, size: 18, color: colors.warning),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: colors.textMain,
                fontSize: 12.3,
                height: 1.35,
              ),
            ),
          ),
          TextButton(
            onPressed: onRetry,
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 32),
              padding: const EdgeInsets.symmetric(horizontal: 10),
            ),
            child: const Text('Retry', style: TextStyle(fontSize: 12.3)),
          ),
        ],
      ),
    );
  }
}
