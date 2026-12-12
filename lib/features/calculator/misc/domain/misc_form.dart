import 'dart:convert';

import 'misc_config.dart';

/// The cover was switched automatically (`applyCoverTypeAgeGating`).
class MiscCoverChange {
  const MiscCoverChange(this.message);
  final String message;
}

/// The engine's answer to "which add-ons apply to this vehicle"
/// (`miscAddonOffer`): {key, codes, warRisk, ceilings, message}.
class MiscAddonOffer {
  MiscAddonOffer(this.key);
  final String key;
  final List<String> codes = [];
  bool warRisk = false;
  final Map<String, num> ceilings = {};
  String message = '';

  /// `merge` in `miscRefreshAddonOffer`: one priced probe's add-ons.
  void merge(Map<String, dynamic> r) {
    final breakdown = r['addon_breakdown'];
    if (breakdown is Map) {
      breakdown.forEach((code, entry) {
        if (!codes.contains(code)) codes.add('$code');
        if (entry is Map && entry['max_discount_pct'] is num) {
          ceilings['$code'] = entry['max_discount_pct'] as num;
        }
      });
    }
    final war = r['war_risk_premium'];
    if (war is num && war > 0) warRisk = true;
  }
}

/// The note under the Nil Dep Discount % box (`discountNotes[uiKey]`).
class MiscDiscountNote {
  const MiscDiscountNote(
    this.text, {
    required this.reduced,
    required this.inputs,
  });
  final String text;

  /// Amber "Reduced to the N% maximum" rather than red "Maximum allowed...".
  final bool reduced;

  /// The [MiscForm.discountInputsKey] it was shown for.
  final String inputs;
}

/// The Miscellaneous Vehicle page's `uiState` and the rules its inline JS
/// applies to it (apps/calculator/templates/calculator/vehicle/misc.html).
///
/// Pure Dart. Each method names the JS function it mirrors. Pricing is never
/// done here: [buildPayload] is what the server prices.
class MiscForm {
  MiscForm({this.config = MiscConfig.fallback, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now {
    startDate = todayIso;
    for (final code in config.addonCodes) {
      addons[code] = false;
    }
  }

  final MiscConfig config;
  final DateTime Function() _clock;

  // --- uiState (defaults as on the page) -------------------------------------

  /// `selectedCover`
  String cover = 'package';

  /// `currentComplexity === 'advanced'`
  bool advanced = false;

  String miscSubtype = '';
  String zone = 'Zone A';
  String fuelType = 'Diesel';
  String biFuel = 'No';
  String seatingCapacity = '';
  String gvw = '';
  String purchDate = '';
  bool purchDateAutoFilled = false;
  late String startDate;
  String vehicleAgeDisplay = '';
  int? vehicleAgeMonths;
  bool vehicleAgeManual = false;
  String geoExt = 'No';
  String oldIdv = '';
  String depreciation = '';
  String newIdv = '';
  bool newIdvManual = false;
  String odDiscount = '';
  String ncb = '0%';
  String antiTheft = 'No';
  String elecFittings = '';
  String cngKit = '';
  String additionalTowing = '';

  /// One tick per add-on code (`uiState[miscAddonKey(code)]`).
  final Map<String, bool> addons = {};
  String nilDepDiscountPct = '';
  bool nilDepDiscountManual = false;
  String imt23 = 'No';
  String overturningCover = 'No';
  String warRisk = 'No';
  String restrictTppd = 'No';
  String cpaOwner = 'Yes';

  /// On by default, one person (VIDHUL, 31 Oct 2026).
  String llPaidDriverCount = '1';
  String llNfppCount = '';
  String paPaidDriverCount = '';
  String paPaidSi = '';

  // --- page state -------------------------------------------------------------

  bool _imt23Locked = false;
  Set<String> blockedCovers = {};

  /// `coverAgeBannerText`, or '' when no cover is blocked.
  String coverBlockedBanner = '';

  /// `miscAddonOffer`
  MiscAddonOffer? addonOffer;

  /// `window._addonDiscountMax`, by add-on code.
  final Map<String, int> discountMax = {};

  // ===========================================================================
  // Rules
  // ===========================================================================

  /// `currentRule`
  MiscSubtypeRule? get rule =>
      config.subtypes.where((r) => r.code == miscSubtype).firstOrNull;

  /// `currentCover`
  MiscCoverType? get coverRule =>
      config.covers.where((c) => c.code == cover).firstOrNull;

  bool get includesOd => coverRule?.includesOd ?? true;
  bool get addonsAllowed => coverRule?.addonsAllowed ?? false;

  /// `miscImt23Compulsory`: IMT 23 is compulsory on the add-on cover.
  bool get imt23Compulsory => coverRule?.addonsAllowed ?? false;

  /// `miscSyncImt23ToCover`
  void syncImt23ToCover() {
    final locked = imt23Compulsory;
    if (locked) {
      imt23 = 'Yes';
    } else if (_imt23Locked) {
      imt23 = 'No';
    }
    _imt23Locked = locked;
  }

  /// `miscClearCoversTheSelectionCannotHave`: a choice must not carry over,
  /// hidden, to a cover or sub-type that cannot have it.
  void clearCoversTheSelectionCannotHave() {
    final c = coverRule;
    if (!(c?.includesOd ?? false)) {
      antiTheft = 'No';
      overturningCover = 'No';
      if (!imt23Compulsory) imt23 = 'No';
    }
    if (!(rule?.imt47Available ?? false)) overturningCover = 'No';
    if (!(c?.addonsAllowed ?? false)) {
      warRisk = 'No';
      for (final code in config.addonCodes) {
        untickAddon(code);
      }
    }
  }

  /// `miscUntickAddon`
  void untickAddon(String code) {
    addons[code] = false;
    if (code == 'nil_dep') {
      // The engine refuses a weight it would not price.
      gvw = '';
      nilDepDiscountPct = '';
      nilDepDiscountManual = false;
    }
  }

  /// `syncMiscAddon`
  void setAddon(String code, bool checked) {
    if (checked) {
      addons[code] = true;
    } else {
      untickAddon(code);
    }
  }

  bool addonOn(String code) => addons[code] ?? false;

  // ===========================================================================
  // Cover, sub-type, fuel, Basic/Advanced
  // ===========================================================================

  /// `handleCoverSelection`. Returns false for a cover blocked by age.
  ///
  /// The page's Bundled Enhancement purchase-date default is not ported: misc
  /// has no `bundled_enh` cover, so that branch never runs.
  bool selectCover(String code) {
    if (blockedCovers.contains(code)) return false;
    cover = code;
    syncImt23ToCover();
    clearCoversTheSelectionCannotHave();
    return true;
  }

  /// The sub-type select's onchange.
  void setSubtype(String code) {
    miscSubtype = code;
    clearCoversTheSelectionCannotHave();
  }

  /// `ADVANCED_DEFAULTS`: (field, Basic value, payload key, label).
  static const _advancedDefaults = [
    ('biFuel', 'No', 'bifuel', 'Inbuilt Bi-Fuel'),
    ('cngKit', '', 'cng_lpg_si', 'External CNG/LPG Kit'),
    ('geoExt', 'No', 'geo_extension', 'Geographical Extension'),
    ('elecFittings', '', 'electrical_si', 'Electrical Fittings'),
    ('additionalTowing', '', 'towing_si', 'Additional Towing Charge'),
    (
      'paPaidDriverCount',
      '',
      'pa_paid_driver_count',
      'PA Paid Driver / Cleaner',
    ),
    ('paPaidSi', '', 'pa_paid_si', null),
  ];

  String _get(String key) => switch (key) {
    'biFuel' => biFuel,
    'cngKit' => cngKit,
    'geoExt' => geoExt,
    'elecFittings' => elecFittings,
    'additionalTowing' => additionalTowing,
    'paPaidDriverCount' => paPaidDriverCount,
    'paPaidSi' => paPaidSi,
    _ => throw ArgumentError(key),
  };

  void _set(String key, String v) => switch (key) {
    'biFuel' => biFuel = v,
    'cngKit' => cngKit = v,
    'geoExt' => geoExt = v,
    'elecFittings' => elecFittings = v,
    'additionalTowing' => additionalTowing = v,
    'paPaidDriverCount' => paPaidDriverCount = v,
    'paPaidSi' => paPaidSi = v,
    _ => throw ArgumentError(key),
  };

  /// `handleComplexityMode`. Going to Basic resets every Advanced field and
  /// returns the labels of those whose payload value changed.
  List<String> setAdvanced(bool value) {
    final before = buildPayload();
    advanced = value;
    if (value) return const [];
    for (final (key, basic, _, _) in _advancedDefaults) {
      if (_get(key) != basic) _set(key, basic);
    }
    final after = buildPayload();
    return [
      for (final (_, _, payloadKey, label) in _advancedDefaults)
        if (label != null && '${before[payloadKey]}' != '${after[payloadKey]}')
          label,
    ];
  }

  // ===========================================================================
  // Steps
  // ===========================================================================

  /// `checkStepDisabled`
  bool stepSkipped(int step) {
    final hideOdAndAddons = !includesOd;
    final hideAddonsOnly = !addonsAllowed;
    if (hideOdAndAddons && (step == 4 || step == 5)) return true;
    if (hideAddonsOnly && step == 5) return true;
    return false;
  }

  /// `miscShownSteps`
  List<int> get activeSteps => [
    for (var s = 1; s <= 6; s++)
      if (!stepSkipped(s)) s,
  ];

  // ===========================================================================
  // Dates and vehicle age
  // ===========================================================================

  static String iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static DateTime? parseIso(String value) {
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value);
    if (m == null) return null;
    final y = int.parse(m[1]!), mo = int.parse(m[2]!), d = int.parse(m[3]!);
    final date = DateTime(y, mo, d);
    if (date.year != y || date.month != mo || date.day != d) return null;
    return date;
  }

  String get todayIso => iso(_clock());

  /// `dateEntryShift`
  static String shift(String isoDate, int years, int days) {
    final d = parseIso(isoDate)!;
    return iso(DateTime(d.year + years, d.month, d.day + days));
  }

  /// `dateEntryShow`
  static String show(String isoDate) =>
      isoDate.length == 10
          ? '${isoDate.substring(8, 10)}-${isoDate.substring(5, 7)}-'
              '${isoDate.substring(0, 4)}'
          : isoDate;

  static bool _inRange(String value, String min, String max) =>
      RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value) &&
      value.compareTo(min) >= 0 &&
      value.compareTo(max) <= 0;

  /// `dateEntryRanges`: Policy Start Date a year either side of today;
  /// Purchase Date from 1980 to the start date.
  Map<String, ({String min, String max, String message})> get dateRanges {
    final today = todayIso;
    final startMin = shift(today, -1, 0);
    final startMax = shift(today, 1, 0);
    final startOk = _inRange(startDate, startMin, startMax);
    return {
      'startDate': (
        min: startMin,
        max: startMax,
        message:
            'Enter a policy start date between ${show(startMin)} and '
            '${show(startMax)}.',
      ),
      'purchDate': (
        min: '1980-01-01',
        max: startOk ? startDate : startMax,
        message:
            'Enter a purchase date between 1980 and the policy start date.',
      ),
    };
  }

  /// `refreshDateEntry`: the boxes holding a date outside their range.
  Map<String, String> get dateErrors {
    final errors = <String, String>{};
    dateRanges.forEach((key, range) {
      final value = key == 'startDate' ? startDate : purchDate;
      if (value.isNotEmpty && !_inRange(value, range.min, range.max)) {
        errors[key] = range.message;
      }
    });
    return errors;
  }

  /// `datesAreUsable`
  bool get datesAreUsable => dateErrors.isEmpty;

  /// `computeAgeMonthsFromDates`
  int? computeAgeMonthsFromDates(String purch, String start) {
    if (purch.isEmpty) return null;
    final p = parseIso(purch);
    final s = start.isEmpty ? _clock() : parseIso(start);
    if (p == null || s == null) return null;
    var months = (s.year - p.year) * 12 + (s.month - p.month);
    if (s.day < p.day) months -= 1;
    return months < 0 ? 0 : months;
  }

  /// `formatAgeMonths`: completed years.
  static String formatAgeMonths(int? totalMonths) =>
      totalMonths == null ? '' : '${totalMonths ~/ 12}';

  /// `parseManualAgeYears`: the first integer typed, as years.
  static int? parseManualAgeYears(String str) {
    final m = RegExp(r'(\d+)').firstMatch(str.trim());
    return m == null ? null : int.parse(m[1]!) * 12;
  }

  /// `ordinalYear`
  static String ordinalYear(int n) {
    final tens = n % 100;
    if (tens >= 11 && tens <= 13) return '${n}th';
    return '$n${const {1: 'st', 2: 'nd', 3: 'rd'}[n % 10] ?? 'th'}';
  }

  /// `vehicleAgeReadbackText`
  String get vehicleAgeReadback {
    final total = vehicleAgeMonths;
    if (total == null) return '';
    final years = total ~/ 12;
    if (!vehicleAgeManual) {
      final months = total % 12;
      return '$years year${years == 1 ? '' : 's'} $months '
          'month${months == 1 ? '' : 's'} from the dates';
    }
    return 'Priced as $years completed year${years == 1 ? '' : 's'} '
        "(the vehicle's ${ordinalYear(years + 1)} year)";
  }

  /// Purchase / start date onchange.
  MiscCoverChange? setDate(String key, String value) {
    if (key == 'startDate') {
      startDate = value;
    } else {
      purchDate = value;
      purchDateAutoFilled = false;
    }
    if (!datesAreUsable) return null;
    return syncVehicleAge();
  }

  /// The Vehicle Age box's onchange: `handleVehicleAgeSync(true)`.
  MiscCoverChange? setManualAge(String raw) {
    vehicleAgeDisplay = raw;
    return syncVehicleAge(manualEdit: true);
  }

  /// `handleVehicleAgeSync`
  MiscCoverChange? syncVehicleAge({bool manualEdit = false}) {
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
    if (!vehicleAgeManual) {
      vehicleAgeMonths = computeAgeMonthsFromDates(purchDate, startDate);
    }
    vehicleAgeDisplay = formatAgeMonths(vehicleAgeMonths);
    return applyCoverGating(vehicleAgeMonths);
  }

  /// `coverAgeLimitText`
  static String coverAgeLimitText(int cap) =>
      cap % 12 != 0 ? '$cap months' : '${cap ~/ 12} years';

  /// `coverBlockedTitle`
  String coverBlockedTitle(String code) =>
      blockedCovers.contains(code)
          ? 'Not available for a vehicle '
              '${coverAgeLimitText(config.coverAgeCaps[code] ?? 0)} or older.'
          : '';

  /// `applyCoverTypeAgeGating`. [ageMonths] is the server's
  /// `vehicle_age_months` after a price, or the form's own age before one.
  MiscCoverChange? applyCoverGating(int? ageMonths) {
    final months = ageMonths != null && ageMonths > 0 ? ageMonths : null;
    blockedCovers = {};
    final blocked = <String>[];
    final available = <String>[];
    for (final c in config.covers) {
      final cap = config.coverAgeCaps[c.code] ?? 0;
      if (cap > 0 && months != null && months >= cap) {
        blockedCovers.add(c.code);
        blocked.add(
          "${c.label} isn't available for a vehicle "
          '${coverAgeLimitText(cap)} or older.',
        );
      } else {
        available.add(c.label);
      }
    }
    coverBlockedBanner =
        blocked.isEmpty
            ? ''
            : [
              ...blocked,
              if (available.isNotEmpty) 'Available: ${available.join(', ')}.',
            ].join('\n');

    if (!blockedCovers.contains(cover)) return null;
    final from = coverRule?.label ?? cover;
    final to =
        config.covers.where((c) => c.code == 'package').firstOrNull?.label ??
        'Package';
    final limit = coverAgeLimitText(config.coverAgeCaps[cover] ?? 0);
    selectCover('package');
    return MiscCoverChange(
      "$from isn't available for a vehicle $limit or older, so the cover "
      'was changed to $to.',
    );
  }

  // ===========================================================================
  // IDV, towing
  // ===========================================================================

  /// JS `parseFloat`: the leading number, or null (NaN).
  static double? jsParseFloat(String s) {
    final m = RegExp(
      r'^\s*([+-]?(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?)',
    ).firstMatch(s);
    return m == null ? null : double.parse(m[1]!);
  }

  /// Old IDV / Depreciation oninput.
  void setOldIdv(String v) {
    oldIdv = v;
    newIdvManual = false;
    recalcNewIdv();
  }

  void setDepreciation(String v) {
    depreciation = v;
    newIdvManual = false;
    recalcNewIdv();
  }

  /// `recalcNewIdv`: New IDV = Old IDV x (1 - depreciation% / 100).
  void recalcNewIdv() {
    if (newIdvManual) return;
    final old = jsParseFloat(oldIdv);
    final dep = depreciation.isEmpty ? 0.0 : jsParseFloat(depreciation);
    if (old == null || old <= 0 || dep == null) return;
    newIdv = (old * (1 - dep / 100)).toStringAsFixed(2);
  }

  /// `handleNewIdvInput`
  void setNewIdv(String v) {
    newIdv = v;
    newIdvManual = v.trim().isNotEmpty;
    if (!newIdvManual) recalcNewIdv();
  }

  /// `handleTowingWarning`: over the cap while typing.
  bool get towingOverMax {
    final raw = jsParseFloat(additionalTowing);
    return raw != null && raw > miscTowingMax;
  }

  /// `clampTowingValue`, on leaving the box.
  void clampTowing() {
    var raw = jsParseFloat(additionalTowing);
    if (raw == null) return;
    if (raw > miscTowingMax) raw = miscTowingMax.toDouble();
    if (raw < 0) raw = 0;
    additionalTowing = _jsNumber(raw);
  }

  static String _jsNumber(num v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  // ===========================================================================
  // Add-on offer and Nil Dep discount
  // ===========================================================================

  /// `miscAddonOfferKey`
  String get addonOfferKey => jsonEncode([
    cover,
    miscSubtype,
    fuelType,
    purchDate,
    startDate,
    vehicleAgeManual ? vehicleAgeMonths : null,
  ]);

  bool get addonOfferCurrent => addonOffer?.key == addonOfferKey;

  /// `miscOfferedAddonCodes`: null until the engine has answered.
  List<String>? get offeredAddonCodes {
    final offer = addonOfferCurrent ? addonOffer : null;
    if (offer == null) return null;
    return [
      for (final code in config.addonCodes)
        if (offer.codes.contains(code)) code,
    ];
  }

  /// Whether the War Risk select is shown (step 5).
  bool get warRiskOffered =>
      includesOd &&
      addonsAllowed &&
      !(addonOfferCurrent && !addonOffer!.warRisk);

  /// `miscProbeAddons`'s payload: stand-ins for the inputs eligibility does
  /// not depend on.
  Map<String, dynamic> probePayload(List<String> codes) {
    final r = rule ?? config.subtypes.first;
    return {
      'misc_subtype': r.code,
      'cover_type': cover,
      'zone': zone.isEmpty ? 'Zone A' : zone,
      'fuel_type': fuelType.isEmpty ? 'Diesel' : fuelType,
      'purchDate': purchDate,
      'startDate': startDate,
      if (vehicleAgeManual) 'vehicle_age_months_override': vehicleAgeMonths,
      'idv': '100000',
      'war_risk': 'Yes',
      'vehicle_type': 'misc',
      'addons': {for (final code in codes) code: true},
      if (codes.contains('nil_dep')) 'gvw': '1',
      if (r.requiresSeating) 'seating_capacity': '1',
    };
  }

  /// The tail of `miscRefreshAddonOffer`: store [offer], drop what it does not
  /// offer, apply its ceilings. Returns whether anything changed the payload.
  bool applyAddonOffer(MiscAddonOffer offer) {
    addonOffer = offer;
    var changed = false;
    for (final code in config.addonCodes) {
      if (!offer.codes.contains(code) && addonOn(code)) {
        untickAddon(code);
        changed = true;
      }
    }
    if (!offer.warRisk && warRisk == 'Yes') {
      warRisk = 'No';
      changed = true;
    }
    offer.ceilings.forEach((code, pct) {
      if (applyDiscountCeiling(code, pct)) changed = true;
    });
    return changed;
  }

  /// `MISC_DISCOUNT_ADDONS`: the add-ons with a Discount % box.
  static const discountAddons = ['nil_dep'];

  /// `discountPlaceholder`
  String discountPlaceholder(String code) {
    final max = discountMax[code];
    return max == null ? 'Max' : (max > 0 ? 'Max $max' : '0');
  }

  /// `miscApplyDiscountCeiling` / `applyDiscountLimit`. True when a typed
  /// value was cut to the new maximum.
  bool applyDiscountCeiling(String code, num? pct) {
    if (!discountAddons.contains(code) || pct == null) return false;
    final maxPct = pct.round();
    discountMax[code] = maxPct;
    final before = jsParseFloat(nilDepDiscountPct);
    final cut = nilDepDiscountManual && before != null && before > maxPct;
    if (!nilDepDiscountManual || cut) {
      nilDepDiscountPct = maxPct > 0 ? '$maxPct' : '';
    }
    return cut;
  }

  /// `handleAddonDiscountInput`. Returns the red note to show, or null.
  String? setNilDepDiscount(String val) {
    final max = discountMax['nil_dep'];
    if (val.trim().isEmpty) {
      nilDepDiscountManual = false;
      nilDepDiscountPct = '';
      return null;
    }
    final typed = jsParseFloat(val);
    if (max != null && typed != null && typed > max) {
      nilDepDiscountManual = true;
      nilDepDiscountPct = '$max';
      return 'Maximum allowed discount for this add-on is $max%.';
    }
    nilDepDiscountManual = true;
    nilDepDiscountPct = val;
    return null;
  }

  /// `handleAddonDiscountBlur`: an emptied box shows the maximum again.
  void restoreNilDepDiscount() {
    if (nilDepDiscountPct.trim().isNotEmpty) return;
    final max = discountMax['nil_dep'];
    nilDepDiscountManual = false;
    nilDepDiscountPct = max != null && max > 0 ? '$max' : '';
  }

  // ===========================================================================
  // Payload
  // ===========================================================================

  /// `buildPayload`, field for field.
  Map<String, dynamic> buildPayload() {
    final picked = <String, bool>{
      for (final code in config.addonCodes)
        if (addonOn(code)) code: true,
    };
    String or(String v, String fallback) => v.isEmpty ? fallback : v;
    final payload = <String, dynamic>{
      'misc_subtype': miscSubtype,
      'zone': or(zone, 'Zone A'),
      'fuel_type': or(fuelType, 'Diesel'),
      'cover_type': or(cover, 'package'),
      'idv': or(newIdv, '0'),
      'old_idv': or(oldIdv, '0'),
      'depreciation': or(depreciation, '0'),
      'purchDate': purchDate,
      'startDate': startDate,
      // Only an age typed by hand travels; JSON.stringify drops `undefined`.
      if (vehicleAgeManual) 'vehicle_age_months_override': vehicleAgeMonths,
      'electrical_si': or(elecFittings, '0'),
      'cng_lpg_si': fuelType == 'EV' ? '0' : or(cngKit, '0'),
      'towing_si': or(additionalTowing, '0'),
      'od_discount': or(odDiscount, '0'),
      'ncb': or(ncb, '0%'),
      'anti_theft': or(antiTheft, 'No'),
      'bifuel': fuelType == 'EV' ? 'No' : or(biFuel, 'No'),
      'geo_extension': or(geoExt, 'No'),
      'imt23': or(imt23, 'No'),
      'war_risk': or(warRisk, 'No'),
      'overturning_cover': or(overturningCover, 'No'),
      'restrict_tppd': or(restrictTppd, 'No'),
      'cpa_owner': or(cpaOwner, 'Yes'),
      'll_paid_driver_count': or(llPaidDriverCount, '0'),
      'll_nfpp_count': or(llNfppCount, '0'),
      'pa_paid_driver_count': or(paPaidDriverCount, '0'),
      'pa_paid_si': or(paPaidSi, '0'),
      'addons': picked,
      'vehicle_type': 'misc',
    };
    // Sent only when they apply: the engine refuses them otherwise.
    if ((rule?.requiresSeating ?? false) && seatingCapacity.isNotEmpty) {
      payload['seating_capacity'] = seatingCapacity;
    }
    if (picked['nil_dep'] == true) {
      if (gvw.isNotEmpty) payload['gvw'] = gvw;
      if (nilDepDiscountManual && nilDepDiscountPct.isNotEmpty) {
        payload['nil_dep_discount_pct'] = nilDepDiscountPct;
      }
    }
    return payload;
  }

  /// `payloadKey`
  String get payloadKey => jsonEncode(buildPayload());

  /// `discountInputsKey`: the payload without the discount boxes.
  String get discountInputsKey {
    final p =
        buildPayload()..removeWhere((k, _) => k.endsWith('_discount_pct'));
    return jsonEncode(p);
  }
}
