import 'dart:convert';

import 'commercial_rules.dart';

/// What the engine said this vehicle can have on the add-on cover
/// (`cvAddonOffer`), learnt by pricing every add-on of the catalogue at once.
class AddonOffer {
  AddonOffer(this.key);

  /// The [CommercialForm.addonOfferKey] it was learnt for.
  final String key;
  final List<String> codes = [];
  bool warRisk = false;
  bool wallCharger = false;

  /// Each add-on's maximum discount, by code.
  final Map<String, num> ceilings = {};
  String message = '';

  /// The `merge` step of `cvRefreshAddonOffer`: what one priced probe offers.
  void merge(Map<String, dynamic> r) {
    final breakdown = r['addon_breakdown'];
    if (breakdown is Map) {
      breakdown.forEach((code, entry) {
        if (!codes.contains('$code')) codes.add('$code');
        if (entry is Map && entry['max_discount_pct'] is num) {
          ceilings['$code'] = entry['max_discount_pct'] as num;
        }
      });
    }
    if (r['war_risk_premium'] is num && (r['war_risk_premium'] as num) > 0) {
      warRisk = true;
    }
    if (r['wall_charger_premium'] is num &&
        (r['wall_charger_premium'] as num) > 0) {
      wallCharger = true;
    }
  }
}

/// The cover was switched automatically; tell the agent why.
class CoverChange {
  const CoverChange(this.message);
  final String message;
}

class DateRangeRule {
  const DateRangeRule(this.min, this.max, this.message);
  final String min;
  final String max;
  final String message;
}

/// Everything the agent has entered on the Commercial page (the web's
/// `uiState`, `selectedCover` and `currentComplexity`) and the rules that
/// connect the fields.
///
/// A port of `commercial.html`'s inline script, not a redesign: each method
/// names the JS function it mirrors. Plain Dart with an injectable clock.
class CommercialForm {
  CommercialForm({
    this.config = CommercialConfig.fallback,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    startDate = todayIso;
    // The page's init: `handleVehicleAgeSync()`.
    syncVehicleAge();
  }

  final CommercialConfig config;
  final DateTime Function() _clock;

  // --- Modes -----------------------------------------------------------------

  String cover = 'package';
  bool advanced = false;

  // --- Step 2: vehicle -------------------------------------------------------

  /// `Goods`, `Passenger` or '' (as the select's values).
  String group = '';

  /// The sub-type's code, '' until chosen: nothing can be rated before it.
  String subtype = '';
  String gvw = '';
  String seatingCapacity = '';
  String engineCc = '';
  String zone = 'Zone A';
  String fuelType = 'Petrol';
  String biFuel = 'No';
  String cngKit = '';
  String nonElecAccessories = '';

  // --- Step 3: policy --------------------------------------------------------

  String purchDate = '';
  bool purchDateAutoFilled = false;
  late String startDate;
  String vehicleAgeDisplay = '';
  int? vehicleAgeMonths;
  bool vehicleAgeManual = false;
  String geoExt = 'None';

  // --- Step 4: IDV & discounts -----------------------------------------------

  String oldIdv = '';
  String depreciation = '';
  String newIdv = '';
  bool newIdvManual = false;
  String odDiscount = '';
  String ncb = '0%';
  String antiTheft = 'No';
  String imt23 = 'No';
  bool _imt23Locked = false;
  String elecFittings = '';
  String additionalTowing = '';

  // --- Step 5: add-ons -------------------------------------------------------

  /// Ticked add-ons, by code.
  final Set<String> addons = {};
  String nilDepDiscountPct = '';
  bool nilDepDiscountManual = false;

  /// `window._addonDiscountMax.nilDep`
  int? nilDepDiscountMax;
  String warRisk = 'No';
  String wallCharger = 'No';

  /// The engine's last answer about add-ons; see [currentAddonOffer].
  AddonOffer? addonOffer;

  // --- Step 6: liability & PA ------------------------------------------------

  String cpaOwner = 'Yes';
  bool _cpaClearedForRule = false;
  String restrictTppd = 'No';
  String llPaidDriver = 'Yes';
  String llPaidDriverCount = '1';
  String llNfppCount = '';
  String llConductor = 'No';
  String paPaidDriverCount = '';
  String paPaidSi = '';

  static const zeroPlaceholderFields = {
    'depreciation',
    'odDiscount',
    'elecFittings',
    'cngKit',
    'nonElecAccessories',
    'llNfppCount',
    'paPaidDriverCount',
    'paPaidSi',
  };

  static const ncbOptions = ['0%', '20%', '25%', '35%', '45%', '50%'];
  static const fuelOptions = ['Diesel', 'Petrol', 'CNG', 'EV'];

  // ===========================================================================
  // Rules
  // ===========================================================================

  /// `cvRule`
  SubtypeRule? get rule => config.rule(subtype);

  /// `cvCover`
  CoverRule? get coverRule => config.cover(cover);

  /// `cvCoverAllowsAddons`
  bool get coverAllowsAddons => coverRule?.addonsAllowed ?? false;

  /// The `includes_od` the steps read; an unknown cover counts as OD.
  bool get coverIncludesOd => coverRule?.includesOd ?? true;

  /// `cvImt23Compulsory`: IMT 23 is compulsory on the add-on cover where the
  /// sub-type carries it.
  bool get imt23Compulsory =>
      (rule?.imt23Available ?? false) && coverAllowsAddons;

  /// `cvSyncImt23ToCover`
  void _syncImt23ToCover() {
    final locked = imt23Compulsory;
    if (locked) {
      imt23 = 'Yes';
    } else if (_imt23Locked) {
      imt23 = 'No';
    }
    _imt23Locked = locked;
  }

  /// `cvClearCoversTheSelectionCannotHave`
  void _clearCoversTheSelectionCannotHave() {
    final c = coverRule;
    if (c == null || !c.includesOd) {
      antiTheft = 'No';
      if (!imt23Compulsory) imt23 = 'No';
    }
    if (c == null || !c.addonsAllowed) {
      warRisk = 'No';
      for (final code in commercialAddonLabels.keys) {
        _untickAddon(code);
      }
    }
  }

  /// `cvUntickAddon`
  void _untickAddon(String code) {
    addons.remove(code);
    if (code == 'nil_dep') {
      nilDepDiscountPct = '';
      nilDepDiscountManual = false;
    }
    // Wall Charger is priced only with Battery Protection.
    if (code == 'battery_protect') wallCharger = 'No';
  }

  /// `syncInput('commercialGroup', ...)`: a new category empties the sub-type.
  void setGroup(String value) {
    group = value;
    subtype = '';
    _clearInapplicableInputs();
  }

  /// `syncInput('commercialSubtype', ...)`
  void setSubtype(String code) {
    subtype = code;
    _clearInapplicableInputs();
  }

  /// `cvClearInapplicableInputs`: blank whatever the sub-type is not rated
  /// on; the engine refuses an inapplicable value.
  void _clearInapplicableInputs() {
    final r = rule;
    if (r == null || !r.requiresGvw) gvw = '';
    if (r == null || !r.requiresSeating) seatingCapacity = '';
    if (r == null || !r.requiresCc) engineCc = '';
    if ((r == null || !r.allowsZoneC) && zone == 'Zone C') zone = 'Zone A';
    if (r == null || !r.imt23Available) imt23 = 'No';
    if (r == null || !r.antiTheftAvailable) antiTheft = 'No';
    if (r != null && !r.cpaAvailable) cpaOwner = 'No';
    if (r != null && r.cpaAvailable && _cpaClearedForRule) cpaOwner = 'Yes';
    _cpaClearedForRule = r != null && !r.cpaAvailable;
    final sold = r?.addonCodes ?? const <String>[];
    for (final code in commercialAddonLabels.keys) {
      if (!sold.contains(code)) _untickAddon(code);
    }
    _syncImt23ToCover();
  }

  /// `handleCoverSelection`. False when the cover is blocked by age.
  bool selectCover(String code) {
    if (blockedCovers().containsKey(code)) return false;
    cover = code;
    // The web's bundled_enh purchase-date default never applies here: no
    // commercial cover is bundled, and nothing auto-fills the date.
    if (purchDateAutoFilled) {
      purchDate = '';
      purchDateAutoFilled = false;
      syncVehicleAge();
    }
    _syncImt23ToCover();
    _clearCoversTheSelectionCannotHave();
    return true;
  }

  // ===========================================================================
  // Dates and age
  // ===========================================================================

  static final _isoPattern = RegExp(r'^\d{4}-\d{2}-\d{2}$');

  static String iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static DateTime? parseIso(String value) {
    if (!_isoPattern.hasMatch(value)) return null;
    final p = value.split('-').map(int.parse).toList();
    final d = DateTime(p[0], p[1], p[2]);
    return iso(d) == value ? d : null;
  }

  /// `dateEntryShow`
  static String show(String isoValue) {
    final p = isoValue.split('-');
    return p.length == 3 ? '${p[2]}-${p[1]}-${p[0]}' : isoValue;
  }

  String get todayIso => iso(_clock());

  /// `dateEntryShift`
  static String shift(String isoValue, int years, int days) {
    final d = parseIso(isoValue)!;
    return iso(DateTime(d.year + years, d.month, d.day + days));
  }

  /// `dateEntryInRange`
  static bool inRange(String value, String min, String max) =>
      _isoPattern.hasMatch(value) &&
      value.compareTo(min) >= 0 &&
      value.compareTo(max) <= 0;

  /// `dateEntryRanges`: purchase from 1980 to the start date; start a year
  /// either side of today.
  Map<String, DateRangeRule> dateRanges() {
    final today = todayIso;
    final startMin = shift(today, -1, 0);
    final startMax = shift(today, 1, 0);
    final startOk = inRange(startDate, startMin, startMax);
    return {
      'startDate': DateRangeRule(
        startMin,
        startMax,
        'Enter a policy start date between ${show(startMin)} and '
        '${show(startMax)}.',
      ),
      'purchDate': DateRangeRule(
        '1980-01-01',
        startOk ? startDate : startMax,
        'Enter a purchase date between 1980 and the policy start date.',
      ),
    };
  }

  /// `refreshDateEntry`: field -> message for each filled, out-of-range date.
  Map<String, String> dateErrors() {
    final errors = <String, String>{};
    dateRanges().forEach((key, range) {
      final value = key == 'startDate' ? startDate : purchDate;
      if (value.isNotEmpty && !inRange(value, range.min, range.max)) {
        errors[key] = range.message;
      }
    });
    return errors;
  }

  /// `datesAreUsable`
  bool get datesAreUsable => dateErrors().isEmpty;

  static const dateEntryRefusal =
      'Correct the highlighted date before this quote can be priced.';

  /// The Purchase / Start Date `onchange`.
  CoverChange? setDate(String key, String value) {
    if (key == 'purchDate') {
      purchDate = value;
      purchDateAutoFilled = false;
    } else {
      startDate = value;
    }
    return datesAreUsable ? syncVehicleAge() : null;
  }

  /// `computeAgeMonthsFromDates`
  int? ageMonthsFromDates() {
    final p = parseIso(purchDate);
    if (p == null) return null;
    final s = startDate.isEmpty ? _clock() : parseIso(startDate);
    if (s == null) return null;
    var months = (s.year - p.year) * 12 + (s.month - p.month);
    if (s.day < p.day) months -= 1;
    return months < 0 ? 0 : months;
  }

  /// `parseManualAgeYears`: the first whole number typed, as years.
  static int? parseManualAgeYears(String raw) {
    final match = RegExp(r'(\d+)').firstMatch(raw.trim());
    return match == null ? null : int.parse(match.group(1)!) * 12;
  }

  /// The age box's `onchange` (`handleVehicleAgeSync(true)`).
  CoverChange? setManualAge(String raw) {
    vehicleAgeDisplay = raw;
    return syncVehicleAge(manualEdit: true);
  }

  /// `handleVehicleAgeSync`
  CoverChange? syncVehicleAge({bool manualEdit = false}) {
    if (manualEdit) {
      final raw = vehicleAgeDisplay.trim();
      if (raw.isEmpty) {
        vehicleAgeManual = false;
      } else {
        final parsed = parseManualAgeYears(raw);
        if (parsed != null) {
          vehicleAgeMonths = parsed;
          vehicleAgeManual = true;
        }
      }
    }
    if (!vehicleAgeManual && !datesAreUsable) return null;
    if (!vehicleAgeManual) vehicleAgeMonths = ageMonthsFromDates();
    vehicleAgeDisplay =
        vehicleAgeMonths == null ? '' : '${vehicleAgeMonths! ~/ 12}';
    return applyCoverGating(vehicleAgeMonths);
  }

  /// `vehicleAgeReadbackText`
  String get vehicleAgeReadback {
    final months = vehicleAgeMonths;
    if (months == null) return '';
    final years = months ~/ 12;
    if (!vehicleAgeManual) {
      final rest = months % 12;
      return '$years year${years == 1 ? '' : 's'} '
          '$rest month${rest == 1 ? '' : 's'} from the dates';
    }
    return 'Priced as $years completed year${years == 1 ? '' : 's'} '
        "(the vehicle's ${_ordinal(years + 1)} year)";
  }

  /// `ordinalYear`
  static String _ordinal(int n) {
    final tens = n % 100;
    if (tens >= 11 && tens <= 13) return '${n}th';
    return '$n${const {1: 'st', 2: 'nd', 3: 'rd'}[n % 10] ?? 'th'}';
  }

  // ===========================================================================
  // Cover age gating
  // ===========================================================================

  /// The months the covers were last gated on (`applyCoverTypeAgeGating`'s
  /// argument): the server's after a price, the page's own before.
  int? _gatingMonths;

  /// `blockedCovers`: cover code -> its age ceiling in months.
  Map<String, int> blockedCovers() {
    final months = _gatingMonths;
    final blocked = <String, int>{};
    for (final c in config.covers) {
      final cap = config.coverAgeCaps[c.code] ?? 0;
      if (cap > 0 && months != null && months >= cap) blocked[c.code] = cap;
    }
    return blocked;
  }

  /// `coverBlockedTitle`
  String? coverBlockedReason(String code) {
    final cap = blockedCovers()[code];
    return cap == null
        ? null
        : 'Not available for a vehicle ${coverAgeLimitText(cap)} or older.';
  }

  /// `coverAgeBannerText`, or null when nothing is blocked.
  String? get coverAgeBanner {
    final blocked = blockedCovers();
    if (blocked.isEmpty) return null;
    final lines = [
      for (final c in config.covers)
        if (blocked.containsKey(c.code))
          "${c.label} isn't available for a vehicle "
              '${coverAgeLimitText(blocked[c.code]!)} or older.',
    ];
    final available = [
      for (final c in config.covers)
        if (!blocked.containsKey(c.code)) c.label,
    ];
    if (available.isNotEmpty) lines.add('Available: ${available.join(', ')}.');
    return lines.join('\n');
  }

  /// `applyCoverTypeAgeGating`. Switches a blocked cover to Package and says
  /// why.
  CoverChange? applyCoverGating(int? ageMonths) {
    _gatingMonths = ageMonths != null && ageMonths > 0 ? ageMonths : null;
    final cap = blockedCovers()[cover];
    if (cap == null) return null;
    final from = coverRule?.label ?? cover;
    final to = config.cover('package')?.label ?? 'Package';
    selectCover('package');
    return CoverChange(
      "$from isn't available for a vehicle ${coverAgeLimitText(cap)} or "
      'older, so the cover was changed to $to.',
    );
  }

  // ===========================================================================
  // Fields with side effects
  // ===========================================================================

  /// JS `parseFloat`: the number at the start of the text, or null.
  static double? parseFloatJs(String value) {
    final m = RegExp(
      r'^\s*[+-]?(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?',
    ).firstMatch(value);
    return m == null ? null : double.parse(m.group(0)!.trim());
  }

  /// `recalcNewIdv`
  void _recalcNewIdv() {
    if (newIdvManual) return;
    final old = parseFloatJs(oldIdv);
    final dep = depreciation.isEmpty ? 0.0 : parseFloatJs(depreciation);
    if (old == null || old <= 0 || dep == null) return;
    newIdv = (old * (1 - dep / 100)).toStringAsFixed(2);
  }

  void setOldIdv(String value) {
    oldIdv = value;
    newIdvManual = false;
    _recalcNewIdv();
  }

  void setDepreciation(String value) {
    depreciation = value;
    newIdvManual = false;
    _recalcNewIdv();
  }

  /// `handleNewIdvInput`
  void setNewIdv(String value) {
    newIdv = value;
    newIdvManual = value.trim().isNotEmpty;
    if (!newIdvManual) _recalcNewIdv();
  }

  /// `cvTowingMax`
  num get towingMax => rule?.towingMaxSi ?? 3000;

  /// `handleTowingWarning`: shown while the typed amount is over the cap.
  bool get towingOverMax {
    final raw = parseFloatJs(additionalTowing);
    return raw != null && raw > towingMax;
  }

  /// `clampTowingValue`, on leaving the box.
  void clampTowing() {
    var raw = parseFloatJs(additionalTowing);
    if (raw == null) return;
    if (raw > towingMax) raw = towingMax.toDouble();
    if (raw < 0) raw = 0;
    additionalTowing = raw == raw.roundToDouble() ? '${raw.toInt()}' : '$raw';
  }

  /// `ADVANCED_DEFAULTS`: (payload key, label) of each Advanced-only field.
  static const _advancedFields = [
    ('biFuel', 'Inbuilt CNG/LPG'),
    ('cng_lpg_si', 'External CNG/LPG Kit'),
    ('nonelec_accessories_si', 'Non-Electrical Accessories'),
    ('geo_extension', 'Geographical Extension'),
    ('electrical_si', 'Electrical Fittings'),
    ('towing_si', 'Additional Towing Charge'),
    ('pa_paid_driver_count', 'PA Paid Driver / Cleaner'),
    ('pa_paid_si', null),
  ];

  /// `handleComplexityMode`: Basic resets every Advanced field. Returns the
  /// labels of those whose payload value changed.
  List<String> setAdvanced(bool value) {
    if (value == advanced) return const [];
    advanced = value;
    if (value) return const [];
    final before = buildPayload();
    biFuel = 'No';
    cngKit = '';
    nonElecAccessories = '';
    geoExt = 'None';
    elecFittings = '';
    additionalTowing = '';
    paPaidDriverCount = '';
    paPaidSi = '';
    final after = buildPayload();
    return [
      for (final (key, label) in _advancedFields)
        if (label != null && '${before[key]}' != '${after[key]}') label,
    ];
  }

  // ===========================================================================
  // Add-ons
  // ===========================================================================

  /// `cvSyncAddon`
  void setAddon(String code, bool on) {
    if (on) {
      addons.add(code);
    } else {
      _untickAddon(code);
    }
  }

  /// `cvAddonOfferKey`: the inputs which add-ons apply depends on.
  String get addonOfferKey => jsonEncode([
    cover,
    subtype,
    fuelType,
    purchDate,
    startDate,
    vehicleAgeManual ? vehicleAgeMonths : null,
    gvw,
    seatingCapacity,
    engineCc,
    llPaidDriverCount,
  ]);

  /// `cvCurrentAddonOffer`
  AddonOffer? get currentAddonOffer {
    final offer = addonOffer;
    return offer != null && offer.key == addonOfferKey ? offer : null;
  }

  /// `cvAddonProbeReady`: the rated inputs are in.
  bool get addonProbeReady {
    final r = rule;
    if (r == null) return false;
    return !(r.requiresGvw && gvw.isEmpty) &&
        !(r.requiresSeating && seatingCapacity.isEmpty) &&
        !(r.requiresCc && engineCc.isEmpty);
  }

  /// Whether the add-on check should run now (`cvRefreshAddonOffer`'s guard,
  /// less the in-flight test the controller makes).
  bool get addonOfferNeeded =>
      coverAllowsAddons && addonProbeReady && currentAddonOffer == null;

  /// `cvProbeAddons`' request: every code in [codes] at once, with a
  /// stand-in IDV (no add-on's availability depends on it).
  Map<String, dynamic> addonProbePayload(List<String> codes) {
    final r = rule!;
    return {
      'commercial_subtype': r.code,
      'cover_type': cover,
      'zone': 'Zone A',
      'fuel_type': _or(fuelType, 'Diesel'),
      'purchDate': purchDate,
      'startDate': startDate,
      if (vehicleAgeManual) 'vehicle_age_months_override': vehicleAgeMonths,
      'idv': '100000',
      'war_risk': true,
      'wall_charger': codes.contains('battery_protect'),
      'vehicle_type': 'commercial',
      'addons': {for (final code in codes) code: true},
      if (r.requiresGvw) 'gvw': gvw,
      if (r.requiresSeating) 'seating_capacity': seatingCapacity,
      if (r.requiresCc) 'cc': engineCc,
      if (r.llPaidDriverMode == 'count')
        'll_paid_driver_count': _or(llPaidDriverCount, '0'),
    };
  }

  /// The catalogue the add-on check prices: the sub-type's own codes.
  List<String> get addonCatalogue => [
    for (final code in rule?.addonCodes ?? const <String>[])
      if (commercialAddonLabels.containsKey(code)) code,
  ];

  /// The tail of `cvRefreshAddonOffer`: store the answer, untick what it does
  /// not offer, and apply the discount ceilings. Returns whether anything
  /// the request carries changed.
  bool applyAddonOffer(AddonOffer offer) {
    addonOffer = offer;
    var changed = false;
    for (final code in commercialAddonLabels.keys) {
      if (!offer.codes.contains(code) && addons.contains(code)) {
        _untickAddon(code);
        changed = true;
      }
    }
    if (!offer.warRisk && warRisk == 'Yes') {
      warRisk = 'No';
      changed = true;
    }
    if (!offer.wallCharger && wallCharger == 'Yes') {
      wallCharger = 'No';
      changed = true;
    }
    final pct = offer.ceilings['nil_dep'];
    if (pct != null && applyDiscountLimit(pct)) changed = true;
    return changed;
  }

  /// The add-ons step 5 offers: the sub-type's catalogue, less what the
  /// engine does not price for this vehicle.
  List<String> get offeredAddons {
    final offer = currentAddonOffer;
    if (offer == null) return const [];
    return [
      for (final code in rule?.addonCodes ?? const <String>[])
        if (offer.codes.contains(code) &&
            commercialAddonLabels.containsKey(code))
          code,
    ];
  }

  /// `discountPlaceholder`
  String get nilDepDiscountPlaceholder {
    final max = nilDepDiscountMax;
    return max == null ? 'Max' : (max > 0 ? 'Max $max' : '0');
  }

  /// `applyDiscountLimit`: an untouched box follows the engine's maximum; a
  /// typed value over it is cut. True when a typed value was cut.
  bool applyDiscountLimit(num pct) {
    final max = pct.round();
    nilDepDiscountMax = max;
    final typed = parseFloatJs(nilDepDiscountPct);
    final cut = nilDepDiscountManual && typed != null && typed > max;
    if (!nilDepDiscountManual || cut) {
      nilDepDiscountPct = max > 0 ? '$max' : '';
    }
    return cut;
  }

  /// `handleAddonDiscountInput`. Returns the "over" note, or null.
  String? setNilDepDiscount(String value) {
    final max = nilDepDiscountMax;
    if (value.trim().isEmpty) {
      nilDepDiscountManual = false;
      nilDepDiscountPct = '';
      return null;
    }
    final typed = parseFloatJs(value);
    nilDepDiscountManual = true;
    if (max != null && typed != null && typed > max) {
      nilDepDiscountPct = '$max';
      return 'Maximum allowed discount for this add-on is $max%.';
    }
    nilDepDiscountPct = value;
    return null;
  }

  /// `handleAddonDiscountBlur`: an emptied box goes back to the maximum.
  void restoreNilDepDiscount() {
    if (nilDepDiscountPct.trim().isNotEmpty) return;
    final max = nilDepDiscountMax;
    nilDepDiscountManual = false;
    nilDepDiscountPct = max != null && max > 0 ? '$max' : '';
  }

  // ===========================================================================
  // Steps
  // ===========================================================================

  /// `checkStepDisabled`
  bool stepSkipped(int step) {
    if (!coverIncludesOd && (step == 4 || step == 5)) return true;
    return step == 5 && !coverAllowsAddons;
  }

  /// `cvShownSteps`
  List<int> get shownSteps => [
    for (var s = 1; s <= 6; s++)
      if (!stepSkipped(s)) s,
  ];

  // ===========================================================================
  // The request
  // ===========================================================================

  static String _or(String value, String fallback) =>
      value.isEmpty ? fallback : value;

  /// `buildPayload()`, field for field and in the same order.
  Map<String, dynamic> buildPayload() {
    final r = rule;
    final isEv = fuelType == 'EV';
    final payload = <String, dynamic>{
      'commercial_subtype': r?.code ?? '',
      'cover_type': _or(cover, 'package'),
      'zone': _or(zone, 'Zone A'),
      'fuel_type': _or(fuelType, 'Diesel'),
      'idv': _or(newIdv, '0'),
      'old_idv': _or(oldIdv, '0'),
      'depreciation': _or(depreciation, '0'),
      'purchDate': purchDate,
      'startDate': startDate,
      if (vehicleAgeManual) 'vehicle_age_months_override': vehicleAgeMonths,
      'od_discount': _or(odDiscount, '0'),
      'ncb': _or(ncb, '0%'),
      'electrical_si': _or(elecFittings, '0'),
      'nonelec_accessories_si': _or(nonElecAccessories, '0'),
      'cng_lpg_si': isEv ? '0' : _or(cngKit, '0'),
      'towing_si': _or(additionalTowing, '0'),
      'biFuel': isEv ? 'No' : _or(biFuel, 'No'),
      'geo_extension': geoExt.isNotEmpty && geoExt != 'None',
      'restrict_tppd': restrictTppd == 'Yes',
      'war_risk': warRisk == 'Yes',
      'wall_charger': wallCharger == 'Yes',
      'addons': {
        for (final code in r?.addonCodes ?? const <String>[])
          if (commercialAddonLabels.containsKey(code) && addons.contains(code))
            code: true,
      },
      'vehicle_type': 'commercial',
    };
    if (r != null && r.requiresGvw && gvw.isNotEmpty) payload['gvw'] = gvw;
    if (r != null && r.requiresSeating && seatingCapacity.isNotEmpty) {
      payload['seating_capacity'] = seatingCapacity;
    }
    if (r != null && r.requiresCc && engineCc.isNotEmpty) {
      payload['cc'] = engineCc;
    }
    if (r != null && r.imt23Available) payload['imt23'] = imt23 == 'Yes';
    if (nilDepDiscountManual && nilDepDiscountPct.isNotEmpty) {
      payload['nil_dep_discount_pct'] = nilDepDiscountPct;
    }
    if (r != null && r.antiTheftAvailable) {
      payload['anti_theft'] = antiTheft == 'Yes';
    }
    if (r != null && r.cpaAvailable) payload['cpa_owner'] = cpaOwner == 'Yes';
    if (r != null && r.llPaidDriverMode == 'count') {
      payload['ll_paid_driver_count'] = _or(llPaidDriverCount, '0');
    } else if (r != null && r.llPaidDriverMode == 'flag') {
      payload['ll_paid_driver'] = llPaidDriver == 'Yes';
    }
    if (r != null && r.group == 'goods') {
      payload['ll_nfpp_count'] = _or(llNfppCount, '0');
    }
    if (r != null && r.code == 'contract_carriage') {
      payload['ll_conductor'] = llConductor == 'Yes';
    }
    final paCount = num.tryParse(paPaidDriverCount.trim());
    if (paPaidDriverCount.isNotEmpty && paCount != null && paCount > 0) {
      payload['pa_paid_driver_count'] = paPaidDriverCount;
      payload['pa_paid_si'] = _or(paPaidSi, '0');
    }
    return payload;
  }

  /// `calculatePremium`'s guard: no request the engine is bound to refuse
  /// for a missing sub-type or rated input.
  bool get pricingReady {
    final r = rule;
    if (r == null) return false;
    final p = buildPayload();
    return !(r.requiresGvw && p['gvw'] == null) &&
        !(r.requiresSeating && p['seating_capacity'] == null) &&
        !(r.requiresCc && p['cc'] == null);
  }

  /// `payloadKey`: a price is current only while this is unchanged.
  String get payloadKey => jsonEncode(buildPayload());

  /// `discountInputsKey`: the request without the add-on discounts.
  String get discountInputsKey {
    final p =
        buildPayload()..removeWhere((key, _) => key.endsWith('_discount_pct'));
    return jsonEncode(p);
  }
}
