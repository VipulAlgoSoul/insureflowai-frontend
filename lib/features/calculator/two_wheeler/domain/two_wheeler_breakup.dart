/// How the web page displays a priced result: the "Live Premium" sidebar
/// (`updatePremiumPanel`) and the "Detailed Breakup" modal
/// (`#twBreakupSpec` + `twDerive` + `renderTwBreakup` + `renderTpDetails`).
///
/// Display only. Every figure is read from the engine's result or worked out
/// from other figures in it, never from a rate.
library;

import 'two_wheeler_rules.dart';

/// One line: a label and a signed amount (negative = a deduction, shown as
/// "- ₹n" in green on the web).
class TwLine {
  const TwLine(this.label, this.value);
  final String label;
  final num value;

  bool get deduction => value < 0;
}

/// A section of the Detailed Breakup.
class TwSection {
  const TwSection(this.title, this.lines, this.subtotalLabel, this.subtotal);
  final String title;
  final List<TwLine> lines;
  final String subtotalLabel;
  final num subtotal;
}

/// A row of `#twBreakupSpec`: the response keys it adds and subtracts.
class _Row {
  const _Row(
    this.label, {
    this.plus = const [],
    this.minus = const [],
    this.always = false,
  });
  final String label;
  final List<String> plus;
  final List<String> minus;
  final bool always;
}

class _Spec {
  const _Spec(
    this.title,
    this.subtotalLabel,
    this.subtotal,
    this.rows, {
    this.addons = false,
  });
  final String title;
  final String subtotalLabel;
  final _Row subtotal;
  final List<_Row> rows;
  final bool addons;
}

/// `#twBreakupSpec`'s sections, row for row.
const _spec = [
  _Spec('Own Damage', 'Own Damage Premium', _Row('', plus: ['_od_section']), [
    _Row('Basic OD (on IDV)', plus: ['gross_base_od'], always: true),
    _Row('OD Discount', minus: ['od_disc_amt']),
    _Row('Electrical Accessories SI', plus: ['electrical_premium']),
    _Row('Voluntary Deductible', minus: ['voluntary_deductible_disc']),
    _Row('Divyangjan Discount', minus: ['divyangjan_disc']),
    _Row('NCB Discount', minus: ['ncb_amt']),
    _Row('War Risk', plus: ['war_risk']),
    _Row('Geographical Extension (OD)', plus: ['_geo_in_od']),
    _Row('Short-period adjustment', plus: ['_od_short_adj']),
  ]),
  _Spec('Add-Ons', 'Add-Ons Total', _Row('', plus: ['_addons_charged']), [
    _Row('Short-period adjustment', plus: ['_addon_short_adj']),
  ], addons: true),
  _Spec(_tpTitle, 'Third Party Premium', _Row('', plus: ['tp_total']), [
    _Row('Basic Third Party (TP)', plus: ['tp_premium'], always: true),
    _Row('PA Owner Driver', plus: ['pa_owner_premium']),
    _Row('Unnamed PA', plus: ['unnamed_pa_premium']),
    _Row('TPPD Restriction', minus: ['tppd_discount']),
  ]),
  _Spec(
    'Geographical Extension',
    'Geographical Extension',
    _Row('', plus: ['_geo_outside']),
    [
      _Row('Geographical Extension (OD)', plus: ['_geo_od_outside']),
      _Row('Geographical Extension (TP)', plus: ['geo_extension_tp']),
    ],
  ),
];

const _tpTitle = 'Liability / PA Covers';

num _round2(num n) => (n * 100).round() / 100;

num _n(Map<String, dynamic> r, String key) {
  final v = r[key];
  return v is num ? v : 0;
}

/// `twDerive`: the result plus the "_" keys worked out from it: what the
/// add-ons were charged (scaled on a short-period Standalone OD), the
/// extension's OD part when it sits inside the OD, and the short-period
/// adjustments that close each section to what was charged.
Map<String, dynamic> twDerive(Map<String, dynamic> result) {
  final r = Map<String, dynamic>.from(result);
  final pct = r['short_period_pct'] is num ? r['short_period_pct'] as num : 100;
  final addonTotal = _n(r, 'addon_total');
  r['_addons_charged'] = _round2(addonTotal * pct / 100);
  r['_addon_short_adj'] = _round2((r['_addons_charged'] as num) - addonTotal);
  r['_geo_outside'] = _round2(
    _n(r, 'net_premium') - _n(r, 'od_premium') - _n(r, 'tp_total'),
  );
  r['_geo_in_od'] = _round2(
    _n(r, 'geo_extension') - (r['_geo_outside'] as num),
  );
  r['_geo_od_outside'] = _round2(
    (r['_geo_outside'] as num) - _n(r, 'geo_extension_tp'),
  );
  r['_od_section'] = _round2(
    _n(r, 'od_premium') - (r['_addons_charged'] as num),
  );
  r['_od_short_adj'] = _round2(
    (r['_od_section'] as num) -
        (_n(r, 'od_before_short_period') -
            addonTotal +
            (r['_geo_in_od'] as num)),
  );
  return r;
}

/// `twBreakupValue`: null unless every key the row names is a number.
num? _value(Map<String, dynamic> r, _Row row) {
  if (![...row.plus, ...row.minus].every((k) => r[k] is num)) return null;
  return row.plus.fold<num>(0, (s, k) => s + (r[k] as num)) -
      row.minus.fold<num>(0, (s, k) => s + (r[k] as num));
}

/// A row with only `minus` keys is a deduction whatever its sign.
num _signed(_Row row, num value) => row.plus.isEmpty ? -value.abs() : value;

/// `renderTwBreakup`: the sections the modal draws for [result].
List<TwSection> twBreakupSections(Map<String, dynamic> result) {
  final r = twDerive(result);
  final sections = <TwSection>[];
  for (final section in _spec) {
    final subtotal = _value(r, section.subtotal);
    if (subtotal == null) continue;
    final lines = <TwLine>[];
    if (section.addons) {
      final breakdown = r['addon_breakdown'];
      final codes =
          breakdown is Map ? breakdown.keys.map((k) => '$k').toList() : [];
      for (final code in codes) {
        final entry = (breakdown as Map)[code];
        final amount =
            entry is num
                ? entry
                : (entry is Map && entry['premium'] is num
                    ? entry['premium'] as num
                    : 0);
        lines.add(TwLine(twAddonLabels[code] ?? _titleCase(code), amount));
      }
      if (codes.isEmpty && subtotal.abs() < 0.005) continue;
    }
    for (final row in section.rows) {
      final value = _value(r, row);
      if (value == null || (!row.always && value.abs() < 0.005)) continue;
      lines.add(TwLine(row.label, _signed(row, value)));
    }
    // Liability has no Own Damage section; most quotes no extension.
    if (!section.addons &&
        subtotal.abs() < 0.005 &&
        section.rows.every((row) => (_value(r, row) ?? 0) == 0)) {
      continue;
    }
    sections.add(
      TwSection(section.title, lines, section.subtotalLabel, subtotal.abs()),
    );
  }
  return sections;
}

String _titleCase(String code) => code
    .replaceAll('_', ' ')
    .replaceAllMapped(RegExp(r'\b\w'), (m) => m[0]!.toUpperCase());

/// The sidebar's "Live Premium" figures (`updatePremiumPanel`). The rows
/// marked `data-sums` (own damage, third party, add-ons, extension, GST) add
/// up to the total.
class TwLedger {
  TwLedger._({
    required this.odTotal,
    required this.basicOd,
    required this.odDiscount,
    required this.ncb,
    required this.tpTotal,
    required this.tpDetails,
    required this.addons,
    required this.geo,
    required this.gst,
    required this.net,
    required this.total,
  });

  factory TwLedger.of(Map<String, dynamic> r) {
    final pct =
        r['short_period_pct'] is num ? r['short_period_pct'] as num : 100;
    final tpTotal = _n(r, 'tp_total');
    final addonsCharged = _n(r, 'addon_total') * pct / 100;
    return TwLedger._(
      odTotal: _n(r, 'od_premium') - addonsCharged,
      basicOd: _n(r, 'gross_base_od'),
      odDiscount: _n(r, 'od_disc_amt'),
      ncb: _n(r, 'ncb_amt'),
      tpTotal: tpTotal,
      tpDetails: twTpDetails(r),
      addons: addonsCharged,
      geo: _n(r, 'net_premium') - _n(r, 'od_premium') - tpTotal,
      gst: _n(r, 'gst'),
      net: _n(r, 'net_premium'),
      total: _n(r, 'total_premium'),
    );
  }

  /// "Own Damage (OD)": the rest of the net premium.
  final num odTotal;

  /// gross_base_od, not basic_od (which is already net of the OD Discount).
  final num basicOd;
  final num odDiscount;
  final num ncb;

  /// "Third Party (TP)": the engine's own tp_total.
  final num tpTotal;

  /// What Third Party is made of (muted, part of the line above).
  final List<TwLine> tpDetails;
  final num addons;

  /// Shown only when it is not zero (`premGeoRow`).
  final num geo;
  final num gst;
  final num net;
  final num total;

  bool get showGeo => geo.abs() >= 0.005;
}

/// `renderTpDetails`: the breakup's "Liability / PA Covers" rows that carry
/// an amount.
List<TwLine> twTpDetails(Map<String, dynamic> result) {
  final r = twDerive(result);
  final section = _spec.firstWhere((s) => s.title == _tpTitle);
  return [
    for (final row in section.rows)
      if (_value(r, row) case final v? when v.abs() >= 0.005)
        TwLine(row.label, _signed(row, v)),
  ];
}
