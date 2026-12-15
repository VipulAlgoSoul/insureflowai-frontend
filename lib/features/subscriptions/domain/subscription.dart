import 'subscription_plan.dart';
import 'usage_allowance.dart';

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
    this.endsOn,
    this.priceLabel,
    this.usage,
    this.details,
    this.adminOverride = false,
  });

  final SubscriptionPlan plan;
  final SubscriptionStatus status;
  final DateTime? startedOn;
  final DateTime? renewsOn;

  /// When a paid plan stops: set when it will not renew (cancelled, or the
  /// renewal payment failed). Null while it renews.
  final DateTime? endsOn;

  /// Pre-formatted by the server when it arrives: currency and billing period
  /// are a pricing concern, not something the client should assemble.
  final String? priceLabel;

  final SubscriptionUsage? usage;

  /// The plan as the superuser set it in the admin (name, limits, features),
  /// when the server sent it.
  final PlanDetails? details;

  /// True when the server gives this account Pro+ whatever plan is set on
  /// it: admin accounts and the ALWAYS_ADVANCED_EMAILS list. Changing the
  /// account's plan then changes nothing the user can see.
  final bool adminOverride;

  /// The name to show: the admin's (e.g. "Gold") when known.
  String get name => details?.name ?? plan.label;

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
    final hasDetails = json['features'] is Map || json['limits'] is Map;
    return Subscription(
      details: hasDetails ? PlanDetails.fromJson(json) : null,
      plan: SubscriptionPlan.fromApi(
        (json['plan'] ?? json['subscription_plan']) as String?,
      ),
      status: SubscriptionStatus.fromApi(json['status'] as String?),
      startedOn: date('started_on'),
      renewsOn: date('renews_on'),
      endsOn: date('ends_on'),
      priceLabel: json['price_label'] as String?,
      adminOverride: json['is_admin_override'] == true,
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

/// One plan from `GET /subscriptions/plans/` (the admin's Subscription
/// plans table). Every feature in [features] is enforced by the server; this
/// copy only decides what the app shows.
class PlanDetails {
  const PlanDetails({
    required this.plan,
    required this.name,
    this.tagline = '',
    this.priceLabel = '',
    this.included = const [],
    this.limits = const {},
    this.features = const {},
    this.featureLabels = const {},
    this.offer,
  });

  factory PlanDetails.fromJson(Map<String, dynamic> json) {
    Map<String, dynamic> map(Object? v) =>
        v is Map ? Map<String, dynamic>.from(v) : const {};
    final plan = SubscriptionPlan.fromApi(
      (json['plan'] ?? json['subscription_plan']) as String?,
    );
    return PlanDetails(
      plan: plan,
      name:
          (json['name'] as String?)?.trim().isNotEmpty == true
              ? json['name'] as String
              : plan.label,
      tagline: json['tagline'] as String? ?? '',
      priceLabel: json['price_label'] as String? ?? '',
      included: [
        for (final item in (json['included'] as List? ?? const [])) '$item',
      ],
      limits: {
        for (final e in map(json['limits']).entries)
          e.key: (e.value as num?)?.toInt(),
      },
      features: {
        for (final e in map(json['features']).entries) e.key: e.value == true,
      },
      featureLabels: {
        for (final e in map(json['feature_labels']).entries)
          e.key: '${e.value}',
      },
      offer:
          json['offer'] is Map
              ? PlanOffer.fromJson(
                Map<String, dynamic>.from(json['offer'] as Map),
              )
              : null,
    );
  }

  final SubscriptionPlan plan;
  final String name;
  final String tagline;
  final String priceLabel;
  final List<String> included;

  /// `quotes_saved`, `ai_chats`, `whatsapp_reminders`; null = unlimited.
  final Map<String, int?> limits;
  final Map<String, bool> features;
  final Map<String, String> featureLabels;

  /// A running discount. The server sends it only to users on a lower plan,
  /// so the app shows whatever it gets and decides nothing.
  final PlanOffer? offer;
}

/// A plan's discount, worded by the server: "50% off", "₹150",
/// "for the first month, then ₹300 a month".
class PlanOffer {
  const PlanOffer({
    required this.label,
    required this.priceLabel,
    required this.terms,
  });

  factory PlanOffer.fromJson(Map<String, dynamic> json) => PlanOffer(
    label: json['label'] as String? ?? '',
    priceLabel: json['price_label'] as String? ?? '',
    terms: json['terms'] as String? ?? '',
  );

  final String label;
  final String priceLabel;
  final String terms;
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
    this.allowance,
  });

  /// `YYYY-MM`, matching the model's CharField.
  final String month;
  final int aiChats;
  final int whatsappReminders;
  final int quotesSaved;

  /// What is left this month against the plan's limits; null on an older
  /// server.
  final UsageAllowance? allowance;

  factory SubscriptionUsage.fromJson(Map<String, dynamic> json) {
    int asInt(String key) => (json[key] as num?)?.toInt() ?? 0;
    return SubscriptionUsage(
      month: json['month'] as String? ?? '',
      aiChats: asInt('ai_chats'),
      whatsappReminders: asInt('whatsapp_reminders'),
      quotesSaved: asInt('quotes_saved'),
      allowance:
          json['allowance'] is Map
              ? UsageAllowance.fromJson(
                Map<String, dynamic>.from(json['allowance'] as Map),
              )
              : null,
    );
  }
}
