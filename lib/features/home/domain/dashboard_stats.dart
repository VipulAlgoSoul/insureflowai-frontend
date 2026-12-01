/// The dashboard figures, mirroring `DashboardStatsView`'s `data` object
/// (`apps/dashboard/api/views.py`).
///
/// The backend already applies the role rules - an admin's `agentQuotes`
/// counts the whole book, a staff user's counts their branch, an agent's
/// counts their branch's agents - so the app renders what it is given and
/// does not re-derive any of it.
class DashboardStats {
  const DashboardStats({
    required this.myQuotes,
    required this.agentQuotes,
    required this.sentQuotes,
    required this.pendingTasks,
    required this.portfolioHealth,
  });

  final int myQuotes;
  final int agentQuotes;
  final int sentQuotes;

  /// Renewals due in the next 15 days plus anything already expired and not
  /// renewed - the backend sums both into one number.
  final int pendingTasks;

  /// Percentage, 0-100. The backend computes sent/total quotes and returns
  /// 0.0 when there are no quotes yet, so a fresh account reads 0 rather
  /// than being treated as missing data.
  final double portfolioHealth;

  static const empty = DashboardStats(
    myQuotes: 0,
    agentQuotes: 0,
    sentQuotes: 0,
    pendingTasks: 0,
    portfolioHealth: 0,
  );

  factory DashboardStats.fromJson(Map<String, dynamic> json) {
    int asInt(String key) => (json[key] as num?)?.toInt() ?? 0;
    return DashboardStats(
      myQuotes: asInt('my_quotes_count'),
      agentQuotes: asInt('agent_quotes_count'),
      sentQuotes: asInt('sent_quotes_count'),
      pendingTasks: asInt('pending_tasks_count'),
      portfolioHealth: ((json['portfolio_health'] as num?)?.toDouble() ?? 0)
          .clamp(0, 100),
    );
  }

  /// The status wording the web UI shows beside the health dial
  /// (`portfolio_health_status`). Thresholds match the dashboard view's bands.
  String get healthStatusLabel {
    if (portfolioHealth >= 75) return 'Healthy';
    if (portfolioHealth >= 50) return 'Steady';
    if (portfolioHealth > 0) return 'Needs Attention';
    return 'No Data';
  }

  bool get hasAnyActivity =>
      myQuotes > 0 || agentQuotes > 0 || sentQuotes > 0 || pendingTasks > 0;
}
