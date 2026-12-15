import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/config/app_config.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../home/presentation/dashboard_controller.dart' show LoadState;
import '../../subscriptions/presentation/subscription_screen.dart';
import '../domain/app_notification.dart';
import 'notifications_controller.dart';

/// The bell's screen: the user's notifications, newest first. Opening a
/// notification marks it read. Usage notices and discount offers have "See
/// plans", which opens the plans and their details (paid on the website).
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => context.read<NotificationsController>().load(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final c = context.watch<NotificationsController>();

    return Scaffold(
      backgroundColor: colors.bgMain,
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          if (c.unreadCount > 0)
            TextButton(
              onPressed: c.markAllRead,
              child: const Text('Mark all read'),
            ),
        ],
      ),
      body: RefreshIndicator(
        color: colors.primary,
        onRefresh: c.load,
        child: _body(context, c),
      ),
    );
  }

  Widget _body(BuildContext context, NotificationsController c) {
    final colors = context.colors;
    if (c.state == LoadState.loading && c.items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (c.items.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 120),
          Icon(
            Icons.notifications_none_rounded,
            size: 44,
            color: colors.textMuted,
          ),
          const SizedBox(height: 12),
          Text(
            c.errorMessage ?? 'No notifications yet.',
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.textMuted, fontSize: 14),
          ),
        ],
      );
    }
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      itemCount: c.items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder:
          (context, i) => _NotificationCard(
            notification: c.items[i],
            onTap: () => c.markRead(c.items[i]),
          ),
    );
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({required this.notification, required this.onTap});

  final AppNotification notification;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final n = notification;
    final isLimit =
        n.type == 'usage' &&
        (n.title.contains('used up') || n.title.contains('reached'));
    final accent =
        n.type == 'usage'
            ? (isLimit ? colors.danger : colors.warning)
            : n.isOffer
            ? colors.success
            : colors.primary;

    return Material(
      color: n.isRead ? colors.bgCard : accent.withValues(alpha: 0.06),
      borderRadius: BorderRadius.circular(AppRadius.badge),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.badge),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.badge),
            border: Border.all(
              color: n.isRead ? colors.border : accent.withValues(alpha: 0.4),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                n.type == 'usage'
                    ? Icons.data_usage_rounded
                    : n.isOffer
                    ? Icons.local_offer_outlined
                    : Icons.notifications_rounded,
                color: accent,
                size: 22,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      n.title,
                      style: TextStyle(
                        color: colors.textMain,
                        fontSize: 14,
                        fontWeight:
                            n.isRead ? FontWeight.w500 : FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      n.message,
                      style: TextStyle(
                        color: colors.textSecondary,
                        fontSize: 13,
                        height: 1.35,
                      ),
                    ),
                    if (n.type == 'usage' || n.isOffer) ...[
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: () {
                          onTap();
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const SubscriptionScreen(),
                            ),
                          );
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: accent,
                          side: BorderSide(
                            color: accent.withValues(alpha: 0.6),
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                        icon: const Icon(
                          Icons.workspace_premium_outlined,
                          size: 17,
                        ),
                        label: const Text('See plans'),
                      ),
                      if (AppConfig.webPlans) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Payment is only on the InsureFlowAI website.',
                          style: TextStyle(
                            color: colors.textMuted,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ],
                    if (n.createdAt != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        _when(n.createdAt!.toLocal()),
                        style: TextStyle(
                          color: colors.textMuted,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (!n.isRead)
                Container(
                  width: 8,
                  height: 8,
                  margin: const EdgeInsets.only(top: 6, left: 8),
                  decoration: BoxDecoration(
                    color: accent,
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  static String _when(DateTime t) {
    final diff = DateTime.now().difference(t);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inHours < 1) return '${diff.inMinutes} min ago';
    if (diff.inDays < 1) return '${diff.inHours} h ago';
    if (diff.inDays < 7) return '${diff.inDays} d ago';
    const months = [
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
    return '${t.day} ${months[t.month - 1]} ${t.year}';
  }
}
