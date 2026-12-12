/// The database-driven configuration the web's Commercial page is rendered
/// with, and the small value types built from it.
///
/// The page view (`apps/calculator/views.py`, `commercial`) injects three
/// lists from the database: the sub-type rules (`CommercialSubtypeRule` plus
/// each sub-type's `AddOnRate` codes), the covers (`CoverTypeRule`) and the
/// covers' age ceilings (`motor_rates.cover_age_caps('commercial')`). The app
/// has no config API, so [CommercialConfig.fallback] is a snapshot of them.
library;

/// One `CommercialSubtypeRule` row as the page receives it (`CV_RULES[i]`).
///
/// Every field the form shows or hides is gated on these columns, never on a
/// sub-type name, as on the web: they are the same columns the engine reads to
/// decide which inputs it accepts.
class SubtypeRule {
  const SubtypeRule({
    required this.code,
    required this.label,
    required this.group,
    required this.requiresGvw,
    required this.requiresSeating,
    required this.requiresCc,
    required this.allowsZoneC,
    required this.imt23Available,
    required this.antiTheftAvailable,
    required this.cpaAvailable,
    required this.llPaidDriverMode,
    required this.towingMaxSi,
    required this.addonCodes,
  });

  final String code;
  final String label;

  /// `goods` or `passenger`.
  final String group;
  final bool requiresGvw;
  final bool requiresSeating;
  final bool requiresCc;
  final bool allowsZoneC;
  final bool imt23Available;
  final bool antiTheftAvailable;
  final bool cpaAvailable;

  /// `count`, `flag` or `fixed_one`.
  final String llPaidDriverMode;
  final num towingMaxSi;

  /// The add-ons this sub-type sells (its active `AddOnRate` codes, sorted).
  final List<String> addonCodes;
}

/// One `CoverTypeRule` row (`CV_COVERS[i]`).
class CoverRule {
  const CoverRule({
    required this.code,
    required this.label,
    required this.addonsAllowed,
    required this.includesOd,
  });

  final String code;
  final String label;
  final bool addonsAllowed;
  final bool includesOd;

  /// The cover card's second line (`renderCoverGrid`).
  String get carries =>
      includesOd
          ? (addonsAllowed ? 'OD + TP + Add-ons' : 'OD + TP')
          : 'TP only';
}

class CommercialConfig {
  const CommercialConfig({
    required this.rules,
    required this.covers,
    required this.coverAgeCaps,
  });

  /// `CV_RULES`, in the page's order (`sort_order`).
  final List<SubtypeRule> rules;

  /// `CV_COVERS`, in the page's order.
  final List<CoverRule> covers;

  /// `COVER_AGE_CAPS`: each cover's ceiling in completed months; 0 = none.
  final Map<String, int> coverAgeCaps;

  SubtypeRule? rule(String code) {
    for (final r in rules) {
      if (r.code == code) return r;
    }
    return null;
  }

  CoverRule? cover(String code) {
    for (final c in covers) {
      if (c.code == code) return c;
    }
    return null;
  }

  /// `cvSubtypesInGroup`
  List<SubtypeRule> inGroup(String group) => [
    for (final r in rules)
      if (r.group == group) r,
  ];

  /// Snapshot of the live database taken 2026-12-02 with the page view's own
  /// queries (CommercialSubtypeRule / AddOnRate / CoverTypeRule, active rows,
  /// `vehicle_type='commercial'`, and `motor_rates.cover_age_caps`). Update it
  /// when those rows change.
  static const fallback = CommercialConfig(
    rules: [
      SubtypeRule(
        code: 'goods_3w',
        label: 'Three-wheeler goods (public carrier)',
        group: 'goods',
        requiresGvw: false,
        requiresSeating: false,
        requiresCc: false,
        allowsZoneC: true,
        imt23Available: true,
        antiTheftAvailable: true,
        cpaAvailable: true,
        llPaidDriverMode: 'count',
        towingMaxSi: 1500,
        addonCodes: ['battery_protect', 'consumables', 'nil_dep'],
      ),
      SubtypeRule(
        code: 'goods_other',
        label: 'Other than three-wheeler goods (public carrier)',
        group: 'goods',
        requiresGvw: true,
        requiresSeating: false,
        requiresCc: false,
        allowsZoneC: true,
        imt23Available: true,
        antiTheftAvailable: true,
        cpaAvailable: true,
        llPaidDriverMode: 'count',
        towingMaxSi: 20000,
        addonCodes: ['battery_protect', 'consumables', 'nil_dep'],
      ),
      SubtypeRule(
        code: 'taxi',
        label: 'Taxi (seating up to 7 incl. driver)',
        group: 'passenger',
        requiresGvw: false,
        requiresSeating: true,
        requiresCc: true,
        allowsZoneC: false,
        imt23Available: false,
        antiTheftAvailable: false,
        cpaAvailable: true,
        llPaidDriverMode: 'flag',
        towingMaxSi: 3000,
        addonCodes: _allAddons,
      ),
      SubtypeRule(
        code: 'auto_rickshaw',
        label: 'Three-wheeler auto rickshaw',
        group: 'passenger',
        requiresGvw: false,
        requiresSeating: true,
        requiresCc: false,
        allowsZoneC: true,
        imt23Available: true,
        antiTheftAvailable: false,
        cpaAvailable: true,
        llPaidDriverMode: 'flag',
        towingMaxSi: 1500,
        addonCodes: _allAddons,
      ),
      SubtypeRule(
        code: 'contract_carriage',
        label: 'Contract carriage (seating above 7 incl. driver)',
        group: 'passenger',
        requiresGvw: false,
        requiresSeating: true,
        requiresCc: false,
        allowsZoneC: true,
        imt23Available: true,
        antiTheftAvailable: false,
        cpaAvailable: true,
        llPaidDriverMode: 'count',
        towingMaxSi: 20000,
        addonCodes: _allAddons,
      ),
      SubtypeRule(
        code: 'school_bus',
        label: 'School bus',
        group: 'passenger',
        requiresGvw: false,
        requiresSeating: true,
        requiresCc: false,
        allowsZoneC: true,
        imt23Available: true,
        antiTheftAvailable: false,
        cpaAvailable: false,
        llPaidDriverMode: 'fixed_one',
        towingMaxSi: 20000,
        addonCodes: _allAddons,
      ),
    ],
    covers: [
      CoverRule(
        code: 'package',
        label: 'Package',
        addonsAllowed: false,
        includesOd: true,
      ),
      CoverRule(
        code: 'enhancement',
        label: 'Enhancement',
        addonsAllowed: true,
        includesOd: true,
      ),
      CoverRule(
        code: 'liability',
        label: 'Liability',
        addonsAllowed: false,
        includesOd: false,
      ),
    ],
    coverAgeCaps: {'package': 0, 'enhancement': 60, 'liability': 0},
  );

  static const _allAddons = [
    'battery_protect',
    'consumables',
    'engine_protect',
    'key_protect',
    'nil_dep',
    'return_to_invoice',
    'tyre_alloy',
  ];
}

/// `CV_ADDON_LABELS` (the view's `_COMMERCIAL_ADDON_LABELS`).
const commercialAddonLabels = {
  'nil_dep': 'Nil Depreciation',
  'consumables': 'Consumables',
  'battery_protect': 'Battery Protection',
  'return_to_invoice': 'Return to Invoice',
  'engine_protect': 'Engine Protection',
  'key_protect': 'Key Protection',
  'tyre_alloy': 'Tyre & Alloy',
};

/// A code with no label falls back to its humanised code, as on the web.
String addonLabel(String code) =>
    commercialAddonLabels[code] ??
    code
        .split('_')
        .map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1))
        .join(' ');

/// `CV_DISCOUNT_ADDONS`: only Nil Depreciation carries a discount box.
const discountAddonCodes = ['nil_dep'];

/// `coverAgeLimitText`
String coverAgeLimitText(int cap) =>
    cap % 12 != 0 ? '$cap months' : '${cap ~/ 12} years';
