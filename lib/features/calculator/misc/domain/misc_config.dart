/// What the web page's view (`misc_vehicle` in apps/calculator/views.py)
/// injects from the database, and the page's own constants.
///
/// THE API HAS NO CONFIG ENDPOINT. [MiscConfig.fallback] is a snapshot of the
/// dev database taken on 2026-12-02 from:
///   - MiscSubtypeRule(vehicle_type='misc', is_active=True) by sort_order
///     (`subtype_rules_json`)
///   - CoverTypeRule(vehicle_type='misc', is_active=True) by sort_order
///     (`cover_types_json`)
///   - AddOnRate(vehicle_type='misc', is_active=True) codes, sorted
///     (`addon_codes_json`)
///   - motor_rates.cover_age_caps('misc') (`cover_age_caps_json`)
///   - views._MISC_ADDON_LABELS (`addon_labels_json`)
/// If those rows change, the app drifts from the web until a config endpoint
/// exists. The engine still refuses anything it does not sell, so drift shows
/// as the server's own message, never as a wrong price.
library;

/// One `MiscSubtypeRule` row.
class MiscSubtypeRule {
  const MiscSubtypeRule({
    required this.code,
    required this.label,
    required this.group,
    required this.imt47Available,
    required this.requiresSeating,
    required this.llPassengersPerSeat,
  });

  final String code;
  final String label;

  /// A heading, never a rule.
  final String group;

  /// Shows the Overturning Cover (IMT 47) control.
  final bool imt47Available;

  /// Shows Seating Capacity, and sends it.
  final bool requiresSeating;
  final num llPassengersPerSeat;
}

/// One `CoverTypeRule` row.
class MiscCoverType {
  const MiscCoverType({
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
  String get blurb =>
      includesOd
          ? (addonsAllowed ? 'OD + TP + Add-ons' : 'OD + TP')
          : 'TP only';
}

class MiscConfig {
  const MiscConfig({
    required this.subtypes,
    required this.covers,
    required this.addonCodes,
    required this.addonLabels,
    required this.coverAgeCaps,
  });

  final List<MiscSubtypeRule> subtypes;
  final List<MiscCoverType> covers;
  final List<String> addonCodes;
  final Map<String, String> addonLabels;

  /// Months of vehicle age at which a cover stops being offered; 0 = none.
  final Map<String, int> coverAgeCaps;

  /// The add-on's display name, or its humanised code (`MISC_ADDON_LABELS[code]
  /// || code.replace(/_/g, ' ')...`).
  String addonLabel(String code) =>
      addonLabels[code] ??
      code
          .replaceAll('_', ' ')
          .replaceAllMapped(RegExp(r'\b\w'), (m) => m[0]!.toUpperCase());

  static const fallback = MiscConfig(
    subtypes: [
      MiscSubtypeRule(
        code: 'mobile_crane',
        label: 'Mobile Crane',
        group: 'mobile_unit',
        imt47Available: true,
        requiresSeating: false,
        llPassengersPerSeat: 0,
      ),
      MiscSubtypeRule(
        code: 'excavator',
        label: 'Excavator',
        group: 'mobile_unit',
        imt47Available: true,
        requiresSeating: false,
        llPassengersPerSeat: 0,
      ),
      MiscSubtypeRule(
        code: 'mobile_drill',
        label: 'Mobile Drill',
        group: 'mobile_unit',
        imt47Available: true,
        requiresSeating: false,
        llPassengersPerSeat: 0,
      ),
      MiscSubtypeRule(
        code: 'mobile_plant',
        label: 'Mobile Plant',
        group: 'mobile_unit',
        imt47Available: true,
        requiresSeating: false,
        llPassengersPerSeat: 0,
      ),
      MiscSubtypeRule(
        code: 'dragline',
        label: 'Dragline',
        group: 'mobile_unit',
        imt47Available: true,
        requiresSeating: false,
        llPassengersPerSeat: 0,
      ),
      MiscSubtypeRule(
        code: 'navies_shovels',
        label: 'Navies / Shovels',
        group: 'mobile_unit',
        imt47Available: true,
        requiresSeating: false,
        llPassengersPerSeat: 0,
      ),
      MiscSubtypeRule(
        code: 'ripper',
        label: 'Ripper',
        group: 'mobile_unit',
        imt47Available: true,
        requiresSeating: false,
        llPassengersPerSeat: 0,
      ),
      MiscSubtypeRule(
        code: 'agri_tractor_6hp',
        label: 'Agricultural Tractor ≤ 6 HP',
        group: 'other',
        imt47Available: false,
        requiresSeating: false,
        llPassengersPerSeat: 0,
      ),
      MiscSubtypeRule(
        code: 'agri_tractor',
        label: 'Agricultural Tractor',
        group: 'other',
        imt47Available: false,
        requiresSeating: false,
        llPassengersPerSeat: 0,
      ),
      MiscSubtypeRule(
        code: 'ambulance',
        label: 'Ambulance',
        group: 'other',
        imt47Available: false,
        requiresSeating: true,
        llPassengersPerSeat: 60,
      ),
      MiscSubtypeRule(
        code: 'hearse',
        label: 'Hearse',
        group: 'other',
        imt47Available: false,
        requiresSeating: true,
        llPassengersPerSeat: 115,
      ),
      MiscSubtypeRule(
        code: 'other_misc',
        label: 'Other Miscellaneous Vehicle',
        group: 'other',
        imt47Available: false,
        requiresSeating: false,
        llPassengersPerSeat: 0,
      ),
    ],
    covers: [
      MiscCoverType(
        code: 'package',
        label: 'Package',
        addonsAllowed: false,
        includesOd: true,
      ),
      MiscCoverType(
        code: 'enhancement',
        label: 'Enhancement',
        addonsAllowed: true,
        includesOd: true,
      ),
      MiscCoverType(
        code: 'liability',
        label: 'Liability Only',
        addonsAllowed: false,
        includesOd: false,
      ),
    ],
    addonCodes: ['consumables', 'nil_dep'],
    addonLabels: {'nil_dep': 'Nil Depreciation', 'consumables': 'Consumables'},
    coverAgeCaps: {'package': 0, 'enhancement': 60, 'liability': 0},
  );
}

/// The wizard's step names (`stepsLegend`).
const miscStepTitles = [
  'Choose Coverage',
  'Vehicle Information',
  'Policy Information',
  'IDV & Discounts',
  'Add-On Covers',
  'Liability & PA',
];

const miscZones = ['Zone A', 'Zone B', 'Zone C'];
const miscFuelTypes = ['Diesel', 'Petrol', 'EV', 'CNG'];
const miscNcbOptions = ['0%', '20%', '25%', '35%', '45%', '50%'];

/// `MISC_TOWING_MAX`: misc caps Additional Towing at Rs 20,000.
const miscTowingMax = 20000;

// =============================================================================
// View Breakup spec (the page's `miscBreakupSpec` JSON block, verbatim)
// =============================================================================

/// Response keys a figure adds and subtracts.
class BreakupPart {
  const BreakupPart({this.plus = const [], this.minus = const []});
  final List<String> plus;
  final List<String> minus;

  /// `miscBreakupValue`: null when the response lacks any of the keys.
  num? valueIn(Map<String, dynamic> r) {
    for (final k in [...plus, ...minus]) {
      if (r[k] is! num) return null;
    }
    num v = 0;
    for (final k in plus) {
      v += r[k] as num;
    }
    for (final k in minus) {
      v -= r[k] as num;
    }
    return v;
  }
}

class BreakupRow extends BreakupPart {
  const BreakupRow(this.label, {super.plus, super.minus, this.always = false});
  final String label;

  /// Drawn even at zero (a section's base).
  final bool always;

  /// A row with nothing to add is a deduction.
  bool get deduct => plus.isEmpty;
}

class BreakupSection {
  const BreakupSection({
    required this.title,
    required this.subtotalLabel,
    required this.subtotal,
    this.rows = const [],
    this.addons = false,
  });
  final String title;
  final String subtotalLabel;
  final BreakupPart subtotal;
  final List<BreakupRow> rows;

  /// The add-on section lists each add-on from `addon_breakdown`.
  final bool addons;
}

const miscBreakupSections = [
  BreakupSection(
    title: 'Own Damage',
    subtotalLabel: 'Own Damage Premium',
    subtotal: BreakupPart(plus: ['od_premium'], minus: ['addon_total']),
    rows: [
      BreakupRow(
        'Basic OD (on IDV)',
        plus: ['basic_od', 'od_disc_amt'],
        always: true,
      ),
      BreakupRow('OD Discount', minus: ['od_disc_amt']),
      BreakupRow('Electrical Fittings SI', plus: ['electrical_premium']),
      BreakupRow('Overturning Cover (IMT 47)', plus: ['overturning_premium']),
      BreakupRow('IMT 23', plus: ['imt23_premium']),
      BreakupRow('Additional Towing', plus: ['towing_premium']),
      BreakupRow('NCB Discount', minus: ['ncb_amt']),
      BreakupRow('Anti-Theft Discount', minus: ['antitheft_disc']),
      BreakupRow('Inbuilt Bi-Fuel CNG/LPG', plus: ['bifuel_od_premium']),
      BreakupRow('External CNG/LPG Kit SI', plus: ['ext_cng_od_premium']),
      BreakupRow('War Risk', plus: ['war_risk_premium']),
    ],
  ),
  BreakupSection(
    title: 'Add-Ons',
    subtotalLabel: 'Add-Ons Total',
    subtotal: BreakupPart(plus: ['addon_total']),
    addons: true,
  ),
  BreakupSection(
    title: 'Liability / PA Covers',
    subtotalLabel: 'Third Party Premium',
    subtotal: BreakupPart(plus: ['tp_total_premium']),
    rows: [
      BreakupRow('Basic Third Party (TP)', plus: ['tp_premium'], always: true),
      BreakupRow(
        'LL to Passengers (per seat)',
        plus: ['ll_passengers_premium'],
      ),
      BreakupRow('External CNG/LPG Kit TP', plus: ['ext_cng_tp_premium']),
      BreakupRow('Inbuilt Bi-Fuel TP', plus: ['bifuel_tp_premium']),
      BreakupRow('LL to Paid Driver / Cleaner', plus: ['ll_premium']),
      BreakupRow('LL to Non-Fare-Paying Passengers', plus: ['ll_nfpp_premium']),
      BreakupRow('PA to Paid Driver / Cleaner', plus: ['pa_premium']),
      BreakupRow('CPA Owner Driver', plus: ['cpa_premium']),
      BreakupRow('TPPD Restriction', minus: ['tppd_discount']),
    ],
  ),
  BreakupSection(
    title: 'Geographical Extension',
    subtotalLabel: 'Geographical Extension',
    subtotal: BreakupPart(plus: ['geo_extension_premium']),
    rows: [
      BreakupRow('Geographical Extension', plus: ['geo_extension_premium']),
    ],
  ),
];

BreakupSection miscBreakupSection(String title) =>
    miscBreakupSections.firstWhere((s) => s.title == title);
