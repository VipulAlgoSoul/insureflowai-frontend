import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../domain/subscription_plan.dart';

/// The plan chip in the dashboard top bar. Shows [SubscriptionPlan.label], so
/// `advanced` correctly reads "Pro+".
class PlanBadge extends StatelessWidget {
  const PlanBadge({super.key, required this.plan, this.onTap});

  final SubscriptionPlan plan;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accent = switch (plan) {
      SubscriptionPlan.basic => colors.textMuted,
      SubscriptionPlan.pro => colors.accentBlue,
      SubscriptionPlan.advanced => colors.primary,
    };

    return Semantics(
      button: onTap != null,
      label: '${plan.label} plan',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: accent.withValues(alpha: 0.3)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                plan.isPaid
                    ? Icons.workspace_premium
                    : Icons.workspace_premium_outlined,
                size: 13,
                color: accent,
              ),
              const SizedBox(width: 5),
              Text(
                plan.label,
                style: TextStyle(
                  color: accent,
                  fontSize: 11.2,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
