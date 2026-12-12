import 'package:flutter/material.dart';

import '../../../core/config/app_config.dart';
import '../../../core/data/paged.dart' show openExternal;
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';

/// Plans are paid for only on the website (Razorpay). These pieces say so
/// and open the website; they are shown only when [AppConfig.webPlans] is
/// on (not in a Google Play build).
class WebPlans {
  WebPlans._();

  /// Opens a link outside the app; replaced in tests.
  static Future<bool> Function(String url) open = openExternal;

  /// Asks first, then opens the website's plans page with [planCode]
  /// highlighted.
  static Future<void> choose(
    BuildContext context, {
    String? planCode,
    String? planName,
  }) async {
    final go = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: Text(
              planName == null ? 'Open the website?' : 'Get $planName',
            ),
            content: const Text(
              'Payment can only be made on the InsureFlowAI website, through '
              'Razorpay (UPI, cards). The website opens in your browser: sign '
              'in there with the same email or Google account you use in this '
              'app, then tap Subscribe.\n\n'
              'Once you have paid, come back here and pull down on your plan '
              'to refresh it.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Not now'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Open website'),
              ),
            ],
          ),
    );
    if (go != true) return;
    final opened = await open(AppConfig.webPlansUrl(planCode));
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Could not open the browser. Go to '
            '${AppConfig.webPlansUrl()} to change your plan.',
          ),
        ),
      );
    }
  }
}

/// "Payment only on the website" note, for the plans list.
class WebPaymentNote extends StatelessWidget {
  const WebPaymentNote({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.primary.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(AppRadius.badge),
        border: Border.all(color: colors.primary.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.language_rounded, size: 20, color: colors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Payment is only on the InsureFlowAI website. Tap "Choose on '
              'website" on a plan: the website opens and you sign in there '
              'with the same account to pay.',
              style: TextStyle(
                color: colors.textSecondary,
                fontSize: 12.5,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The button on a plan card that opens it on the website.
class ChooseOnWebsiteButton extends StatelessWidget {
  const ChooseOnWebsiteButton({
    super.key,
    required this.planCode,
    required this.planName,
  });

  final String planCode;
  final String planName;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: FilledButton.icon(
      onPressed:
          () =>
              WebPlans.choose(context, planCode: planCode, planName: planName),
      icon: const Icon(Icons.open_in_new_rounded, size: 17),
      label: const Text('Choose on website'),
    ),
  );
}
