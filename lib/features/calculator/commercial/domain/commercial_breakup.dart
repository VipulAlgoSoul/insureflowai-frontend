import 'commercial_rules.dart';

/// The web's View Breakup and premium sidebar, from the engine's result.
///
/// [cvBreakupSpec] is the page's `cvBreakupSpec` JSON block, row for row:
/// each row names the result keys it adds and subtracts. The backend's
/// `tests_commercial_breakup` checks that same block against the engine, so
/// keep the two identical.
class BreakupPart {
  const BreakupPart(
    this.label, {
    this.plus = const [],
    this.minus = const [],
    this.always = false,
  });

  final String label;
  final List<String> plus;
  final List<String> minus;
  final bool always;

  /// A row with nothing to add is a deduction (shown green, with a minus).
  bool get deduct => plus.isEmpty;
}

class BreakupSectionSpec {
  const BreakupSectionSpec({
    required this.title,
    required this.subtotalLabel,
    required this.subtotal,
    this.rows = const [],
    this.addons = false,
  });

  final String title;
  final String subtotalLabel;
  final BreakupPart subtotal;
  final List<BreakupPart> rows;
  final bool addons;
}

const cvBreakupSpec = [
  BreakupSectionSpec(
    title: 'Own Damage',
    subtotalLabel: 'Own Damage Premium',
    subtotal: BreakupPart('', plus: ['od_premium'], minus: ['addon_total']),
    rows: [
      BreakupPart(
        'Basic OD (on IDV)',
        plus: ['basic_od', 'od_disc_amt'],
        minus: ['gvw_loading_premium', 'seating_surcharge_premium'],
        always: true,
      ),
      BreakupPart('GVW Loading', plus: ['gvw_loading_premium']),
      BreakupPart('Seating Surcharge', plus: ['seating_surcharge_premium']),
      BreakupPart('OD Discount', minus: ['od_disc_amt']),
      BreakupPart('Electrical Fittings SI', plus: ['electrical_premium']),
      BreakupPart(
        'Non-Electrical Accessories SI',
        plus: ['nonelec_accessories_premium'],
      ),
      BreakupPart('IMT 23', plus: ['imt23_premium']),
      BreakupPart('Additional Towing', plus: ['towing_premium']),
      BreakupPart('NCB Discount', minus: ['ncb_amt']),
      BreakupPart('Anti-Theft Discount', minus: ['antitheft_disc']),
      BreakupPart('Inbuilt Bi-Fuel CNG/LPG', plus: ['bifuel_od_premium']),
      BreakupPart('External CNG/LPG Kit SI', plus: ['ext_cng_od_premium']),
      BreakupPart('Wall Charger', plus: ['wall_charger_premium']),
      BreakupPart('Geographical Extension', plus: ['geo_extension_premium']),
      BreakupPart('War Risk', plus: ['war_risk_premium']),
    ],
  ),
  BreakupSectionSpec(
    title: 'Add-Ons',
    subtotalLabel: 'Add-Ons Total',
    subtotal: BreakupPart('', plus: ['addon_total']),
    addons: true,
  ),
  BreakupSectionSpec(
    title: 'Liability / PA Covers',
    subtotalLabel: 'Third Party Premium',
    subtotal: BreakupPart('', plus: ['tp_total_premium']),
    rows: [
      BreakupPart('Basic Third Party (TP)', plus: ['tp_premium'], always: true),
      BreakupPart('Passenger TP (per seat)', plus: ['tp_per_seat_premium']),
      BreakupPart('External CNG/LPG Kit TP', plus: ['ext_cng_tp_premium']),
      BreakupPart('Inbuilt Bi-Fuel TP', plus: ['bifuel_tp_premium']),
      BreakupPart('LL to Paid Driver', plus: ['ll_premium']),
      BreakupPart('LL to Conductor', plus: ['ll_conductor_premium']),
      BreakupPart(
        'LL to Non-Fare-Paying Passengers',
        plus: ['ll_nfpp_premium'],
      ),
      BreakupPart('PA to Paid Driver', plus: ['pa_premium']),
      BreakupPart('CPA Owner Driver', plus: ['cpa_premium']),
      BreakupPart(
        'Geographical Extension (TP)',
        plus: ['geo_extension_tp_premium'],
      ),
      BreakupPart('TPPD Restriction', minus: ['tppd_discount']),
    ],
  ),
];

/// `cvBreakupValue`: null when the result lacks any of the part's keys.
num? breakupValue(Map<String, dynamic> r, BreakupPart part) {
  for (final k in [...part.plus, ...part.minus]) {
    if (r[k] is! num) return null;
  }
  num sum = 0;
  for (final k in part.plus) {
    sum += r[k] as num;
  }
  for (final k in part.minus) {
    sum -= r[k] as num;
  }
  return sum;
}

class BreakupLine {
  const BreakupLine(this.label, this.value, {this.deduct = false});
  final String label;

  /// Shown as its absolute value; [deduct] adds the minus sign.
  final num value;
  final bool deduct;
}

class BreakupSection {
  const BreakupSection(
    this.title,
    this.lines,
    this.subtotalLabel,
    this.subtotal, {
    this.emptyText,
  });
  final String title;
  final List<BreakupLine> lines;
  final String subtotalLabel;
  final num subtotal;

  /// "No add-ons selected" in place of lines.
  final String? emptyText;
}

/// `renderCvBreakup`. [selectedAddons] is `buildPayload().addons`' codes.
List<BreakupSection> renderCvBreakup(
  Map<String, dynamic> r,
  Iterable<String> selectedAddons,
) {
  final sections = <BreakupSection>[];
  for (final section in cvBreakupSpec) {
    final subtotal = breakupValue(r, section.subtotal);
    if (subtotal == null) continue;
    final lines = <BreakupLine>[];
    String? emptyText;
    if (section.addons) {
      final breakdown =
          r['addon_breakdown'] is Map ? r['addon_breakdown'] as Map : const {};
      final codes = <String>{
        ...selectedAddons,
        ...breakdown.keys.map((k) => '$k'),
      };
      for (final code in codes) {
        final entry = breakdown[code];
        final premium =
            entry is Map && entry['premium'] is num
                ? entry['premium'] as num
                : 0;
        lines.add(BreakupLine(addonLabel(code), premium));
      }
      if (codes.isEmpty) emptyText = 'No add-ons selected';
    } else {
      for (final row in section.rows) {
        final value = breakupValue(r, row);
        if (value == null || (!row.always && value.abs() < 0.005)) continue;
        lines.add(BreakupLine(row.label, value, deduct: row.deduct));
      }
      // A cover that charges no Own Damage (Liability) has no OD section.
      if (subtotal.abs() < 0.005 &&
          section.rows.every((row) => (breakupValue(r, row) ?? 0) == 0)) {
        continue;
      }
    }
    sections.add(
      BreakupSection(
        section.title,
        lines,
        section.subtotalLabel,
        subtotal,
        emptyText: emptyText,
      ),
    );
  }
  return sections;
}

/// The premium sidebar (`updatePremiumPanel` + `renderTpDetails`).
class PremiumSummary {
  PremiumSummary(this.r);
  final Map<String, dynamic> r;

  static num _n(Object? v) => v is num ? v : 0;

  num? _section(String title) {
    for (final s in cvBreakupSpec) {
      if (s.title == title) return breakupValue(r, s.subtotal);
    }
    return null;
  }

  num get odTotal => _section('Own Damage') ?? 0;
  num get basicOd => breakupValue(r, cvBreakupSpec[0].rows.first) ?? 0;
  num get odDiscount => _n(r['od_disc_amt']);
  num get imt23 => _n(r['imt23_premium']);
  num get ncb => _n(r['ncb_amt']);
  num get towing => _n(r['towing_premium']);
  num get thirdParty => _section('Liability / PA Covers') ?? 0;
  num get addons => _n(r['addon_total']);
  num get net => _n(r['net_premium']);
  num get total => _n(r['total_premium']);

  /// `renderTpDetails`: Liability rows carrying an amount.
  List<BreakupLine> get tpDetails => [
    for (final row in cvBreakupSpec[2].rows)
      if ((breakupValue(r, row)?.abs() ?? 0) >= 0.005)
        BreakupLine(row.label, breakupValue(r, row)!.abs(), deduct: row.deduct),
  ];

  num get gstLow => r['gst_low_amount'] is num ? r['gst_low_amount'] as num : 0;

  /// Goods: GST split into a reduced-rate and a standard-rate row.
  bool get gstSplit => gstLow >= 0.005;

  num get gstStandard => gstSplit ? _n(r['gst_standard_amount']) : _n(r['gst']);

  static String _pct(Object? n) {
    if (n is! num) return '';
    final fixed = double.parse(n.toStringAsFixed(2));
    return fixed == fixed.roundToDouble() ? '${fixed.toInt()}%' : '$fixed%';
  }

  String get gstLowLabel =>
      'GST ${_pct(r['gst_low_rate_pct'])} (basic, CNG & bi-fuel TP)'
          .replaceFirst('  ', ' ');

  String get gstLabel =>
      r['gst_rate_pct'] is num ? 'GST (${_pct(r['gst_rate_pct'])})' : 'GST';
}
