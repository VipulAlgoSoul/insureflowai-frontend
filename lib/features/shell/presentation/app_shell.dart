import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../auth/domain/app_user.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../home/presentation/home_screen.dart';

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
/// Only HOME has a screen so far; the others show the same "not built yet"
/// notice as the tool tiles, so the nav is honest about what exists rather
/// than hiding the app's shape.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;

  /// Labels come from the `span::after` content in `dashboard.css:3220-3224`,
  /// which replaces the markup's uppercase text with these title-case ones.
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

    return Scaffold(
      backgroundColor: colors.bgMain,
      // The web nav is `position: fixed` and floats over the page, which the
      // content's 112px bottom padding leaves room for.
      extendBody: true,
      body:
          index == 0
              ? const HomeScreen()
              : _PendingTab(label: items[index].label),
      bottomNavigationBar: Container(
        margin: EdgeInsets.fromLTRB(
          _navInset,
          0,
          _navInset,
          // bottom: max(12px, env(safe-area-inset-bottom))
          math.max(_navMinBottom, MediaQuery.paddingOf(context).bottom),
        ),
        height: _navHeight,
        padding: const EdgeInsets.all(_navPadding),
        decoration: BoxDecoration(
          color: colors.navBg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: colors.navBorder),
          boxShadow: const [
            BoxShadow(
              // rgba(5, 8, 12, 0.26)
              color: Color(0x4205080C),
              offset: Offset(0, 12),
              blurRadius: 30,
            ),
          ],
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
              // The active wrapper is a solid coral pill, not a tint: the
              // phone block's selector outranks the ≤768px tinted version.
              color: isActive ? colors.navActivePill : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Icon(item.icon, size: _glyphSize, color: color),
          ),
          const SizedBox(height: _gap),
          Text(
            item.label,
            style: TextStyle(
              color: color,
              fontSize: _labelFontSize,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// Placeholder body for the nav tabs whose screens are not built yet.
class _PendingTab extends StatelessWidget {
  const _PendingTab({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: colors.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Icon(
                Icons.construction_outlined,
                color: colors.primary,
                size: 26,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              label,
              style: TextStyle(
                color: colors.textMain,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Coming next. Sign-in and the home dashboard shipped first; '
              'this tab arrives with its API.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: colors.textMuted,
                fontSize: 13,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
