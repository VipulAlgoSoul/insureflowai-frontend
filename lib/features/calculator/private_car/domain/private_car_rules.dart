/// The fixed rules of the Private Car calculator, ported from
/// `apps/calculator/templates/calculator/vehicle/private_car.html` in the
/// Django project. Each block names the JS constant it mirrors so the two can
/// be diffed when the web page changes.
///
/// None of this prices anything. The server's engine is the only authority on
/// premiums; these rules only decide what the form shows and what it sends.
library;

/// Step 1 cover cards (`.cover-card[data-cover]`), in the page's order.
enum CoverType {
  bundledEnh('bundled_enh', 'Bundled Enhancement'),
  bundledPlain('bundled_plain', 'Bundled Package'),
  enhancement('enhancement', 'Enhancement'),
  package('package', 'Package'),
  standaloneOdEnh('standalone_od_enh', 'Standalone Enhancement'),
  standaloneOd('standalone_od', 'Standalone Package'),
  liability('liability', 'Liability Only');

  const CoverType(this.code, this.label);

  /// The value the engine reads as `cover_type`.
  final String code;
  final String label;

  /// `.pc-cover-desc`. The bundled pair names the configured TP term.
  String description(int bundledTpYears) => switch (this) {
    bundledEnh => '1y OD · ${bundledTpYears}y TP. Add-on options.',
    bundledPlain => '1y OD · ${bundledTpYears}y TP. No add-ons.',
    enhancement => '1y OD + TP. Add-on options.',
    package => '1y OD + TP. No add-ons.',
    standaloneOdEnh => 'OD only. Add-on options. No TP.',
    standaloneOd => 'OD only. No add-ons or TP.',
    liability => 'Third-party cover. No OD or add-ons.',
  };

  /// `isBundledCover()`
  bool get isBundled => this == bundledEnh || this == bundledPlain;

  /// `pcCoverHasSeparatePeriod()` / `isStandaloneOd()`
  bool get isStandalone => this == standaloneOd || this == standaloneOdEnh;

  bool get isLiability => this == liability;

  /// `['bundled_enh', 'enhancement', 'standalone_od_enh'].includes(cover)`
  bool get allowsAddons =>
      this == bundledEnh || this == enhancement || this == standaloneOdEnh;
}

/// The values the web page receives from the server at render time
/// (`cover_age_caps_json`, `cover_age_mins_json`, `war_cover_last_month`,
/// `bundled_tp_years` in `views.private_car`).
///
/// THE API HAS NO ENDPOINT FOR THESE YET. [fallback] is a snapshot of what
/// `motor_rates` returned from the dev database on 2026-12-02. If the rate
/// tables change, the app's cover gating drifts from the web's until a
/// `GET /api/v1/calculator/private-car/config/` exists and feeds this class.
/// The engine still refuses an ineligible cover, so drift shows up as a server
/// error message, never as a wrong price.
class PrivateCarConfig {
  const PrivateCarConfig({
    required this.coverAgeCaps,
    required this.coverAgeMins,
    required this.warCoverLastMonth,
    required this.bundledTpYears,
  });

  /// Months of vehicle age at which a cover stops being available (0 = none).
  final Map<CoverType, int> coverAgeCaps;

  /// Months of vehicle age a cover needs before it is available (0 = none).
  final Map<CoverType, int> coverAgeMins;

  /// War Cover is offered up to and including this vehicle age in months.
  final int warCoverLastMonth;

  /// TP term of a bundled policy, in years.
  final int bundledTpYears;

  static const fallback = PrivateCarConfig(
    coverAgeCaps: {
      CoverType.package: 0,
      CoverType.enhancement: 96,
      CoverType.bundledEnh: 1,
      CoverType.bundledPlain: 1,
      CoverType.standaloneOd: 36,
      CoverType.standaloneOdEnh: 36,
      CoverType.liability: 0,
    },
    coverAgeMins: {
      CoverType.package: 0,
      CoverType.enhancement: 0,
      CoverType.bundledEnh: 0,
      CoverType.bundledPlain: 0,
      CoverType.standaloneOd: 12,
      CoverType.standaloneOdEnh: 12,
      CoverType.liability: 0,
    },
    warCoverLastMonth: 95,
    bundledTpYears: 3,
  );
}

/// Why a cover is unavailable at a given age (`coverAgeBlock`).
class CoverAgeBlock {
  const CoverAgeBlock.min(int this.min) : cap = null;
  const CoverAgeBlock.cap(int this.cap) : min = null;

  final int? min;
  final int? cap;

  static String _limit(int months) {
    final inYears = months % 12 == 0;
    final amount = inYears ? months ~/ 12 : months;
    final unit = inYears ? 'year' : 'month';
    return '$amount $unit${amount == 1 ? '' : 's'}';
  }

  /// `coverAgeReason`, completes "`Cover label` ...".
  String get reason {
    if (min != null) {
      return "isn't available for a vehicle under ${_limit(min!)}";
    }
    if (cap! < 12) {
      return 'is only for a new vehicle (under ${_limit(cap!)} old)';
    }
    return "isn't available for a vehicle ${_limit(cap!)} or older";
  }

  /// `coverCardReason`, the line on the card itself.
  String get cardReason {
    if (min != null) return 'Only for a vehicle ${_limit(min!)} or older.';
    if (cap! < 12) return 'Only for a new vehicle (under ${_limit(cap!)} old).';
    return 'Not for a vehicle ${_limit(cap!)} or older.';
  }
}

CoverAgeBlock? coverAgeBlock(
  PrivateCarConfig config,
  CoverType cover,
  int? months,
) {
  if (months == null) return null;
  final min = config.coverAgeMins[cover] ?? 0;
  if (min > 0 && months < min) return CoverAgeBlock.min(min);
  final cap = config.coverAgeCaps[cover] ?? 0;
  return cap > 0 && months >= cap ? CoverAgeBlock.cap(cap) : null;
}

/// A drop-down inside an add-on card (`ADDON_DEFS[].select`).
class AddonSelect {
  const AddonSelect(this.key, this.label, this.options);
  final String key;
  final String label;

  /// (value, label) pairs.
  final List<(String, String)> options;
}

/// One add-on card (`ADDON_DEFS`, plus `WAR_COVER_DEF`).
class AddonDef {
  const AddonDef({
    required this.id,
    required this.label,
    this.code,
    this.discount = false,
    this.select,
    this.extraToggleLabel,
    this.extraField,
    this.confirmSeating = false,
    this.isWarCover = false,
  });

  /// The page's uiState key, e.g. `nilDep`.
  final String id;
  final String label;

  /// The engine's add-on code (`ADDON_CODE_MAP`). Null for War Cover, which
  /// travels as its own `war_risk` field and is priced under `result.war_risk`.
  final String? code;

  /// Has an editable discount % (capped by the engine's `discount_pct`).
  final bool discount;
  final AddonSelect? select;

  /// EV Protection's "Remove 2-claim limit" tick box.
  final String? extraToggleLabel;

  /// (key, label) of a number field shown when ticked.
  final (String, String)? extraField;

  /// High Value PA asks the agent to confirm the seating capacity.
  final bool confirmSeating;
  final bool isWarCover;
}

class PrivateCarAddons {
  const PrivateCarAddons._();

  static const List<AddonDef> all = [
    AddonDef(
      id: 'nilDep',
      code: 'nil_dep',
      label: 'Nil Depreciation',
      discount: true,
      select: AddonSelect('nilDepClaimLimit', 'Claim Limit', [
        ('2', '2 Claims'),
        ('4', '4 Claims'),
        ('unlimited', 'Unlimited'),
      ]),
    ),
    AddonDef(
      id: 'returnToInvoice',
      code: 'return_to_invoice',
      label: 'Return To Invoice',
      discount: true,
      select: AddonSelect('returnToInvoiceCover', 'Cover', [
        ('base', 'Base Cover'),
        ('gold', 'Gold Cover'),
      ]),
    ),
    AddonDef(
      id: 'engineProtect',
      code: 'engine_protect',
      label: 'Engine Protect',
      discount: true,
    ),
    AddonDef(
      id: 'batteryProtect',
      code: 'battery_protect',
      label: 'EV Protection Cover',
      extraToggleLabel: 'Remove 2-claim limit (loading)',
    ),
    AddonDef(
      id: 'hybridProtect',
      code: 'hybrid_protect',
      label: 'Hybrid Protection',
      discount: true,
      select: AddonSelect('hybridProtectCover', 'Cover', [
        ('basic', 'Basic'),
        ('comprehensive', 'Comprehensive'),
      ]),
    ),
    AddonDef(
      id: 'consumables',
      code: 'consumables',
      label: 'Consumables',
      discount: true,
    ),
    AddonDef(
      id: 'rsa',
      code: 'roadside_assistance',
      label: 'Roadside Assistance',
      select: AddonSelect('rsaCover', 'Cover', [
        ('basic', 'Basic'),
        ('gold', 'Gold'),
      ]),
    ),
    AddonDef(id: 'keyProtect', code: 'key_protect', label: 'Key Protect'),
    AddonDef(
      id: 'towingCharges',
      code: 'towing_charges',
      label: 'Additional Towing Charge',
    ),
    AddonDef(id: 'tyreAlloy', code: 'tyre_alloy', label: 'Tyre & Alloy'),
    AddonDef(
      id: 'ncbProtection',
      code: 'ncb_protection',
      label: 'NCB Protection',
    ),
    AddonDef(
      id: 'personalBelongings',
      code: 'personal_belongings',
      label: 'Personal Belongings',
    ),
    AddonDef(
      id: 'lossContents',
      code: 'loss_of_contents',
      label: 'Loss of Contents',
    ),
    AddonDef(
      id: 'highValuePa',
      code: 'high_value_pa',
      label: 'High Value PA',
      extraField: ('highValuePaSeats', 'Seating Capacity'),
      confirmSeating: true,
    ),
    AddonDef(
      id: 'roadTaxCover',
      code: 'road_tax_cover',
      label: 'Road Tax Cover',
      extraField: ('roadTaxAmount', 'Road Tax Amount'),
    ),
  ];

  static const AddonDef warCover = AddonDef(
    id: 'warRisk',
    label: 'War Cover',
    isWarCover: true,
  );

  static AddonDef? byCode(String code) {
    for (final def in all) {
      if (def.code == code) return def;
    }
    return null;
  }

  /// `applyFuelAddonRule`: before the engine has answered, only the
  /// powertrain add-on matching the fuel is shown.
  static String powertrainAddonFor(String fuelType) => switch (fuelType) {
    'EV' => 'batteryProtect',
    'Hybrid' => 'hybridProtect',
    _ => 'engineProtect',
  };

  static const powertrainAddons = {
    'engineProtect',
    'batteryProtect',
    'hybridProtect',
  };
}

/// `stepsLegend`
const privateCarStepTitles = [
  'Choose Coverage',
  'Vehicle Information',
  'Policy Information',
  'IDV & Discounts',
  'Add-On Covers',
  'Liability & PA',
];

const zoneOptions = ['Zone B', 'Zone A'];
const manufacturerOptions = ['Non-Maruti', 'Maruti Suzuki'];
const fuelOptions = ['Petrol', 'Diesel', 'EV', 'CNG', 'Hybrid'];
const ncbOptions = ['0%', '20%', '25%', '35%', '45%', '50%'];
const voluntaryDeductibleOptions = ['0', '2500', '5000', '7500', '15000'];
const geoExtensionOptions = ['None', 'Bhutan', 'Nepal'];
const engineCcPresets = ['999', '1197', '2000'];
const engineKwPresets = ['35', '65', '95'];

/// `DEP_SLIDER_MAX`
const depreciationSliderMax = 25.0;

/// `basicTowingSi` is clamped to this on the web (`clampTowingCoverage`).
const towingCoverageMax = 1500;

/// `handleCngKitWarning`
const cngKitMinimum = 10000;
