import 'dart:ui' show Color;

import '../../../core/data/paged.dart';

/// A row of My Quotes (motor and health quotes merged, newest first).
class QuoteRow {
  const QuoteRow({
    required this.pk,
    required this.kind,
    required this.name,
    required this.mobile,
    required this.product,
    required this.premium,
    required this.premiumPeriod,
    required this.status,
    required this.createdAt,
    required this.initials,
    required this.iconKind,
    required this.agentName,
  });

  factory QuoteRow.fromJson(Map<String, dynamic> j) => QuoteRow(
    pk: asInt(j['pk']) ?? 0,
    kind: asString(j['kind']),
    name: asString(j['name']),
    mobile: asString(j['mobile']),
    product: asString(j['product']),
    premium: asDouble(j['premium']),
    premiumPeriod: asString(j['premium_period']),
    status: asString(j['status']),
    createdAt: asDate(j['created_at']),
    initials: asString(j['initials']),
    iconKind: asString(j['icon_kind']),
    agentName: asString(j['agent_name']),
  );

  final int pk;

  /// `car` or `product`: which table, and which detail route.
  final String kind;
  final String name;
  final String mobile;
  final String product;
  final double? premium;
  final String premiumPeriod;
  final String status;
  final DateTime? createdAt;
  final String initials;
  final String iconKind;
  final String agentName;

  String get statusLabel => quoteStatusLabel(status);

  QuoteRow withStatus(String s) => QuoteRow(
    pk: pk,
    kind: kind,
    name: name,
    mobile: mobile,
    product: product,
    premium: premium,
    premiumPeriod: premiumPeriod,
    status: s,
    createdAt: createdAt,
    initials: initials,
    iconKind: iconKind,
    agentName: agentName,
  );
}

class QuoteSummary {
  const QuoteSummary({
    this.metrics = const {},
    this.pipeline = const [],
    this.statusChoices = const [],
    this.productChoices = const [],
  });

  factory QuoteSummary.fromJson(Map<String, dynamic> j) => QuoteSummary(
    metrics: asCounts(j['metrics']),
    pipeline: [
      if (j['pipeline'] is List)
        for (final p in (j['pipeline'] as List).whereType<Map>())
          (
            label: asString(p['label']),
            count: asInt(p['count']) ?? 0,
            pct: asDouble(p['pct']) ?? 0,
            color: asString(p['color']),
          ),
    ],
    statusChoices: Choice.listFrom(j['status_choices']),
    productChoices: Choice.listFrom(j['product_choices']),
  );

  final Map<String, int> metrics;
  final List<({String label, int count, double pct, String color})> pipeline;
  final List<Choice> statusChoices;
  final List<Choice> productChoices;
}

/// One quote's detail. Motor quotes carry the web detail page's sections
/// (`hero`, `spec`, `addons`, `premium`); health quotes their stored
/// display rows (`risk_details`, `premium_summary`).
class QuoteDetail {
  const QuoteDetail(this.json);

  final Map<String, dynamic> json;

  int get pk => asInt(json['pk']) ?? 0;
  String get kind => asString(json['kind']);
  String get name => asString(json['name']);
  String get mobile => asString(json['mobile']);
  String get product => asString(json['product']);
  String get status => asString(json['status']);
  double? get totalPremium => asDouble(json['total_premium']);
  DateTime? get createdAt => asDate(json['created_at']);
  bool get canEdit => json['can_edit'] == true;
  Map<String, dynamic> get detail =>
      json['detail'] is Map
          ? Map<String, dynamic>.from(json['detail'] as Map)
          : const {};
  String get publicUrl => asString(detail['public_url']);

  /// Titled groups of label/value rows, whichever kind of quote this is.
  List<(String, List<(String, String)>)> get sections {
    final d = detail;
    if (kind == 'car') {
      final hero = _map(d['hero']);
      final client = _map(d['client']);
      final premium = _map(d['premium']);
      return [
            (
              'Vehicle',
              [
                _pair('Vehicle', hero['vehicle_label']),
                _pair('Type', hero['vehicle_type_label']),
                _pair('Registration', hero['reg_no']),
                _pair('IDV', hero['idv'], money: true),
                _pair(
                  'NCB',
                  hero['ncb_pct'] == null ? null : '${hero['ncb_pct']}%',
                ),
                _pair('Zone', hero['zone_label']),
                _pair('Fuel', hero['fuel_label']),
              ],
            ),
            ('Specification', _rows(_map(d['spec'])['spec_rows'])),
            ('Add-ons', _rows(d['addons'])),
            (
              'Premium',
              [
                _pair('Own damage', premium['od_premium_only'], money: true),
                _pair('Third party', premium['tp_premium'], money: true),
                _pair('Add-ons', premium['addon_premium'], money: true),
                _pair('Net premium', premium['net_premium'], money: true),
                _pair('GST', premium['gst'], money: true),
                _pair('Total', premium['total_premium'], money: true),
              ],
            ),
            (
              'Customer',
              [
                _pair('Name', client['proposer_name']),
                _pair('Mobile', client['mobile']),
                _pair('Email', client['email']),
              ],
            ),
            (
              'Quote',
              [
                _pair('Quote no.', d['quote_no']),
                _pair('Valid until', d['valid_until']),
                _pair('Policy term', d['policy_term']),
              ],
            ),
          ]
          .map((s) => (s.$1, s.$2.where((r) => r.$2.isNotEmpty).toList()))
          .where((s) => s.$2.isNotEmpty)
          .toList();
    }
    return [
      ('Risk details', _rows(d['risk_details'])),
      ('Add-ons', _rows(d['addons'])),
      ('Premium summary', _rows(d['premium_summary'])),
    ].where((s) => s.$2.isNotEmpty).toList();
  }

  static Map<String, dynamic> _map(Object? v) =>
      v is Map ? Map<String, dynamic>.from(v) : const {};

  static (String, String) _pair(String label, Object? v, {bool money = false}) {
    if (v == null || v == '' || v is Map || v is List) return (label, '');
    final n = money ? asDouble(v) : null;
    return (label, n != null ? '₹${_group(n)}' : '$v');
  }

  /// `[{label, value}]` or `[{name, price}]` rows, as the backend stores them.
  static List<(String, String)> _rows(Object? raw) =>
      [
        if (raw is List)
          for (final r in raw.whereType<Map>())
            (
              asString(r['label'] ?? r['name'] ?? r['desc']),
              asString(r['value'] ?? r['price'] ?? r['amount'] ?? ''),
            ),
      ].where((r) => r.$1.isNotEmpty).toList();

  static String _group(double n) {
    final s = n.toStringAsFixed(n == n.roundToDouble() ? 0 : 2);
    final dot = s.indexOf('.');
    final whole = dot == -1 ? s : s.substring(0, dot);
    final frac = dot == -1 ? '' : s.substring(dot);
    if (whole.length <= 3) return '$whole$frac';
    final head = whole.substring(0, whole.length - 3);
    final parts = <String>[];
    for (var end = head.length; end > 0; end -= 2) {
      parts.insert(0, head.substring(end - 2 < 0 ? 0 : end - 2, end));
    }
    return '${parts.join(',')},${whole.substring(whole.length - 3)}$frac';
  }
}

String quoteStatusLabel(String s) =>
    s.isEmpty ? '' : '${s[0].toUpperCase()}${s.substring(1)}';

Color quoteStatusColor(String status) => switch (status) {
  'saved' => const Color(0xFFF59E0B),
  'sent' => const Color(0xFF3B82F6),
  'contacted' => const Color(0xFF8B5CF6),
  'converted' => const Color(0xFF10B981),
  'lost' => const Color(0xFFEF4444),
  _ => const Color(0xFF64748B),
};
