import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../auth/domain/app_user.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../calculator/presentation/calculators_hub_screen.dart';
import '../../home/presentation/home_screen.dart';
import '../../insuresnap/presentation/insuresnap_screen.dart';
import '../../lashwana_ai/presentation/lashwana_controller.dart';
import '../../lashwana_ai/presentation/lashwana_overlay.dart';
import '../../quotes/presentation/my_quotes_screen.dart';
import '../../renewals/presentation/renewals_screen.dart';

/// One entry in the mobile bottom nav.
class _NavItem {
  const _NavItem({
    required this.id,
    required this.label,
    required this.icon,
    this.requiresNonCustomer = false,
  });

  final String id;
  final String label;
  final IconData icon;

  /// The web template gates CALC and RENEW on
  /// `user_role == 'agent' or 'staff' or 'admin'`.
  final bool requiresNonCustomer;
}

/// `.mobile-bottom-nav` - HOME / CALC / QUOTES / RENEW / SCAN.
///
/// QUOTES is My Quotes (CRM opens from it, as the web nav keeps QUOTES lit
/// on the CRM page); RENEW is the agent's renewal register; SCAN is
/// InsureSnap.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;

  late final LashwanaController _lashwana = context.read<LashwanaController>();

  @override
  void dispose() {
    // The shell goes away on sign-out: drop the chat on screen (the server's
    // cleanup job removes the session). After the frame, not during teardown.
    final lashwana = _lashwana;
    WidgetsBinding.instance.addPostFrameCallback((_) => lashwana.reset());
    super.dispose();
  }

  /// Shown uppercase, as the web nav does (HOME / CALC / ...).
  static const _items = [
    _NavItem(id: 'home', label: 'Home', icon: Icons.home_outlined),
    _NavItem(
      id: 'calc',
      label: 'Calc',
      icon: Icons.calculate_outlined,
      requiresNonCustomer: true,
    ),
    _NavItem(id: 'quotes', label: 'Quotes', icon: Icons.shield_outlined),
    _NavItem(
      id: 'renew',
      label: 'Renew',
      icon: Icons.autorenew,
      requiresNonCustomer: true,
    ),
    _NavItem(id: 'scan', label: 'Scan', icon: Icons.photo_camera_outlined),
  ];

  // .mobile-bottom-nav, as the phone block leaves it.
  static const _navInset = 22.0;
  static const _navMinBottom = 12.0;
  static const _navHeight = 70.0;
  static const _navPadding = 8.0;

  List<_NavItem> _visibleItems(UserRole role) =>
      _items
          .where((i) => !i.requiresNonCustomer || role.canUseCalculators)
          .toList();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final user = context.watch<AuthController>().user;
    if (user == null) return const SizedBox.shrink();

    final items = _visibleItems(user.role);
    // Role can change under us (profile refresh), shrinking the list; clamp so
    // a stale index cannot read past the end.
    final index = _index.clamp(0, items.length - 1);

    final navBottom = math.max(
      _navMinBottom,
      MediaQuery.paddingOf(context).bottom,
    );

    // LashwanaAI (premium) sits over the whole shell; staff, agents and
    // admins only, as the server allows. Customers never see the button.
    final scaffold = Scaffold(
      backgroundColor: colors.bgMain,
      // The web nav is `position: fixed` and floats over the page, which the
      // content's 112px bottom padding leaves room for.
      extendBody: true,
      body: switch (items[index].id) {
        'home' => const HomeScreen(),
        'calc' => const CalculatorsHubScreen(asTab: true),
        'quotes' => const MyQuotesScreen(asTab: true),
        'renew' => const RenewalsScreen(asTab: true),
        _ => const InsuresnapScreen(asTab: true),
      },
      bottomNavigationBar: Container(
        margin: EdgeInsets.fromLTRB(
          _navInset,
          0,
          _navInset,
          // bottom: max(12px, env(safe-area-inset-bottom))
          navBottom,
        ),
        height: _navHeight,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1F0F172A),
              offset: Offset(0, 12),
              blurRadius: 30,
            ),
          ],
        ),
        // The web frosts this pill with a blurred white layer. A
        // BackdropFilter here crashed Impeller's GLES backend during route
        // transitions, so the pill is simply near-opaque instead.
        child: ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: Container(
            padding: const EdgeInsets.all(_navPadding),
            decoration: BoxDecoration(
              color: colors.navBg,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: colors.navBorder),
            ),
            child: Row(
              children: [
                for (var i = 0; i < items.length; i++)
                  Expanded(
                    child: _NavButton(
                      item: items[i],
                      isActive: i == index,
                      onTap: () => setState(() => _index = i),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );

    if (!user.role.canUseCalculators) return scaffold;
    return LashwanaOverlay(
      showButton: items[index].id == 'home',
      bottomOffset: navBottom + _navHeight,
      child: scaffold,
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.item,
    required this.isActive,
    required this.onTap,
  });

  final _NavItem item;
  final bool isActive;
  final VoidCallback onTap;

  // .mob-nav-icon-wrapper / .mob-nav-item span::after
  static const _wrapperWidth = 30.0;
  static const _wrapperHeight = 28.0;
  static const _glyphSize = 16.96; // 1.06rem
  static const _labelFontSize = 10.56; // 0.66rem
  static const _gap = 2.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final color = isActive ? colors.navItemActive : colors.navItem;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: _wrapperWidth,
            height: _wrapperHeight,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              // The active icon sits on a coral tint with 10px corners.
              color: isActive ? colors.navActivePill : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(item.icon, size: _glyphSize, color: color),
          ),
          const SizedBox(height: _gap),
          Text(
            item.label.toUpperCase(),
            style: TextStyle(
              color: color,
              fontSize: _labelFontSize,
              fontWeight: isActive ? FontWeight.w800 : FontWeight.w700,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }
}
