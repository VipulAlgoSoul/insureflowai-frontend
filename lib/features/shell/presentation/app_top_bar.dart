import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/theme_controller.dart';
import '../../auth/domain/app_user.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../home/presentation/dashboard_controller.dart';
import '../../notifications/presentation/notifications_controller.dart';
import '../../notifications/presentation/notifications_screen.dart';
import '../../subscriptions/domain/usage_allowance.dart';
import '../../subscriptions/presentation/subscription_controller.dart';
import '../../subscriptions/presentation/subscription_screen.dart';

/// The web's phone top bar (`.mobile-top-bar` in `base/base.html`): the
/// InsureFlowAI lockup on the left; theme, notifications and the account
/// avatar as 44px round buttons on the right. Every top-level tab uses it.
class AppTopBar extends StatelessWidget implements PreferredSizeWidget {
  const AppTopBar({super.key, this.onNotifications});

  /// Defaults to opening [NotificationsScreen].
  final VoidCallback? onNotifications;

  static const height = 80.0;

  @override
  Size get preferredSize => const Size.fromHeight(height);

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final user = context.watch<AuthController>().user;

    return AppBar(
      // rgba(255, 255, 255, 0.8) on light; the nav colour on dark.
      backgroundColor: colors.bgNav.withValues(alpha: 0.8),
      toolbarHeight: height,
      automaticallyImplyLeading: false,
      titleSpacing: 16,
      title: const BrandLockup(),
      actions: [
        const _ThemeButton(),
        const SizedBox(width: 4),
        _NotificationsBell(onTap: onNotifications),
        const SizedBox(width: 4),
        if (user != null) _AccountMenu(user: user),
        const SizedBox(width: 16),
      ],
    );
  }
}

/// The InsureFlowAI wordmark with its "Simplify. Sell. Grow." line
/// (`core/brand/v20261023/logo-{light,dark}.svg`).
class BrandLockup extends StatelessWidget {
  const BrandLockup({super.key, this.width = 174});

  final double width;

  @override
  Widget build(BuildContext context) {
    final dark = context.select<ThemeController, bool>((c) => c.isDark);
    final colors = context.colors;
    final logoHeight = width * 310 / 1412; // 1412 x 310 artwork
    return Semantics(
      label: 'InsureFlowAI',
      image: true,
      child: SizedBox(
        width: width + 17,
        height: logoHeight + 12,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            SvgPicture.asset(
              dark
                  ? 'assets/images/brand/logo-dark.svg'
                  : 'assets/images/brand/logo-light.svg',
              width: width,
              height: logoHeight,
            ),
            // .mobile-top-date: the tagline tucked under the wordmark.
            Positioned(
              left: width * 0.247,
              top: logoHeight * 0.86,
              child: ExcludeSemantics(
                child: Text(
                  'Simplify. Sell. Grow.',
                  style: TextStyle(
                    color: colors.textMuted,
                    fontSize: 10.88,
                    fontWeight: FontWeight.w400,
                    height: 1,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.child,
    required this.tooltip,
    this.onTap,
    this.borderColor,
    this.borderWidth = 1,
  });

  final Widget child;
  final String tooltip;
  final VoidCallback? onTap;
  final Color? borderColor;
  final double borderWidth;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Tooltip(
      message: tooltip,
      child: Container(
        width: 44,
        height: 44,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: Color(0x0D000000),
              offset: Offset(0, 2),
              blurRadius: 8,
            ),
          ],
        ),
        child: Material(
          color: colors.bgCard,
          shape: CircleBorder(
            side: BorderSide(
              color: borderColor ?? const Color(0x0A000000),
              width: borderWidth,
            ),
          ),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}

/// The bell, with the unread count from [NotificationsController] (polled
/// while signed in).
class _NotificationsBell extends StatefulWidget {
  const _NotificationsBell({this.onTap});

  final VoidCallback? onTap;

  @override
  State<_NotificationsBell> createState() => _NotificationsBellState();
}

class _NotificationsBellState extends State<_NotificationsBell> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<NotificationsController>().start();
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final unread = context.select<NotificationsController, int>(
      (c) => c.unreadCount,
    );
    return _RoundButton(
      tooltip: unread > 0 ? 'Notifications ($unread unread)' : 'Notifications',
      onTap:
          widget.onTap ??
          () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const NotificationsScreen(),
            ),
          ),
      child: Badge(
        isLabelVisible: unread > 0,
        backgroundColor: colors.danger,
        label: Text(unread > 9 ? '9+' : '$unread'),
        child: Icon(
          unread > 0
              ? Icons.notifications_active_outlined
              : Icons.notifications_none_rounded,
          size: 20,
          color: unread > 0 ? colors.textMain : colors.textMuted,
        ),
      ),
    );
  }
}

/// `#themeToggleMob`: a dark ring around an indigo moon (a sun while dark).
class _ThemeButton extends StatelessWidget {
  const _ThemeButton();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.select<ThemeController, bool>((c) => c.isDark);
    return _RoundButton(
      tooltip: isDark ? 'Switch to light mode' : 'Switch to dark mode',
      onTap: context.read<ThemeController>().toggle,
      borderColor: colors.textMain,
      borderWidth: 2,
      child: Icon(
        isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
        size: 19,
        // #4F46E5
        color: const Color(0xFF4F46E5),
      ),
    );
  }
}

/// The avatar (`#mobileAvatar`: blue initials on a pale-blue disc) and the
/// profile menu behind it.
class _AccountMenu extends StatelessWidget {
  const _AccountMenu({required this.user});

  final AppUser user;

  static const _blue = Color(0xFF2563EB);

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return PopupMenuButton<String>(
      tooltip: 'Account',
      // The month's figures, fresh each time the menu opens.
      onOpened: () {
        context.read<SubscriptionController>().refreshUsage();
        context.read<NotificationsController>().refreshCount();
      },
      color: colors.bgCard,
      offset: const Offset(0, 52),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.badge),
        side: BorderSide(color: colors.border),
      ),
      onSelected: (value) async {
        switch (value) {
          case 'subscription':
            Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SubscriptionScreen()),
            );
          case 'signout':
            await context.read<AuthController>().signOut();
            // DashboardController is reset here rather than listening to auth
            // so the next user never briefly sees the previous one's numbers.
            if (context.mounted) {
              context.read<DashboardController>().reset();
              context.read<SubscriptionController>().reset();
              context.read<NotificationsController>().reset();
            }
        }
      },
      itemBuilder:
          (context) => [
            PopupMenuItem<String>(
              enabled: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    user.fullName,
                    style: TextStyle(
                      color: colors.textMain,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    user.branch == null
                        ? '${user.role.label} · ${user.email}'
                        : '${user.role.label} · ${user.branch}',
                    style: TextStyle(color: colors.textMuted, fontSize: 11.5),
                  ),
                  if (user.displayCode != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      'Agent code: ${user.displayCode}',
                      style: TextStyle(color: colors.textMuted, fontSize: 11),
                    ),
                  ],
                ],
              ),
            ),
            const PopupMenuDivider(),
            const PopupMenuItem<String>(
              enabled: false,
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: _UsageSummary(),
            ),
            const PopupMenuDivider(),
            PopupMenuItem<String>(
              value: 'subscription',
              child: Row(
                children: [
                  Icon(
                    Icons.workspace_premium_outlined,
                    size: 17,
                    color: colors.textSecondary,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Subscription · ${user.plan.label}',
                    style: TextStyle(color: colors.textMain, fontSize: 13),
                  ),
                ],
              ),
            ),
            PopupMenuItem<String>(
              value: 'signout',
              child: Row(
                children: [
                  Icon(Icons.logout, size: 17, color: colors.danger),
                  const SizedBox(width: 10),
                  Text(
                    'Sign out',
                    style: TextStyle(color: colors.danger, fontSize: 13),
                  ),
                ],
              ),
            ),
          ],
      child: Container(
        width: 44,
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color:
              Theme.of(context).brightness == Brightness.dark
                  ? _blue.withValues(alpha: 0.16)
                  : const Color(0xFFEFF6FF),
          shape: BoxShape.circle,
          border: Border.all(color: _blue),
          boxShadow: [
            BoxShadow(
              color: _blue.withValues(alpha: 0.1),
              offset: const Offset(0, 4),
              blurRadius: 10,
            ),
          ],
        ),
        child: Text(
          user.initials,
          style: const TextStyle(
            color: _blue,
            fontSize: 12.8,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

/// "This month" in the profile menu: LashwanaAI tokens, documents and quotes
/// against the plan's allowance (from `GET /subscriptions/usage/`). The
/// server blocks LashwanaAI when tokens or documents run out; this only shows
/// it.
class _UsageSummary extends StatelessWidget {
  const _UsageSummary();

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final allowance = context.watch<SubscriptionController>().usage?.allowance;
    final reset = allowance?.resetsOn;

    final rows = <Widget>[];
    if (allowance == null) {
      rows.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text(
            'Loading usage...',
            style: TextStyle(color: colors.textMuted, fontSize: 12),
          ),
        ),
      );
    } else {
      final tokens = allowance.tokens;
      if (tokens != null) {
        rows.add(
          _UsageRow(
            icon: Icons.auto_awesome_outlined,
            label: 'LashwanaAI',
            item: tokens,
            detail: _tokenDetail(allowance),
          ),
        );
      }
      if (allowance.documents != null) {
        rows.add(
          _UsageRow(
            icon: Icons.description_outlined,
            label: 'Documents',
            item: allowance.documents!,
          ),
        );
      }
      if (allowance.quotes != null) {
        rows.add(
          _UsageRow(
            icon: Icons.request_quote_outlined,
            label: 'Quotes',
            item: allowance.quotes!,
          ),
        );
      }
    }

    return SizedBox(
      width: 240,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'This month',
                style: TextStyle(
                  color: colors.textMain,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              if (reset != null)
                Text(
                  'Resets ${reset.day} ${_months[reset.month - 1]}',
                  style: TextStyle(color: colors.textMuted, fontSize: 11),
                ),
            ],
          ),
          const SizedBox(height: 4),
          ...rows,
          const SizedBox(height: 4),
        ],
      ),
    );
  }

  static String? _tokenDetail(UsageAllowance a) {
    String part(String name, AllowanceItem? i) =>
        i == null
            ? ''
            : i.unlimited
            ? '$name ${compactCount(i.used)}'
            : '$name ${compactCount(i.used)}/${compactCount(i.allowed!)}';
    final text = [
      part('In', a.inputTokens),
      part('Out', a.outputTokens),
    ].where((p) => p.isNotEmpty).join(' · ');
    return text.isEmpty ? null : '$text tokens';
  }
}

class _UsageRow extends StatelessWidget {
  const _UsageRow({
    required this.icon,
    required this.label,
    required this.item,
    this.detail,
  });

  final IconData icon;
  final String label;
  final AllowanceItem item;

  /// Shown under the bar instead of "used of allowed".
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final color = switch (item.state) {
      AllowanceState.exhausted => colors.danger,
      AllowanceState.warning => colors.warning,
      _ => colors.success,
    };
    final String right;
    final String below;
    if (item.unlimited) {
      right = 'Unlimited';
      below = detail ?? '${compactCount(item.used)} used';
    } else if (item.state == AllowanceState.exhausted) {
      right = 'Used up';
      below =
          detail ??
          '${compactCount(item.used)} of ${compactCount(item.allowed!)}';
    } else {
      right = '${item.percent}%';
      below =
          detail ??
          '${compactCount(item.used)} of ${compactCount(item.allowed!)}';
    }

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: colors.textSecondary),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(color: colors.textMain, fontSize: 12.5),
              ),
              const Spacer(),
              Text(
                right,
                style: TextStyle(
                  color: item.unlimited ? colors.textMuted : color,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          if (!item.unlimited) ...[
            const SizedBox(height: 5),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: (item.percent ?? 0) / 100,
                minHeight: 5,
                color: color,
                backgroundColor: colors.border,
              ),
            ),
          ],
          const SizedBox(height: 3),
          Text(
            below,
            style: TextStyle(color: colors.textMuted, fontSize: 10.5),
          ),
        ],
      ),
    );
  }
}
