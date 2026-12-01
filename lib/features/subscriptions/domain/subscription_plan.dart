/// `CustomUser.SubscriptionPlan` on the backend.
///
/// Note the mismatch that already exists server-side and is intentional:
/// the stored value is `advanced` but its human label is **"Pro+"**. Keep
/// [apiValue] for anything going over the wire and [label] for anything a
/// user reads - never show `name`.
enum SubscriptionPlan {
  basic('basic', 'Basic'),
  pro('pro', 'Pro'),
  advanced('advanced', 'Pro+');

  const SubscriptionPlan(this.apiValue, this.label);

  final String apiValue;
  final String label;

  /// Unknown/missing values fall back to `basic`, matching the model default,
  /// so a plan added server-side cannot accidentally unlock paid features in
  /// an older build.
  static SubscriptionPlan fromApi(String? value) => values.firstWhere(
    (p) => p.apiValue == value,
    orElse: () => SubscriptionPlan.basic,
  );

  /// Rank for comparisons. Higher is more capable.
  int get rank => switch (this) {
    SubscriptionPlan.basic => 0,
    SubscriptionPlan.pro => 1,
    SubscriptionPlan.advanced => 2,
  };

  bool get isPaid => this != SubscriptionPlan.basic;

  /// True when this plan is at least as capable as [other].
  bool atLeast(SubscriptionPlan other) => rank >= other.rank;

  SubscriptionPlan? get nextUpgrade => switch (this) {
    SubscriptionPlan.basic => SubscriptionPlan.pro,
    SubscriptionPlan.pro => SubscriptionPlan.advanced,
    SubscriptionPlan.advanced => null,
  };
}
