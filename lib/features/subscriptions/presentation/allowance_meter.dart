import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../domain/usage_allowance.dart';

/// This month's allowance, one meter per metric: LashwanaAI tokens,
/// documents and quotes against the plan (`usage.allowance` from
/// `GET /subscriptions/usage/`, backend `users/services/allowance.py`).
///
/// Used by the profile menu and the Subscription screen. It states facts
/// only: plans are bought on the website, and Google Play forbids pointing to
/// another way to pay, so nothing here asks the user to upgrade.
class AllowanceMeters extends StatelessWidget {
  const AllowanceMeters({required this.allowance, super.key});

  final UsageAllowance allowance;

  @override
  Widget build(BuildContext context) {
    final tokens = allowance.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (tokens != null)
          AllowanceMeter(
            icon: Icons.auto_awesome_outlined,
            label: 'LashwanaAI',
            item: tokens,
            detail: tokenDetail(allowance),
          ),
        if (allowance.documents != null)
          AllowanceMeter(
            icon: Icons.description_outlined,
            label: 'Documents',
            item: allowance.documents!,
          ),
        if (allowance.quotes != null)
          AllowanceMeter(
            icon: Icons.request_quote_outlined,
            label: 'Quotes',
            item: allowance.quotes!,
          ),
      ],
    );
  }

  /// "In 12.3K/90K · Out 4K/90K tokens": both counts, since either one
  /// running out pauses LashwanaAI.
  static String? tokenDetail(UsageAllowance a) {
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

/// What a used-up or nearly used-up allowance means, as one plain sentence,
/// e.g. "LashwanaAI is paused until 1 Jan." Null while everything is fine.
String? allowanceStatusLine(UsageAllowance a) {
  final reset = a.resetsOn;
  final until = reset == null ? '' : ' until ${formatDayMonth(reset)}';
  final notes = <String>[
    if (a.tokens?.state == AllowanceState.exhausted)
      'LashwanaAI is paused$until.'
    else if (a.tokens?.state == AllowanceState.warning)
      "You have used ${a.tokens!.percent}% of this month's LashwanaAI "
          'allowance.',
    if (a.documents?.state == AllowanceState.exhausted)
      'Document uploads to LashwanaAI are paused$until.',
    if (a.quotes?.state == AllowanceState.exhausted)
      "You have generated all the quotes included in this month's plan.",
  ];
  return notes.isEmpty ? null : notes.join(' ');
}

/// 1 Jan, 15 Mar.
String formatDayMonth(DateTime d) {
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec', //
  ];
  return '${d.day} ${months[d.month - 1]}';
}

/// One metric: label, percent (or "Used up" / "Unlimited"), a bar coloured
/// by state, and "used of allowed" (or [detail]) underneath.
class AllowanceMeter extends StatelessWidget {
  const AllowanceMeter({
    required this.icon,
    required this.label,
    required this.item,
    this.detail,
    super.key,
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
