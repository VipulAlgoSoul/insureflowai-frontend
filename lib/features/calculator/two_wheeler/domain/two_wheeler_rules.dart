/// The fixed rules of the Two Wheeler calculator, ported from
/// `apps/calculator/templates/calculator/vehicle/two_wheeler.html` in the
/// Django project. Each block names the JS it mirrors so the two can be
/// diffed when the web page changes.
///
/// None of this prices anything. The server's engine is the only authority on
/// premiums; these rules only decide what the form shows and what it sends.
library;

/// Step 1 cover cards (`.cover-card[data-cover]`), in the page's order: the
/// seven products the two-wheeler reference defines. Bundled cover is FIVE
/// years here, not three.
enum TwCover {
  package('package', 'Package', 'OD + 1yr TP'),
  enhancement('enhancement', 'Enhancement', 'Package + Add-ons'),
  bundledEnh('bundled_enh', 'Bundled Enh.', 'OD + 5yr TP + Add-ons'),
  bundledPlain('bundled_plain', 'Bundled Package', 'OD + 5yr TP'),
  standaloneOd('standalone_od', 'Standalone OD', 'OD only'),
  standaloneOdEnh('standalone_od_enh', 'Standalone OD +', 'OD only + Add-ons'),
  liability('liability', 'Liability', 'TP only');

  const TwCover(this.code, this.label, this.description);

  /// The value the engine reads as `cover_type`.
  final String code;

  /// The card's `<h4>`, which the web's notices quote.
  final String label;

  /// The card's `<span>`.
  final String description;

  /// `isBundledCover()`
  bool get isBundled => this == bundledEnh || this == bundledPlain;

  /// `dateEntryEndApplies()`: the two covers with a Policy End Date.
  bool get isStandalone => this == standaloneOd || this == standaloneOdEnh;

  bool get isLiability => this == liability;

  /// `['bundled_enh', 'enhancement', 'standalone_od_enh'].includes(cover)`
  bool get allowsAddons =>
      this == bundledEnh || this == enhancement || this == standaloneOdEnh;
}

/// The values the web page receives from the server at render time
/// (`cover_age_caps_json`, `cover_age_mins_json`, `bundled_tp_years` in
/// `views.two_wheeler`).
///
/// THE API HAS NO ENDPOINT FOR THESE. [fallback] is a snapshot of what
/// `motor_rates.cover_age_caps('two_wheeler')`, `cover_age_mins(...)` and
/// `bundled_tp_years(...)` returned from the dev database on 2026-12-02. If
/// the rate tables change, the app's cover gating drifts from the web's until
/// a config endpoint exists. The engine still refuses an ineligible cover, so
/// drift shows up as the server's refusal message, never as a wrong price.
class TwConfig {
  const TwConfig({
    required this.coverAgeCaps,
    required this.coverAgeMins,
    required this.bundledTpYears,
  });

  /// `COVER_AGE_CAPS`: months of age at which a cover stops (0 = none).
  final Map<TwCover, int> coverAgeCaps;

  /// `COVER_AGE_MINS`: months of age a cover needs (0 = none).
  final Map<TwCover, int> coverAgeMins;

  /// `BUNDLED_TP_YEARS`
  final int bundledTpYears;

  static const fallback = TwConfig(
    coverAgeCaps: {
      TwCover.package: 0,
      TwCover.enhancement: 60,
      TwCover.bundledEnh: 1,
      TwCover.bundledPlain: 1,
      TwCover.standaloneOd: 60,
      TwCover.standaloneOdEnh: 60,
      TwCover.liability: 0,
    },
    coverAgeMins: {
      TwCover.package: 0,
      TwCover.enhancement: 0,
      TwCover.bundledEnh: 0,
      TwCover.bundledPlain: 0,
      TwCover.standaloneOd: 12,
      TwCover.standaloneOdEnh: 12,
      TwCover.liability: 0,
    },
    bundledTpYears: 5,
  );
}

/// Why a cover is unavailable at an age (`coverAgeBlock`'s `{min}` / `{cap}`).
class TwCoverAgeBlock {
  const TwCoverAgeBlock.min(int this.min) : cap = null;
  const TwCoverAgeBlock.cap(int this.cap) : min = null;

  final int? min;
  final int? cap;

  /// `coverAgeLimitText`
  static String limitText(int months) {
    final inYears = months % 12 == 0;
    final amount = inYears ? months ~/ 12 : months;
    final unit = inYears ? 'year' : 'month';
    return '$amount $unit${amount == 1 ? '' : 's'}';
  }

  /// `coverAgeReason`: completes "`Cover label` ...".
  String get reason {
    if (min != null) {
      return "isn't available for a vehicle under ${limitText(min!)}";
    }
    if (cap! < 12) {
      return 'is only for a new vehicle (under ${limitText(cap!)} old)';
    }
    return "isn't available for a vehicle ${limitText(cap!)} or older";
  }
}

/// `coverAgeBlock`: the engine's own two comparisons against the served
/// numbers. [months] null means the age is unknown, which blocks nothing.
TwCoverAgeBlock? twCoverAgeBlock(TwConfig config, TwCover cover, int? months) {
  if (months == null) return null;
  final min = config.coverAgeMins[cover] ?? 0;
  if (min > 0 && months < min) return TwCoverAgeBlock.min(min);
  final cap = config.coverAgeCaps[cover] ?? 0;
  return cap > 0 && months >= cap ? TwCoverAgeBlock.cap(cap) : null;
}

/// One add-on checkbox (`addonList` in `renderDynamicInterfaceElements`).
class TwAddon {
  const TwAddon(
    this.id,
    this.label, {
    this.code,
    this.hideWhenElectric = false,
    this.electricOnly = false,
  });

  /// The page's uiState key, e.g. `nilDep`.
  final String id;
  final String label;

  /// The engine's code (`buildPayload`'s `addonMap`). Null for War Risk,
  /// which is not an add-on rate row and travels as its own `war_risk`.
  final String? code;
  final bool hideWhenElectric;
  final bool electricOnly;

  bool get isWarRisk => id == 'warRisk';
}

/// The nine boxes in the page's order. War Risk sits among them in the UI.
const twAddons = [
  TwAddon('nilDep', 'Nil Depreciation', code: 'nil_dep'),
  TwAddon('returnToInvoice', 'Return to Invoice', code: 'return_to_invoice'),
  TwAddon('consumables', 'Consumables', code: 'consumables'),
  TwAddon(
    'engineProtect',
    'Engine Protection',
    code: 'engine_protect',
    hideWhenElectric: true,
  ),
  TwAddon('ncbProtection', 'NCB Protection', code: 'ncb_protection'),
  TwAddon('warRisk', 'War Risk'),
  TwAddon('roadTaxCover', 'Road Tax Cover', code: 'road_tax_cover'),
  TwAddon('rsa', 'Roadside Assistance', code: 'roadside_assistance'),
  TwAddon(
    'batteryProtect',
    'Battery Protection',
    code: 'battery_protect',
    electricOnly: true,
  ),
];

/// `TW_ADDON_LABELS`: the breakup's names for the engine's add-on codes.
const twAddonLabels = {
  'nil_dep': 'Nil Depreciation',
  'return_to_invoice': 'Return to Invoice',
  'consumables': 'Consumables',
  'engine_protect': 'Engine Protection',
  'ncb_protection': 'NCB Protection',
  'road_tax_cover': 'Road Tax Cover',
  'roadside_assistance': 'Roadside Assistance',
  'battery_protect': 'Battery Protection',
};

/// `stepsLegend`
const twStepTitles = [
  'Choose Coverage',
  'Vehicle Information',
  'Policy Information',
  'IDV & Discounts',
  'Add-On Covers',
  'Liability & PA',
];

const twZoneOptions = ['Zone A', 'Zone B'];
const twFuelOptions = ['Petrol', 'EV'];
const twNcbOptions = ['0%', '20%', '25%', '35%', '45%', '50%'];
const twVoluntaryDeductibleOptions = [
  '0',
  '500',
  '750',
  '1000',
  '1500',
  '3000',
];
const twGeoExtensionOptions = ['None', 'Bhutan', 'Nepal'];
const twRsaCoverOptions = ['Basic', 'Gold'];
const twPaOwnerTermOptions = ['1 Year', '5 Years'];

/// Unnamed PA sum insured per person: (value, label).
const twUnnamedPaSiOptions = [('50000', '50,000'), ('100000', '1,00,000')];
