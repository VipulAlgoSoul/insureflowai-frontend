import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/config/app_config.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/brand_mark.dart';
import '../../auth/presentation/auth_controller.dart';
import '../domain/entitlements.dart';
import '../domain/subscription.dart';
import '../domain/subscription_plan.dart';
import '../domain/usage_allowance.dart';
import 'allowance_meter.dart';
import 'plan_badge.dart';
import 'subscription_controller.dart';
import 'web_plans.dart';

/// Shows the user's current plan and what each plan includes.
///
/// Scope note: this does not sell. Plans are paid for only on the website
/// (backend apps/billing, Razorpay); the app has no checkout. When
/// [AppConfig.webPlans] is on (the APK shared directly), it says so and each
/// paid plan has "Choose on website", which opens the website's plans page
/// with that plan highlighted ([WebPlans]). Google Play forbids links to
/// another way to pay, so a Play build turns that off and shows plan details
/// only. Pull down to re-read the plan after paying.
class SubscriptionScreen extends StatefulWidget {
  const SubscriptionScreen({super.key});

  @override
  State<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends State<SubscriptionScreen> {
  @override
  void initState() {
    super.initState();
    // Re-read the profile too: the plan may have changed on the website or
    // in the admin since the app started.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _refresh(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final controller = context.watch<SubscriptionController>();
    final currentPlan = controller.plan;

    return Scaffold(
      backgroundColor: colors.bgMain,
      appBar: AppBar(
        backgroundColor: colors.bgNav,
        title: const Text(
          'Subscription',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () => _refresh(context),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          children: [
            _CurrentPlanCard(controller: controller),
            const SizedBox(height: 22),
            Text(
              'Plans',
              style: TextStyle(
                color: colors.textMain,
                fontSize: 15.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            if (AppConfig.webPlans)
              const WebPaymentNote()
            else
              Text(
                'Plan changes are handled by your administrator for now.',
                style: TextStyle(color: colors.textMuted, fontSize: 12.3),
              ),
            const SizedBox(height: 12),
            // The admin's plans when the server sent them; otherwise the
            // built-in list, so the screen still says something offline.
            if (controller.plans.isNotEmpty)
              for (final details in controller.plans) ...[
                _PlanCard(
                  plan: details.plan,
                  details: details,
                  isCurrent: details.plan == currentPlan,
                ),
                const SizedBox(height: 10),
              ]
            else
              for (final plan in SubscriptionPlan.values) ...[
                _PlanCard(plan: plan, isCurrent: plan == currentPlan),
                const SizedBox(height: 10),
              ],
          ],
        ),
      ),
    );
  }

  /// After paying on the website: the server has the new plan.
  Future<void> _refresh(BuildContext context) async {
    final auth = context.read<AuthController>();
    final subscriptions = context.read<SubscriptionController>();
    await auth.refreshUser();
    final user = auth.user;
    if (user != null) await subscriptions.load(planFromProfile: user.plan);
  }
}

/// Paid plans the user is not on get "Choose on website".
bool _canChoose(SubscriptionPlan plan, bool isCurrent) =>
    AppConfig.webPlans && !isCurrent && plan != SubscriptionPlan.basic;

Widget _chooseButton(SubscriptionPlan plan, String name) => Padding(
  padding: const EdgeInsets.only(top: 12),
  child: ChooseOnWebsiteButton(planCode: plan.apiValue, planName: name),
);

class _CurrentPlanCard extends StatelessWidget {
  const _CurrentPlanCard({required this.controller});

  final SubscriptionController controller;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final subscription = controller.subscription;
    final usage = controller.usage;

    return AppCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Your plan',
                style: TextStyle(color: colors.textMuted, fontSize: 12.3),
              ),
              const Spacer(),
              PlanBadge(plan: subscription.plan),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            subscription.name,
            style: TextStyle(
              color: colors.textMain,
              fontSize: 26,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subscription.status.label,
            style: TextStyle(
              color: subscription.isActive ? colors.success : colors.warning,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),

          if (subscription.adminOverride) ...[
            const SizedBox(height: 12),
            Text(
              'This is an admin account, so it always has every Pro+ '
              'feature. A plan set on it takes effect only for a regular '
              'agent account.',
              style: TextStyle(
                color: colors.textSecondary,
                fontSize: 12.3,
                height: 1.4,
              ),
            ),
          ],

          // Only rendered when the server actually told us. Nothing here is
          // invented - no endpoint means no renewal date, so no row.
          if (subscription.renewsOn != null) ...[
            const SizedBox(height: 14),
            _InfoRow(
              icon: Icons.event_outlined,
              label: 'Renews on',
              value: _formatDate(subscription.renewsOn!),
            ),
          ],
          if (subscription.endsOn != null) ...[
            const SizedBox(height: 14),
            _InfoRow(
              icon: Icons.event_busy_outlined,
              label: 'Ends on',
              value: _formatDate(subscription.endsOn!),
            ),
          ],
          if (subscription.priceLabel?.isNotEmpty ?? false) ...[
            const SizedBox(height: 8),
            _InfoRow(
              icon: Icons.payments_outlined,
              label: 'Price',
              value: subscription.priceLabel!,
            ),
          ],

          if (usage?.allowance case final allowance?) ...[
            const SizedBox(height: 18),
            Divider(color: colors.border, height: 1),
            const SizedBox(height: 14),
            _AllowanceSection(allowance: allowance),
          ] else if (usage != null) ...[
            const SizedBox(height: 18),
            Divider(color: colors.border, height: 1),
            const SizedBox(height: 14),
            Text(
              'This month (${usage.month})',
              style: TextStyle(
                color: colors.textSecondary,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            _UsageRow(
              label: 'AI chats',
              used: usage.aiChats,
              limit: controller.limitFor('ai_chats'),
            ),
            _UsageRow(
              label: 'WhatsApp reminders',
              used: usage.whatsappReminders,
              limit: controller.limitFor('whatsapp_reminders'),
            ),
            _UsageRow(
              label: 'Quotes saved',
              used: usage.quotesSaved,
              limit: controller.limitFor('quotes_saved'),
            ),
          ] else ...[
            const SizedBox(height: 14),
            Text(
              'Usage tracking appears here once the subscription API is '
              'connected.',
              style: TextStyle(
                color: colors.textMuted,
                fontSize: 11.8,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }

  static String _formatDate(DateTime date) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec', //
    ];
    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }
}

/// "This month" on the current plan card: the allowance meters, when it
/// resets, and one plain sentence when something is paused or nearly used
/// up. Facts only; no call to upgrade (see [SubscriptionScreen]).
class _AllowanceSection extends StatelessWidget {
  const _AllowanceSection({required this.allowance});

  final UsageAllowance allowance;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final reset = allowance.resetsOn;
    final status = allowanceStatusLine(allowance);
    final exhausted = [
      allowance.tokens,
      allowance.documents,
      allowance.quotes,
    ].any((i) => i?.state == AllowanceState.exhausted);
    final tone = exhausted ? colors.danger : colors.warning;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              'This month',
              style: TextStyle(
                color: colors.textSecondary,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
            if (reset != null)
              Text(
                'Resets ${formatDayMonth(reset)}',
                style: TextStyle(color: colors.textMuted, fontSize: 11.5),
              ),
          ],
        ),
        if (status != null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: tone.withValues(alpha: 0.10),
              border: Border.all(color: tone.withValues(alpha: 0.30)),
              borderRadius: BorderRadius.circular(AppRadius.badge),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.data_usage_rounded, size: 17, color: tone),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    status,
                    style: TextStyle(
                      color: colors.textMain,
                      fontSize: 12.3,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 2),
        AllowanceMeters(allowance: allowance),
      ],
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.plan, required this.isCurrent, this.details});

  final SubscriptionPlan plan;
  final bool isCurrent;

  /// The admin's plan; null offline, when the built-in list is shown.
  final PlanDetails? details;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final d = details;
    if (d != null) return _AdminPlanCard(details: d, isCurrent: isCurrent);
    final features = Entitlements(plan).exclusiveToThisPlan;
    final accent = isCurrent ? colors.primary : colors.border;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.bgCard,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
          color: isCurrent ? accent.withValues(alpha: 0.5) : colors.border,
          width: isCurrent ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                plan.label,
                style: TextStyle(
                  color: colors.textMain,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 8),
              if (isCurrent)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'CURRENT',
                    style: TextStyle(
                      color: colors.primary,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
            ],
          ),
          if (features.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              plan == SubscriptionPlan.basic
                  ? 'Includes'
                  : 'Everything below, plus',
              style: TextStyle(color: colors.textMuted, fontSize: 11.5),
            ),
            const SizedBox(height: 8),
            for (final feature in features)
              Padding(
                padding: const EdgeInsets.only(bottom: 7),
                child: Row(
                  children: [
                    Icon(Icons.check, size: 14, color: colors.success),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        feature.label,
                        style: TextStyle(
                          color: colors.textSecondary,
                          fontSize: 12.3,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
          if (_canChoose(plan, isCurrent)) _chooseButton(plan, plan.label),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      children: [
        Icon(icon, size: 15, color: colors.textMuted),
        const SizedBox(width: 8),
        Text(label, style: TextStyle(color: colors.textMuted, fontSize: 12.3)),
        const Spacer(),
        Text(
          value,
          style: TextStyle(
            color: colors.textMain,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _UsageRow extends StatelessWidget {
  const _UsageRow({
    required this.label,
    required this.used,
    required this.limit,
  });

  final String label;
  final int used;

  /// null means unmetered on this plan.
  final int? limit;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final cap = limit;
    // Guard the divide: a zero cap (Basic's WhatsApp allowance) would make
    // used/cap infinite.
    final fraction =
        (cap == null || cap == 0)
            ? 0.0
            : (used / cap).clamp(0.0, 1.0).toDouble();
    final isOver = cap != null && cap > 0 && used >= cap;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(color: colors.textSecondary, fontSize: 12.2),
                ),
              ),
              Text(
                cap == null
                    ? '$used · Unlimited'
                    : cap == 0
                    ? 'Not included'
                    : '$used / $cap',
                style: TextStyle(
                  color: isOver ? colors.warning : colors.textMuted,
                  fontSize: 11.8,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          if (cap != null && cap > 0) ...[
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: fraction,
                minHeight: 5,
                backgroundColor: colors.bgControl,
                color: isOver ? colors.warning : colors.primary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// "50% off · ₹150 for the first month, then ₹300 a month" on a plan card.
class _OfferBanner extends StatelessWidget {
  const _OfferBanner({required this.offer});

  final PlanOffer offer;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colors.success.withValues(alpha: 0.10),
        border: Border.all(color: colors.success.withValues(alpha: 0.35)),
        borderRadius: BorderRadius.circular(AppRadius.badge),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.local_offer_outlined, size: 16, color: colors.success),
              const SizedBox(width: 8),
              Text(
                offer.label,
                style: TextStyle(
                  color: colors.success,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${offer.priceLabel} ${offer.terms}',
            style: TextStyle(
              color: colors.textMain,
              fontSize: 12.5,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }
}

/// A plan card from the admin's Subscription plans: name, price, what's
/// included, each server-checked feature ticked or crossed, and the limits.
class _AdminPlanCard extends StatelessWidget {
  const _AdminPlanCard({required this.details, required this.isCurrent});

  final PlanDetails details;
  final bool isCurrent;

  static const _limitLabels = {
    'quotes_saved': 'Quotes / month',
    'ai_chats': 'AI chats / month',
    'whatsapp_reminders': 'WhatsApp reminders / month',
  };

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final d = details;
    // A Play build has nowhere to buy the plan, so it shows no offer.
    final offer = AppConfig.webPlans && !isCurrent ? d.offer : null;

    Widget line(
      IconData icon,
      Color color,
      String text, {
      bool muted = false,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: muted ? colors.textMuted : colors.textSecondary,
                fontSize: 12.3,
              ),
            ),
          ),
        ],
      ),
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.bgCard,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
          color:
              isCurrent ? colors.primary.withValues(alpha: 0.5) : colors.border,
          width: isCurrent ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(
                child: Text(
                  d.name,
                  style: TextStyle(
                    color: colors.textMain,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (isCurrent)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'CURRENT',
                    style: TextStyle(
                      color: colors.primary,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              const Spacer(),
              if (d.priceLabel.isNotEmpty)
                Text(
                  d.priceLabel,
                  style: TextStyle(
                    color: offer == null ? colors.textMain : colors.textMuted,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    decoration:
                        offer == null ? null : TextDecoration.lineThrough,
                  ),
                ),
            ],
          ),
          if (offer != null) ...[
            const SizedBox(height: 10),
            _OfferBanner(offer: offer),
          ],
          if (d.tagline.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              d.tagline,
              style: TextStyle(color: colors.textMuted, fontSize: 12),
            ),
          ],
          const SizedBox(height: 12),
          for (final item in d.included)
            line(Icons.check, colors.success, item),
          // The server-checked features, from the admin's checkboxes.
          for (final e in d.features.entries)
            e.value
                ? line(
                  Icons.check,
                  colors.success,
                  d.featureLabels[e.key] ?? e.key,
                )
                : line(
                  Icons.close,
                  colors.textMuted,
                  d.featureLabels[e.key] ?? e.key,
                  muted: true,
                ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final e in _limitLabels.entries)
                if (d.limits.containsKey(e.key))
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: colors.bgControl,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${e.value}: ${d.limits[e.key] ?? 'Unlimited'}',
                      style: TextStyle(
                        color: colors.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ),
            ],
          ),
          if (_canChoose(d.plan, isCurrent)) _chooseButton(d.plan, d.name),
        ],
      ),
    );
  }
}
