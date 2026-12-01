import 'subscription_plan.dart';

/// A user's subscription state.
///
/// Today the backend only exposes `subscription_plan` on the user row, so
/// [Subscription.fromPlan] is the live path and every other field is null.
/// The richer fields exist now so that when tomorrow's endpoints land, filling
/// them in is a parsing change in [Subscription.fromJson] - no UI rework.
class Subscription {
  const Subscription({
    required this.plan,
    this.status = SubscriptionStatus.active,
    this.startedOn,
    this.renewsOn,
    this.priceLabel,
    this.usage,
  });

  final SubscriptionPlan plan;
  final SubscriptionStatus status;
  final DateTime? startedOn;
  final DateTime? renewsOn;

  /// Pre-formatted by the server when it arrives: currency and billing period
  /// are a pricing concern, not something the client should assemble.
  final String? priceLabel;

  final SubscriptionUsage? usage;

  /// What the app can build from the user profile alone, until the dedicated
  /// endpoints exist. The plan is real; the dates and price are simply
  /// unknown, so they stay null rather than being guessed.
  factory Subscription.fromPlan(SubscriptionPlan plan) =>
      Subscription(plan: plan);

  /// Expected shape of `GET /subscriptions/current/`. Written against the
  /// Django model's field names; verify once the endpoint is live.
  factory Subscription.fromJson(Map<String, dynamic> json) {
    DateTime? date(String key) {
      final raw = json[key];
      return raw is String ? DateTime.tryParse(raw) : null;
    }

    final usageJson = json['usage'];
    return Subscription(
      plan: SubscriptionPlan.fromApi(
        (json['plan'] ?? json['subscription_plan']) as String?,
      ),
      status: SubscriptionStatus.fromApi(json['status'] as String?),
      startedOn: date('started_on'),
      renewsOn: date('renews_on'),
      priceLabel: json['price_label'] as String?,
      usage:
          usageJson is Map
              ? SubscriptionUsage.fromJson(Map<String, dynamic>.from(usageJson))
              : null,
    );
  }

  bool get isActive => status == SubscriptionStatus.active;

  /// Days until renewal, or null when the backend has not told us a date.
  int? get daysUntilRenewal {
    final renews = renewsOn;
    if (renews == null) return null;
    final now = DateTime.now();
    return renews.difference(DateTime(now.year, now.month, now.day)).inDays;
  }
}

enum SubscriptionStatus {
  active('active', 'Active'),
  trialing('trialing', 'Trial'),
  pastDue('past_due', 'Payment due'),
  cancelled('cancelled', 'Cancelled'),
  expired('expired', 'Expired');

  const SubscriptionStatus(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static SubscriptionStatus fromApi(String? value) => values.firstWhere(
    (s) => s.apiValue == value,
    orElse: () => SubscriptionStatus.active,
  );
}

/// Mirrors the backend's existing `SubscriptionUsage` model, which already
/// tracks these three counters per user per `YYYY-MM` month.
class SubscriptionUsage {
  const SubscriptionUsage({
    required this.month,
    required this.aiChats,
    required this.whatsappReminders,
    required this.quotesSaved,
  });

  /// `YYYY-MM`, matching the model's CharField.
  final String month;
  final int aiChats;
  final int whatsappReminders;
  final int quotesSaved;

  factory SubscriptionUsage.fromJson(Map<String, dynamic> json) {
    int asInt(String key) => (json[key] as num?)?.toInt() ?? 0;
    return SubscriptionUsage(
      month: json['month'] as String? ?? '',
      aiChats: asInt('ai_chats'),
      whatsappReminders: asInt('whatsapp_reminders'),
      quotesSaved: asInt('quotes_saved'),
    );
  }
}
