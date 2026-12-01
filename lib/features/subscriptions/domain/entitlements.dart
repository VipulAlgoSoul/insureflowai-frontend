import 'subscription_plan.dart';

/// Features that can be gated by plan.
enum Feature {
  motorQuotes,
  healthQuotes,
  homeQuotes,
  insureSnapInspections,
  ocrScan,
  aiChat,
  whatsappReminders,
  knowledgeBase,
  reports,
  crm,
  bulkRenewals,
}

/// Which plan each feature needs, and the monthly caps that go with it.
///
/// **Client-side gating is a UX affordance, not security.** It exists so the
/// app can grey out a tile and offer an upgrade instead of letting a user walk
/// into a 403. The backend must enforce the same rules independently - never
/// treat an [Entitlements] answer as authorisation for anything.
///
/// The thresholds below are a first cut: the backend has the plan choices and
/// a `SubscriptionUsage` counter for ai_chats / whatsapp_reminders /
/// quotes_saved, but no limits table yet. Reconcile this map with the real
/// plan matrix when the subscription endpoints land - it is deliberately the
/// only place the rules are written down.
class Entitlements {
  const Entitlements(this.plan);

  final SubscriptionPlan plan;

  static const Map<Feature, SubscriptionPlan> _minimumPlan = {
    // Core quoting is available on every plan.
    Feature.motorQuotes: SubscriptionPlan.basic,
    Feature.healthQuotes: SubscriptionPlan.basic,
    Feature.homeQuotes: SubscriptionPlan.basic,
    Feature.knowledgeBase: SubscriptionPlan.basic,
    Feature.insureSnapInspections: SubscriptionPlan.basic,
    // Pro adds the automation and AI surface.
    Feature.ocrScan: SubscriptionPlan.pro,
    Feature.aiChat: SubscriptionPlan.pro,
    Feature.whatsappReminders: SubscriptionPlan.pro,
    Feature.crm: SubscriptionPlan.pro,
    // Pro+ adds the book-level tooling.
    Feature.reports: SubscriptionPlan.advanced,
    Feature.bulkRenewals: SubscriptionPlan.advanced,
  };

  /// Monthly caps, keyed to the `SubscriptionUsage` counters that already
  /// exist server-side. `null` means unmetered on that plan.
  static const Map<SubscriptionPlan, Map<String, int?>> monthlyLimits = {
    SubscriptionPlan.basic: {
      'ai_chats': 20,
      'whatsapp_reminders': 0,
      'quotes_saved': 50,
    },
    SubscriptionPlan.pro: {
      'ai_chats': 300,
      'whatsapp_reminders': 500,
      'quotes_saved': 1000,
    },
    SubscriptionPlan.advanced: {
      'ai_chats': null,
      'whatsapp_reminders': null,
      'quotes_saved': null,
    },
  };

  bool allows(Feature feature) {
    final required = _minimumPlan[feature];
    // An unmapped feature is treated as available: the alternative is a new
    // Feature value silently locking an existing screen.
    if (required == null) return true;
    return plan.atLeast(required);
  }

  /// The plan a user must move to for [feature], or null if already entitled.
  SubscriptionPlan? requiredPlanFor(Feature feature) {
    if (allows(feature)) return null;
    return _minimumPlan[feature];
  }

  /// Monthly cap for one of the usage counters, null when unmetered.
  int? limitFor(String usageKey) => monthlyLimits[plan]?[usageKey];

  /// Features this plan unlocks that the one below it does not - the
  /// "what you get" list on an upgrade screen.
  List<Feature> get exclusiveToThisPlan =>
      _minimumPlan.entries
          .where((e) => e.value == plan)
          .map((e) => e.key)
          .toList();
}

/// Display strings for [Feature], kept beside the enum so an upgrade screen
/// does not have to switch on it.
extension FeatureLabel on Feature {
  String get label => switch (this) {
    Feature.motorQuotes => 'Motor quotes',
    Feature.healthQuotes => 'Health quotes',
    Feature.homeQuotes => 'Home quotes',
    Feature.insureSnapInspections => 'InsureSnap inspections',
    Feature.ocrScan => 'OCR document scan',
    Feature.aiChat => 'AI assistant',
    Feature.whatsappReminders => 'WhatsApp reminders',
    Feature.knowledgeBase => 'Knowledge base',
    Feature.reports => 'Reports & analytics',
    Feature.crm => 'CRM pipeline',
    Feature.bulkRenewals => 'Bulk renewal processing',
  };
}
