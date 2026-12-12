import 'dart:convert';

import 'private_car_rules.dart';

/// A problem that stops the wizard leaving a step (`pcStepIssue`).
class StepIssue {
  const StepIssue(this.field, this.message);

  /// The form field the message belongs to, named as on the web (`engineCc`,
  /// `purchDate`, ...), so the screen can show it under that field.
  final String field;
  final String message;
}

/// Everything the agent has entered, plus the derived values the web page keeps
/// in `uiState`, and the rules that connect them.
///
/// This is a port of the page's state handling, not a redesign: each method
/// names the JS function it mirrors. It is plain Dart with an injectable clock
/// so it can be tested without a widget tree or a server.
class PrivateCarForm {
  PrivateCarForm({
    this.config = PrivateCarConfig.fallback,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    startDate = todayIso;
    // The page's last line of setup: `handleCoverSelection(selectedCover, false)`.
    selectCover(CoverType.bundledEnh);
  }

  final PrivateCarConfig config;
  final DateTime Function() _clock;

  // --- Modes -----------------------------------------------------------------

  CoverType cover = CoverType.bundledEnh;
  bool advanced = false;

  // --- Step 2: vehicle -------------------------------------------------------

  String zone = 'Zone B';
  String manufacturer = 'Non-Maruti';
  String seats = '5';
  String engineCc = '';
  String fuelType = 'Petrol';
  String biFuel = 'No';

  // --- Step 3: policy --------------------------------------------------------

  String purchDate = '';
  bool purchDateAutoFilled = false;
  late String startDate;
  bool startDateAutoFilled = true;
  String policyEnd = '';
  bool policyEndAutoFilled = false;

  /// What the age box shows: whole years.
  String vehicleAgeDisplay = '';
  int? vehicleAgeMonths;
  bool vehicleAgeManual = false;
  bool ageEntryRefused = false;

  String isDrivingSchool = 'No';
  String geoExt = 'None';

  // --- Step 4: IDV & discounts -----------------------------------------------

  String oldIdv = '';
  String depreciation = '5';
  String newIdv = '';
  bool newIdvManual = false;
  String exShowroomPrice = '';
  String odDiscount = '';
  String ncb = '0%';
  String antiTheft = 'Yes';
  String voluntaryDeduct = '0';
  String elecFittings = '';
  String cngKit = '';
  String basicTowingSi = '';

  // --- Step 5: add-ons -------------------------------------------------------

  /// Ticked add-ons, by [AddonDef.id].
  final Set<String> addons = {};
  String warRisk = 'No';

  /// The add-ons' own controls, keyed as on the web.
  final Map<String, String> addonOptions = {
    'nilDepClaimLimit': '2',
    'returnToInvoiceCover': 'base',
    'hybridProtectCover': 'basic',
    'rsaCover': 'basic',
    'highValuePaSeats': '5',
    'roadTaxAmount': '',
  };
  bool batteryNoClaimLimit = false;
  bool highValuePaConfirmed = false;

  /// Discount % per add-on id, and which of them the agent typed.
  final Map<String, String> discountPct = {};
  final Set<String> discountManual = {};

  /// The engine's maximum discount per add-on id (`window._addonDiscountMax`).
  final Map<String, int> discountMax = {};

  /// The most recent `addon_availability` applied, from a price or a probe.
  /// Null until the engine has answered once (or after a fuel change), when
  /// [hiddenAddons] falls back to the fuel rule.
  Map<String, dynamic>? appliedAvailability;

  // --- Step 6: liability & PA ------------------------------------------------

  String cpaOwner = 'Yes';
  String cpaDuration = '1 Year';
  bool cpaDurationAgentSet = false;
  String llPaidDriver = 'Yes';
  String restrictTppd = 'No';
  String paPaidDriver = 'No';
  String paPaidSi = '';
  String unnamedPa = 'No';
  String unnamedPaSi = '';
  String unnamedPaSeats = '';

  // ===========================================================================
  // Dates
  // ===========================================================================

  static final _isoPattern = RegExp(r'^\d{4}-\d{2}-\d{2}$');

  static String iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static DateTime? parseIso(String value) {
    if (!_isoPattern.hasMatch(value)) return null;
    final parts = value.split('-').map(int.parse).toList();
    final d = DateTime(parts[0], parts[1], parts[2]);
    // Rejects 2026-02-30, which DateTime would roll into March.
    return iso(d) == value ? d : null;
  }

  /// dd-mm-yyyy, as the web shows dates in its messages (`dateEntryShow`).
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

  static bool inRange(String value, String min, String max) =>
      parseIso(value) != null &&
      value.compareTo(min) >= 0 &&
      value.compareTo(max) <= 0;

  /// `oneYearEndDate`
  static String oneYearEnd(String start) =>
      parseIso(start) == null ? '' : shift(start, 1, -1);

  /// `bundledEndDate`: the last day of the bundled policy's TP term.
  String bundledEnd(String purchase) {
    if (parseIso(purchase) == null || purchase.compareTo('1980-01-01') < 0) {
      return '';
    }
    return shift(purchase, config.bundledTpYears, -1);
  }

  /// `standaloneLatestEnd`
  String standaloneLatestEnd(String start, String purchase) {
    final oneYear = oneYearEnd(start);
    final bundled = bundledEnd(purchase);
    return (oneYear.isNotEmpty &&
            bundled.isNotEmpty &&
            bundled.compareTo(oneYear) < 0)
        ? bundled
        : oneYear;
  }

  /// The allowed window for each date field (`dateEntryRanges`).
  Map<String, DateRangeRule> dateRanges() {
    final today = todayIso;
    final startMin = shift(today, -1, 0);
    final startMax = shift(today, 1, 0);
    final startOk = inRange(startDate, startMin, startMax);
    final ranges = <String, DateRangeRule>{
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
    var endRule = DateRangeRule(
      startOk ? startDate : startMin,
      startOk ? shift(startDate, 1, -1) : shift(startMax, 1, -1),
      'Enter a policy end date after the start date and no more than one '
      'year after it.',
    );
    final purchOk = inRange(
      purchDate,
      ranges['purchDate']!.min,
      ranges['purchDate']!.max,
    );
    final latest =
        (purchOk && startOk) ? standaloneLatestEnd(startDate, purchDate) : '';
    if (latest.isNotEmpty && latest.compareTo(endRule.max) < 0) {
      endRule = DateRangeRule(
        endRule.min,
        latest,
        endRule.message,
        yearMax: endRule.max,
        lateMessage:
            'Standalone cover must end by ${show(latest)}, when the bundled '
            'policy ends.',
      );
    }
    ranges['policyEnd'] = endRule;
    return ranges;
  }

  /// Field -> message for every date that is filled in but out of range
  /// (`refreshDateEntry`). The end date only counts for standalone covers.
  Map<String, String> dateErrors() {
    final errors = <String, String>{};
    dateRanges().forEach((key, range) {
      if (key == 'policyEnd' && !cover.isStandalone) return;
      final value = _dateValue(key);
      if (value.isEmpty || inRange(value, range.min, range.max)) return;
      final late =
          range.lateMessage != null &&
          value.compareTo(range.max) > 0 &&
          value.compareTo(range.yearMax!) <= 0;
      errors[key] = late ? range.lateMessage! : range.message;
    });
    return errors;
  }

  bool get datesAreUsable => dateErrors().isEmpty;

  String _dateValue(String key) => switch (key) {
    'purchDate' => purchDate,
    'startDate' => startDate,
    _ => policyEnd,
  };

  /// `bundledPurchaseDefault`: a new car's purchase date defaults to the start.
  String get _bundledPurchaseDefault =>
      _isoPattern.hasMatch(startDate) ? startDate : todayIso;

  /// `syncDefaultPolicyEnd`: a standalone cover proposes its own start (the
  /// first day the vehicle is old enough) and end (the bundled policy's end,
  /// or a year).
  void _syncDefaultPolicyEnd() {
    if (cover.isStandalone) {
      if (startDateAutoFilled) {
        var proposed = '';
        final p = parseIso(purchDate);
        if (p != null && inRange(purchDate, '1980-01-01', todayIso)) {
          final minMonths = config.coverAgeMins[cover] ?? 0;
          var eligible = DateTime(p.year, p.month + minMonths, 1);
          final last = DateTime(eligible.year, eligible.month + 1, 0).day;
          eligible =
              p.day <= last
                  ? DateTime(eligible.year, eligible.month, p.day)
                  : DateTime(eligible.year, eligible.month + 1, 1);
          final candidates = [todayIso, iso(eligible)]..sort();
          proposed = candidates.last;
        }
        startDate = proposed;
      }
      if (policyEnd.isEmpty || policyEndAutoFilled) {
        final end = standaloneLatestEnd(startDate, purchDate);
        policyEnd = end;
        policyEndAutoFilled = end.isNotEmpty;
      }
    } else if (policyEnd.isNotEmpty) {
      policyEnd = '';
      policyEndAutoFilled = false;
    }
  }

  /// `pcHandleDateChange`
  CoverChange? setDate(String key, String value) {
    switch (key) {
      case 'purchDate':
        purchDate = value;
        purchDateAutoFilled = false;
      case 'startDate':
        startDate = value;
        startDateAutoFilled = false;
        if (cover.isBundled && purchDateAutoFilled) {
          purchDate = _bundledPurchaseDefault;
        }
      case 'policyEnd':
        policyEnd = value;
        policyEndAutoFilled = false;
    }
    if (key != 'policyEnd') _syncDefaultPolicyEnd();
    if (datesAreUsable &&
        (!cover.isStandalone ||
            (purchDate.isNotEmpty && startDate.isNotEmpty))) {
      return syncVehicleAge();
    }
    return null;
  }

  // ===========================================================================
  // Vehicle age
  // ===========================================================================

  /// `computeAgeMonthsFromDates`
  int? ageMonthsFromDates() {
    final p = parseIso(purchDate);
    if (p == null) return null;
    final s = parseIso(startDate) ?? _clock();
    var months = (s.year - p.year) * 12 + (s.month - p.month);
    if (s.day < p.day) months -= 1;
    return months < 0 ? 0 : months;
  }

  /// `ageMonths()`: what the add-on rules read, 0 when unknown.
  int get ageMonths => vehicleAgeMonths ?? 0;

  /// `vehicleAgeIsKnown`
  bool get vehicleAgeIsKnown =>
      vehicleAgeManual || (purchDate.isNotEmpty && startDate.isNotEmpty);

  static final _manualAge = RegExp(
    r'^\s*(\d{1,2})\s*(?:y|yr|yrs)?\s*$',
    caseSensitive: false,
  );

  /// The agent typed an age (`handleVehicleAgeSync(true)`). Empty restores
  /// the dates as the source.
  CoverChange? setManualAge(String raw) {
    vehicleAgeDisplay = raw;
    ageEntryRefused = false;
    final text = raw.trim();
    if (text.isEmpty) {
      vehicleAgeManual = false;
    } else {
      final match = _manualAge.firstMatch(text);
      final years = match == null ? null : int.parse(match.group(1)!);
      if (years != null && years <= 40) {
        vehicleAgeMonths = years * 12;
        vehicleAgeManual = true;
      } else {
        ageEntryRefused = true;
      }
    }
    return syncVehicleAge();
  }

  /// `handleVehicleAgeSync()`: recompute the age from the dates (unless typed),
  /// drop War Cover when too old, and re-gate the covers.
  CoverChange? syncVehicleAge() {
    if (ageEntryRefused) return null;
    if (!vehicleAgeManual && !datesAreUsable) return null;
    if (!vehicleAgeManual) vehicleAgeMonths = ageMonthsFromDates();
    vehicleAgeDisplay =
        vehicleAgeMonths == null ? '' : '${vehicleAgeMonths! ~/ 12}';
    if (ageMonths > config.warCoverLastMonth) warRisk = 'No';
    return applyCoverGating(vehicleAgeMonths);
  }

  /// `vehicleAgeReadbackText`
  String get vehicleAgeReadback {
    final months = vehicleAgeMonths;
    if (months == null || ageEntryRefused) return '';
    final years = months ~/ 12;
    if (!vehicleAgeManual) {
      final rest = months % 12;
      return '$years year${years == 1 ? '' : 's'} '
          '$rest month${rest == 1 ? '' : 's'} from the dates';
    }
    return 'Priced as $years completed year${years == 1 ? '' : 's'} '
        "(the vehicle's ${_ordinal(years + 1)} year)";
  }

  static String _ordinal(int n) {
    final tens = n % 100;
    if (tens >= 11 && tens <= 13) return '${n}th';
    return '$n${const {1: 'st', 2: 'nd', 3: 'rd'}[n % 10] ?? 'th'}';
  }

  /// `VEHICLE_AGE_STATUS[vehicleAgeSource()]`
  String get vehicleAgeStatus {
    if (ageEntryRefused) {
      return 'This age is not used. Correct it, or use the dates.';
    }
    if (vehicleAgeManual) {
      return 'Entered manually: changing the dates will not change it.';
    }
    final errors = dateErrors();
    if (errors.containsKey('purchDate') || errors.containsKey('startDate')) {
      return 'Correct the date above to work out the age, or type the age.';
    }
    if (purchDate.isEmpty || startDate.isEmpty) {
      return 'Enter the purchase date to work out the age, or type the age.';
    }
    return 'Automatic: worked out from the purchase and policy start dates.';
  }

  bool get canRestoreAutoAge => vehicleAgeManual || ageEntryRefused;

  // ===========================================================================
  // Covers
  // ===========================================================================

  /// Every cover unavailable at the current age, and why
  /// (`applyCoverTypeAgeGating`'s `blockedCovers`).
  Map<CoverType, CoverAgeBlock> blockedCovers([int? months]) {
    final known = vehicleAgeIsKnown ? (months ?? vehicleAgeMonths) : null;
    final blocked = <CoverType, CoverAgeBlock>{};
    for (final c in CoverType.values) {
      // A standalone cover with a purchase date the page filled in itself is
      // not judged: that date is a placeholder, not the vehicle's.
      final m = c.isStandalone && purchDateAutoFilled ? null : known;
      final block = coverAgeBlock(config, c, m);
      if (block != null) blocked[c] = block;
    }
    return blocked;
  }

  /// A standalone cover stays selectable while blocked, so the agent can fix
  /// the dates that block it; every other blocked cover is disabled.
  bool coverSelectable(CoverType c) =>
      c.isStandalone || !blockedCovers().containsKey(c);

  /// Re-gates the covers; if the selected one became unavailable, switches to
  /// Package and returns what to tell the agent.
  CoverChange? applyCoverGating(int? months) {
    final blocked = blockedCovers(months);
    final block = blocked[cover];
    if (block == null || cover.isStandalone) return null;
    final from = cover;
    selectCover(CoverType.package);
    return CoverChange(
      '${from.label} ${block.reason}, so the cover was changed to '
      '${CoverType.package.label}.',
    );
  }

  /// `handleCoverSelection`
  void selectCover(CoverType next) {
    final wasBundled = cover.isBundled;
    final wasStandalone = cover.isStandalone;
    cover = next;

    if (wasStandalone != cover.isStandalone && startDateAutoFilled) {
      startDate = cover.isStandalone ? '' : todayIso;
    }

    // `syncBundledIdvFields`: bundled and non-bundled covers take different
    // IDV inputs, so switching between them clears all of them.
    if (wasBundled != cover.isBundled) {
      exShowroomPrice = '';
      oldIdv = '';
      newIdv = '';
      newIdvManual = false;
    }

    if (cover.isBundled) {
      if (purchDate.isEmpty) {
        purchDate = _bundledPurchaseDefault;
        purchDateAutoFilled = true;
      }
    } else if (purchDateAutoFilled) {
      purchDate = '';
      purchDateAutoFilled = false;
    }

    if (cover.isBundled) {
      if (cpaDuration != '3 Years' && !cpaDurationAgentSet) {
        cpaDuration = '3 Years';
      }
    } else {
      cpaDuration = '1 Year';
      cpaDurationAgentSet = false;
    }

    if (!cover.allowsAddons) batteryNoClaimLimit = false;
    if (!(cover.allowsAddons && warCoverEligible)) warRisk = 'No';

    _syncDefaultPolicyEnd();
    if (!vehicleAgeManual) {
      vehicleAgeMonths = datesAreUsable ? ageMonthsFromDates() : null;
      vehicleAgeDisplay =
          vehicleAgeMonths == null ? '' : '${vehicleAgeMonths! ~/ 12}';
    }
  }

  // ===========================================================================
  // Fields with side effects
  // ===========================================================================

  /// `syncInput('fuelType', ...)`: cc and kW are different units, so crossing
  /// the EV line clears the engine size. The add-on availability the engine
  /// gave for the old fuel no longer applies.
  void setFuelType(String value) {
    if ((fuelType == 'EV') != (value == 'EV')) engineCc = '';
    fuelType = value;
    appliedAvailability = null;
    final own = PrivateCarAddons.powertrainAddonFor(fuelType);
    addons.removeWhere(
      (id) => PrivateCarAddons.powertrainAddons.contains(id) && id != own,
    );
  }

  /// `recalcNewIdv`
  void _recalcNewIdv() {
    if (newIdvManual) return;
    final old = double.tryParse(oldIdv);
    final dep = depreciation.isEmpty ? 0.0 : double.tryParse(depreciation);
    if (old == null || old <= 0 || dep == null) return;
    newIdv = (old * (1 - dep / 100)).toStringAsFixed(2);
  }

  void setOldIdv(String value) {
    oldIdv = value;
    newIdvManual = false;
    _recalcNewIdv();
  }

  /// `handleDepreciationInput`
  void setDepreciation(String value) {
    depreciation = value;
    if (value.isEmpty || double.tryParse(value) != null) {
      newIdvManual = false;
      _recalcNewIdv();
    }
  }

  /// `handleNewIdvInput`
  void setNewIdv(String value) {
    newIdv = value;
    newIdvManual = value.trim().isNotEmpty;
    if (!newIdvManual) _recalcNewIdv();
  }

  /// The web refuses to price while the New IDV box holds something that is
  /// not a number (`newIdvEntryIsIncomplete`).
  bool get newIdvIncomplete =>
      !cover.isLiability &&
      !cover.isBundled &&
      newIdv.trim().isNotEmpty &&
      double.tryParse(newIdv.trim()) == null;

  /// `clampTowingCoverage`
  void setTowing(String value) {
    var v = double.tryParse(value) ?? 0;
    if (v < 0) v = 0;
    if (v > towingCoverageMax) v = towingCoverageMax.toDouble();
    basicTowingSi = v == 0 ? '' : _trimNumber(v);
  }

  static String _trimNumber(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  void setCpaDuration(String value) {
    cpaDuration = value;
    cpaDurationAgentSet = true;
  }

  /// `handleComplexityMode`: going back to Basic resets every Advanced-only
  /// field. Returns the labels of the ones that had been changing the price.
  List<String> setAdvanced(bool value) {
    if (value == advanced) return const [];
    final before = buildPayload();
    advanced = value;
    if (value) return const [];
    final after = buildPayload();
    final voided = <String>[
      for (final f in _advancedFields)
        if (f.label != null && '${before[f.payload]}' != '${after[f.payload]}')
          f.label!,
    ];
    biFuel = 'No';
    isDrivingSchool = 'No';
    geoExt = 'None';
    voluntaryDeduct = '0';
    elecFittings = '';
    basicTowingSi = '';
    cngKit = '';
    paPaidDriver = 'No';
    paPaidSi = '';
    unnamedPa = 'No';
    unnamedPaSi = '';
    unnamedPaSeats = '';
    restrictTppd = 'No';
    return voided;
  }

  // ===========================================================================
  // Add-ons
  // ===========================================================================

  /// War Cover is only offered to a young enough vehicle.
  bool get warCoverEligible => ageMonths <= config.warCoverLastMonth;

  /// The add-on cards step 5 draws.
  List<AddonDef> get addonList => [
    ...PrivateCarAddons.all,
    if (warCoverEligible) PrivateCarAddons.warCover,
  ];

  bool isAddonOn(AddonDef def) =>
      def.isWarCover ? warRisk == 'Yes' : addons.contains(def.id);

  /// Add-ons the engine said this vehicle cannot have, or, before it has
  /// answered, the powertrain add-ons that do not match the fuel.
  Set<String> get hiddenAddons {
    final availability = appliedAvailability;
    if (availability == null) {
      final own = PrivateCarAddons.powertrainAddonFor(fuelType);
      return {...PrivateCarAddons.powertrainAddons}..remove(own);
    }
    final hidden = <String>{};
    availability.forEach((code, info) {
      final def = PrivateCarAddons.byCode(code);
      if (def != null && info is Map && info['available'] != true) {
        hidden.add(def.id);
      }
    });
    return hidden;
  }

  /// `syncCheckbox` / `syncYesNo`
  void setAddon(AddonDef def, bool on) {
    if (def.isWarCover) {
      warRisk = on ? 'Yes' : 'No';
      return;
    }
    if (on) {
      addons.add(def.id);
    } else {
      addons.remove(def.id);
      if (def.id == 'highValuePa') highValuePaConfirmed = false;
      if (def.id == 'batteryProtect') batteryNoClaimLimit = false;
    }
  }

  /// Only one occupant PA cover per policy (`applyOccupantPaExclusion`).
  bool get highValuePaBlocked => advanced && unnamedPa == 'Yes';
  bool get unnamedPaBlocked => addons.contains('highValuePa');

  /// `handleAddonDiscountInput`. Returns the note to show under the box.
  String? setAddonDiscount(String id, String value) {
    final max = discountMax[id];
    if (value.trim().isEmpty) {
      discountManual.remove(id);
      discountPct[id] = '';
      return null;
    }
    discountManual.add(id);
    final typed = double.tryParse(value);
    if (max != null && typed != null && typed > max) {
      discountPct[id] = '$max';
      return 'Maximum allowed discount for this add-on is $max%.';
    }
    discountPct[id] = value;
    return null;
  }

  /// `handleAddonDiscountBlur`: an emptied box goes back to the maximum.
  void restoreAddonDiscount(String id) {
    if ((discountPct[id] ?? '').trim().isNotEmpty) return;
    final max = discountMax[id];
    discountManual.remove(id);
    discountPct[id] = max != null && max > 0 ? '$max' : '';
  }

  /// `applyAddonAvailability` + `applyAddonDiscountLimits`.
  ///
  /// Unticks anything unavailable and records each add-on's maximum discount,
  /// cutting a typed discount that is over it. Returns the labels removed and
  /// the ids whose discount was cut.
  ({List<String> removed, List<String> cut}) applyAvailability(
    Map<String, dynamic> availability,
  ) {
    appliedAvailability = availability;
    final removed = <String>[];
    final cut = <String>[];
    availability.forEach((code, info) {
      final def = PrivateCarAddons.byCode(code);
      if (def == null || info is! Map) return;
      if (info['available'] != true && addons.remove(def.id)) {
        removed.add(def.label);
      }
      if (!def.discount) return;
      final pct = info['discount_pct'];
      if (pct is! num) return;
      final max = pct.round();
      discountMax[def.id] = max;
      final manual = discountManual.contains(def.id);
      final typed = double.tryParse(discountPct[def.id] ?? '');
      final over = manual && typed != null && typed > max;
      if (!manual || over) discountPct[def.id] = max > 0 ? '$max' : '';
      if (over) cut.add(def.id);
    });
    return (removed: removed, cut: cut);
  }

  // ===========================================================================
  // Steps
  // ===========================================================================

  /// `checkStepDisabled`
  bool stepSkipped(int step) {
    if (cover.isLiability && (step == 4 || step == 5)) return true;
    if (step == 5 && !cover.allowsAddons) return true;
    return step == 6 && cover.isStandalone;
  }

  List<int> get activeSteps => [
    for (var s = 1; s <= 6; s++)
      if (!stepSkipped(s)) s,
  ];

  /// `pcStandaloneIssue`
  StepIssue? standaloneIssue() {
    if (!cover.isStandalone) return null;
    for (final (key, label) in const [
      ('purchDate', 'purchase date'),
      ('startDate', 'policy start date'),
      ('policyEnd', 'policy end date'),
    ]) {
      if (_dateValue(key).isEmpty) {
        return StepIssue(key, 'Enter the $label for standalone OD.');
      }
    }
    final last = bundledEnd(purchDate);
    if (last.isNotEmpty &&
        inRange(purchDate, '1980-01-01', startDate) &&
        startDate.compareTo(last) >= 0) {
      return StepIssue(
        'startDate',
        'Policy start must be before ${show(last)}, the last day of the '
            'bundled policy.',
      );
    }
    final errors = dateErrors();
    if (errors.isNotEmpty) {
      final key = errors.keys.first;
      return StepIssue(key, errors[key]!);
    }
    final block = coverAgeBlock(
      config,
      cover,
      vehicleAgeManual ? ageMonths : ageMonthsFromDates(),
    );
    return block == null
        ? null
        : StepIssue(
          'purchDate',
          'This standalone cover ${block.reason}. Check the dates against the '
              'existing policy.',
        );
  }

  static bool _positive(String value) {
    final n = double.tryParse(value.trim());
    return n != null && n > 0;
  }

  /// `pcStepIssue`
  StepIssue? stepIssue(int step) {
    if (step == 2) {
      final cc = double.tryParse(engineCc.trim());
      if (cc == null || cc.truncate() <= 0) {
        return const StepIssue(
          'engineCc',
          'Enter Engine CC / kW of at least 1.',
        );
      }
    }
    if (step == 3) {
      final standalone = standaloneIssue();
      if (standalone != null) return standalone;
      final errors = dateErrors();
      if (errors.isNotEmpty) {
        final key = errors.keys.first;
        return StepIssue(key, errors[key]!);
      }
      if (startDate.isEmpty) {
        return const StepIssue('startDate', 'Enter the policy start date.');
      }
      if (cover.isBundled && purchDate.isEmpty) {
        return const StepIssue('purchDate', 'Enter the purchase date.');
      }
      if (ageEntryRefused) {
        return const StepIssue('vehicleAgeDisplay', ageEntryMessage);
      }
      if ((cover == CoverType.enhancement || cover == CoverType.package) &&
          !vehicleAgeIsKnown) {
        return const StepIssue(
          'vehicleAgeDisplay',
          'Enter the purchase date or enter the vehicle age in completed '
              'years.',
        );
      }
    }
    if (step == 4 && !cover.isLiability) {
      if (cover.isBundled && !_positive(exShowroomPrice)) {
        return const StepIssue(
          'exShowroomPrice',
          'Enter the ex-showroom price greater than zero.',
        );
      }
      if (!cover.isBundled) {
        if (newIdvIncomplete || !_positive(newIdv)) {
          return const StepIssue(
            'newIdv',
            'Enter a valid New IDV greater than zero, or enter Old IDV to '
                'calculate it.',
          );
        }
        if (depreciation.trim().isNotEmpty &&
            double.tryParse(depreciation.trim()) == null) {
          return const StepIssue(
            'depreciation',
            'Enter depreciation as a number.',
          );
        }
      }
    }
    return null;
  }

  static const ageEntryMessage =
      "Enter the vehicle's age in whole years, 0 to 40";

  // ===========================================================================
  // The request
  // ===========================================================================

  static const _discountFields = {
    'nilDep': 'nil_dep_discount_pct',
    'consumables': 'consumables_discount_pct',
    'engineProtect': 'engine_protect_discount_pct',
    'returnToInvoice': 'return_to_invoice_discount_pct',
    'hybridProtect': 'hybrid_protect_discount_pct',
  };

  /// `ADVANCED_DEFAULTS`: what Basic mode sends for each Advanced-only field.
  static const _advancedFields = [
    _AdvancedField('biFuel', 'No', 'Bi-Fuel'),
    _AdvancedField('driving_school', 'No', 'Driving School Vehicle'),
    _AdvancedField('geo_extension', 'No', 'Geographical Extension'),
    _AdvancedField('voluntary_deductible', '0', 'Voluntary Deductible'),
    _AdvancedField('electrical_si', '0', 'Electrical Fittings'),
    _AdvancedField('towing_si', '0', 'Additional Towing Coverage'),
    _AdvancedField('cng_lpg_si', '0', 'External CNG/LPG Kit'),
    _AdvancedField('paPaidDriver', 'No', 'PA to Paid Driver'),
    _AdvancedField('pa_paid_si', '0', null),
    _AdvancedField('unnamed_pa', 'No', 'Unnamed PA'),
    _AdvancedField('unnamed_pa_si', '0', null),
    _AdvancedField('unnamed_pa_seats', '0', null),
    _AdvancedField('restrict_tppd', 'No', 'Restrict TPPD'),
  ];

  static String _or(String value, String fallback) =>
      value.isEmpty ? fallback : value;

  /// The request body, field for field what the web's `buildPayload()` sends,
  /// so the engine sees the same input from both surfaces.
  ///
  /// One addition: `cpa_duration` beside `cpaDuration`. The engine reads
  /// either, but the API save view reads only `cpa_duration` and would store
  /// a 3-year CPA as 1yr without it.
  Map<String, dynamic> buildPayload() {
    final isEv = fuelType == 'EV';
    final payload = <String, dynamic>{
      'cc': engineCc,
      'zone': _or(zone, 'Zone B'),
      'fuel_type': _or(fuelType, 'Petrol'),
      'manufacturer': _or(manufacturer, 'Non-Maruti'),
      'is_maruti': manufacturer == 'Maruti Suzuki',
      'cover_type': cover.code,
      if (!cover.isBundled) 'idv': _or(newIdv, '0'),
      if (cover.isBundled) 'ex_showroom_price': exShowroomPrice,
      'old_idv': cover.isBundled ? '0' : _or(oldIdv, '0'),
      'depreciation': cover.isBundled ? '0' : _or(depreciation, '0'),
      'purchDate': purchDate,
      'no_of_claims': _or(addonOptions['nilDepClaimLimit']!, '2'),
      'battery_protect_claim_limit': '2',
      'return_to_invoice_cover': _or(
        addonOptions['returnToInvoiceCover']!,
        'base',
      ),
      'roadside_assistance_cover': _or(addonOptions['rsaCover']!, 'basic'),
      'hybrid_protect_cover': _or(addonOptions['hybridProtectCover']!, 'basic'),
      for (final entry in _discountFields.entries)
        if (discountManual.contains(entry.key))
          entry.value: discountPct[entry.key] ?? '',
      'road_tax_amount': _or(addonOptions['roadTaxAmount']!, '0'),
      'high_value_pa_seats': _or(addonOptions['highValuePaSeats']!, '5'),
      'startDate': startDate,
      'endDate': policyEnd,
      if (vehicleAgeManual) 'vehicle_age_months_override': vehicleAgeMonths,
      'voluntary_deductible': _or(voluntaryDeduct, '0'),
      'electrical_si': _or(elecFittings, '0'),
      'towing_si': _or(basicTowingSi, '0'),
      'cng_lpg_si': isEv ? '0' : _or(cngKit, '0'),
      'driving_school': _or(isDrivingSchool, 'No'),
      'geo_extension': geoExt != 'None' && geoExt.isNotEmpty ? 'Yes' : 'No',
      'war_risk': _or(warRisk, 'No'),
      'restrict_tppd': _or(restrictTppd, 'No'),
      'unnamed_pa': _or(unnamedPa, 'No'),
      'unnamed_pa_si': _or(unnamedPaSi, '0'),
      'unnamed_pa_seats': _or(unnamedPaSeats, '0'),
      'pa_paid_si': _or(paPaidSi, '0'),
      'battery_protect_no_claim_limit': batteryNoClaimLimit,
      'od_discount': _or(odDiscount, '0'),
      'ncb': _or(ncb, '0%'),
      'antiTheft': _or(antiTheft, 'No'),
      'addons': {
        for (final def in PrivateCarAddons.all)
          if (addons.contains(def.id)) def.code!: true,
      },
      'cpaOwner': _or(cpaOwner, 'Yes'),
      'cpaDuration': _or(cpaDuration, '1 Year'),
      'cpa_duration': cpaDuration == '3 Years' ? '3yr' : '1yr',
      'llPaidDriver': _or(llPaidDriver, 'No'),
      'paPaidDriver': _or(paPaidDriver, 'No'),
      'biFuel': isEv ? 'No' : _or(biFuel, 'No'),
      'vehicle_type': 'private_car',
    };
    if (!advanced) {
      for (final f in _advancedFields) {
        payload[f.payload] = f.sends;
      }
    }
    return payload;
  }

  /// Identity of the current request (`payloadKey`): a price is current only
  /// while this is unchanged.
  String get payloadKey =>
      jsonEncode(buildPayload()) + (ageEntryRefused ? '|age-refused' : '');

  /// The request without the add-on discounts (`discountInputsKey`): what the
  /// engine's discount maximums depend on.
  String get discountInputsKey {
    final p =
        buildPayload()..removeWhere((key, _) => key.endsWith('_discount_pct'));
    return jsonEncode(p);
  }
}

class _AdvancedField {
  const _AdvancedField(this.payload, this.sends, this.label);
  final String payload;
  final String sends;
  final String? label;
}

class DateRangeRule {
  const DateRangeRule(
    this.min,
    this.max,
    this.message, {
    this.yearMax,
    this.lateMessage,
  });

  final String min;
  final String max;
  final String message;
  final String? yearMax;
  final String? lateMessage;
}

/// The cover was switched automatically; tell the agent why.
class CoverChange {
  const CoverChange(this.message);
  final String message;
}
