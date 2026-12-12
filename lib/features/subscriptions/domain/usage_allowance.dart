/// What the agent may still use this month: `usage.allowance` from
/// `GET /subscriptions/usage/` (backend `users/services/allowance.py`).
///
/// allowed = plan limit x usable % (the LashwanaAI model's, for tokens).
/// The server enforces it: LashwanaAI is refused when tokens or documents
/// run out. This copy only decides what the app shows.
class UsageAllowance {
  const UsageAllowance({
    required this.month,
    required this.items,
    this.resetsOn,
  });

  factory UsageAllowance.fromJson(Map<String, dynamic> json) {
    final raw = json['items'];
    return UsageAllowance(
      month: json['month'] as String? ?? '',
      resetsOn: DateTime.tryParse(json['resets_on'] as String? ?? ''),
      items: {
        if (raw is Map)
          for (final e in raw.entries)
            if (e.value is Map)
              '${e.key}': AllowanceItem.fromJson(
                Map<String, dynamic>.from(e.value as Map),
              ),
      },
    );
  }

  final String month;
  final DateTime? resetsOn;

  /// `ai_input_tokens`, `ai_output_tokens`, `documents`, `quotes`.
  final Map<String, AllowanceItem> items;

  AllowanceItem? get inputTokens => items['ai_input_tokens'];
  AllowanceItem? get outputTokens => items['ai_output_tokens'];
  AllowanceItem? get documents => items['documents'];
  AllowanceItem? get quotes => items['quotes'];

  /// The fuller of the two token counts: LashwanaAI stops when either runs out.
  AllowanceItem? get tokens {
    final a = inputTokens, b = outputTokens;
    if (a == null) return b;
    if (b == null) return a;
    return b.rank > a.rank ? b : a;
  }
}

enum AllowanceState {
  ok,
  warning,
  exhausted,
  unlimited;

  static AllowanceState fromApi(String? value) => values.firstWhere(
    (s) => s.name == value,
    orElse: () => AllowanceState.unlimited,
  );
}

class AllowanceItem {
  const AllowanceItem({
    required this.label,
    required this.used,
    required this.state,
    this.allowed,
    this.remaining,
    this.percent,
  });

  factory AllowanceItem.fromJson(Map<String, dynamic> json) {
    int? asInt(String key) => (json[key] as num?)?.toInt();
    return AllowanceItem(
      label: json['label'] as String? ?? '',
      used: asInt('used') ?? 0,
      allowed: asInt('allowed'),
      remaining: asInt('remaining'),
      percent: asInt('percent'),
      state: AllowanceState.fromApi(json['state'] as String?),
    );
  }

  final String label;
  final int used;

  /// What the agent may use; null = unlimited.
  final int? allowed;
  final int? remaining;

  /// 0-100 of [allowed]; null = unlimited.
  final int? percent;
  final AllowanceState state;

  bool get unlimited => allowed == null;

  int get rank =>
      (state == AllowanceState.exhausted ? 1000 : 0) + (percent ?? -1);
}

/// 1234 -> "1,234"; 15300 -> "15.3K"; 2500000 -> "2.5M".
String compactCount(int n) {
  String trim(double v) =>
      v.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');
  if (n >= 1000000) return '${trim(n / 1000000)}M';
  if (n >= 10000) return '${trim(n / 1000)}K';
  final s = n.toString();
  return s.length > 3
      ? '${s.substring(0, s.length - 3)},${s.substring(s.length - 3)}'
      : s;
}
