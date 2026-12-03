import 'dart:convert';

import 'two_wheeler_rules.dart';

/// Everything the agent has entered on the Two Wheeler calculator, the
/// derived values the web page keeps in `uiState`, and the rules connecting
/// them.
///
/// A port of the page's inline script, not a redesign: each method names the
/// JS function it mirrors. Plain Dart with an injectable clock, so it can be
/// tested without a widget tree or a server.
class TwoWheelerForm {
  TwoWheelerForm({this.config = TwConfig.fallback, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now {
    // `startDate: '{% now "Y-m-d" %}'`, then the page's init:
    // `handleVehicleAgeSync()`.
    startDate = todayIso;
    syncVehicleAge();
  }

  final TwConfig config;
  final DateTime Function() _clock;

  // --- Modes (`selectedCover`, `currentComplexity`) ---------------------------

  TwCover cover = TwCover.package;
  bool advanced = false;

  // --- uiState: step 2 --------------------------------------------------------

  String zone = 'Zone A';
  String engineCc = '';
  String fuelType = 'Petrol';
  String divyangjan = 'No';

  // --- uiState: step 3 --------------------------------------------------------

  String purchDate = '';
  bool purchDateAutoFilled = false;
  late String startDate;
  String endDate = '';
  bool endDateAutoFilled = false;

  /// What the Vehicle Age box shows: completed years.
  String vehicleAgeDisplay = '';
  int? vehicleAgeMonths;
  bool vehicleAgeManual = false;
  String geoExt = 'None';

  // --- uiState: step 4 --------------------------------------------------------

  String oldIdv = '';
  String depreciation = '';
  String newIdv = '';
  bool newIdvManual = false;
  String exShowroomPrice = '';
  String odDiscount = '';
  String ncb = '0%';
  String voluntaryDeduct = '0';
  String elecFittings = '';

  // --- uiState: step 5 --------------------------------------------------------

  /// Ticked boxes by [TwAddon.id], War Risk included.
  final Set<String> addons = {};
  String rsaCover = 'Basic';
  String roadTaxAmount = '';

  // --- uiState: step 6 --------------------------------------------------------

  String paOwner = 'Yes';
  String paOwnerTerm = '1 Year';
  String unnamedPa = 'No';
  String unnamedPaSi = '100000';
  String restrictTppd = 'No';

  // --- Notices ----------------------------------------------------------------

  /// `cover-changed-notice`: the page switched the cover itself.
  String? coverChangedNotice;

  /// `advanced-voided-notice`: Basic voided an Advanced choice.
  String? advancedVoidedNotice;

  /// `blockedCovers`, as the last gating left it, with each one's reason.
  Map<TwCover, TwCoverAgeBlock> blockedCovers = const {};

  // ===========================================================================
  // Dates
  // ===========================================================================

  static final _isoPattern = RegExp(r'^\d{4}-\d{2}-\d{2}$');

  /// `dateEntryIso`
  static String iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static DateTime? parseIso(String value) {
    if (!_isoPattern.hasMatch(value)) return null;
    final p = value.split('-').map(int.parse).toList();
    return DateTime(p[0], p[1], p[2]);
  }

  /// `dateEntryShow`: dd-mm-yyyy.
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

  /// `oneYearEndDate`
  static String oneYearEnd(String start) =>
      parseIso(start) == null ? '' : shift(start, 1, -1);

  /// `bundledEndDate`: the bundled policy's last day, '' without a usable
  /// purchase date.
  String bundledEnd(String purchase) {
    if (!_isoPattern.hasMatch(purchase) ||
        purchase.compareTo('1980-01-01') < 0) {
      return '';
    }
    return shift(purchase, config.bundledTpYears, -1);
  }

  /// `standaloneLatestEnd`: a year less a day from the start, or the bundled
  /// policy's last day if that comes first (and is after the start).
  String standaloneLatestEnd(String start, String purchase) {
    final oneYear = oneYearEnd(start);
    final bundled = bundledEnd(purchase);
    return (oneYear.isNotEmpty &&
            bundled.isNotEmpty &&
            bundled.compareTo(oneYear) < 0 &&
            bundled.compareTo(start) > 0)
        ? bundled
        : oneYear;
  }

  /// `dateEntryRanges`
  Map<String, TwDateRange> dateRanges() {
    final today = todayIso;
    final startMin = shift(today, -1, 0);
    final startMax = shift(today, 1, 0);
    final startOk = inRange(startDate, startMin, startMax);
    final ranges = <String, TwDateRange>{
      'startDate': TwDateRange(
        startMin,
        startMax,
        'Enter a policy start date between ${show(startMin)} and '
        '${show(startMax)}.',
      ),
      'purchDate': TwDateRange(
        '1980-01-01',
        startOk ? startDate : startMax,
        'Enter a purchase date between 1980 and the policy start date.',
      ),
    };
    var end = TwDateRange(
      startOk ? shift(startDate, 0, 1) : startMin,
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
    if (latest.isNotEmpty && latest.compareTo(end.max) < 0) {
      end = TwDateRange(
        end.min,
        latest,
        end.message,
        yearMax: end.max,
        lateMessage:
            'Standalone cover must end by ${show(latest)}, when the bundled '
            'policy ends.',
      );
    }
    ranges['endDate'] = end;
    return ranges;
  }

  /// `refreshDateEntry`: field -> message for each date outside its range.
  /// An empty box is not an error; the end date counts only on a standalone
  /// cover.
  Map<String, String> dateErrors() {
    final errors = <String, String>{};
    dateRanges().forEach((key, range) {
      if (key == 'endDate' && !cover.isStandalone) return;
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

  /// `datesAreUsable`
  bool get datesAreUsable => dateErrors().isEmpty;

  String _dateValue(String key) => switch (key) {
    'purchDate' => purchDate,
    'startDate' => startDate,
    _ => endDate,
  };

  /// `bundledPurchaseDefault`
  String get _bundledPurchaseDefault =>
      _isoPattern.hasMatch(startDate) ? startDate : todayIso;

  /// `syncDefaultPolicyEnd`: a standalone cover's end date defaults to its
  /// latest allowed day while the page's own value is in the box.
  void _syncDefaultPolicyEnd() {
    if (cover.isStandalone) {
      if (endDate.isEmpty || endDateAutoFilled) {
        final end = standaloneLatestEnd(startDate, purchDate);
        endDate = end;
        endDateAutoFilled = end.isNotEmpty;
      }
    } else if (endDateAutoFilled) {
      endDate = '';
      endDateAutoFilled = false;
    }
  }

  /// Purchase Date's `onchange`.
  void setPurchDate(String value) {
    purchDate = value;
    purchDateAutoFilled = false;
    _syncDefaultPolicyEnd();
    if (datesAreUsable) syncVehicleAge();
  }

  /// Risk Start Date's `onchange` (+ `syncDefaultBundledPurchase`).
  void setStartDate(String value) {
    startDate = value;
    if (cover.isBundled && purchDateAutoFilled) {
      purchDate = _bundledPurchaseDefault;
    }
    _syncDefaultPolicyEnd();
    if (datesAreUsable) syncVehicleAge();
  }

  /// Policy End Date's `onchange`: the agent's own value from now on.
  void setEndDate(String value) {
    endDate = value;
    endDateAutoFilled = false;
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

  /// `vehicleAgeIsKnown`
  bool get vehicleAgeIsKnown =>
      vehicleAgeManual || (purchDate.isNotEmpty && startDate.isNotEmpty);

  /// `parseManualAgeYears`: the first whole number typed, as years.
  static int? parseManualAgeYears(String str) {
    final match = RegExp(r'(\d+)').firstMatch(str.trim());
    return match == null ? null : int.parse(match.group(1)!) * 12;
  }

  /// The Vehicle Age box's `onchange`: `handleVehicleAgeSync(true)`.
  void setManualAge(String raw) {
    vehicleAgeDisplay = raw;
    syncVehicleAge(manualEdit: true);
  }

  /// `handleVehicleAgeSync`: recompute the age from the dates (unless typed)
  /// and re-gate the covers.
  void syncVehicleAge({bool manualEdit = false}) {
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
    // A date outside its range is not used.
    if (!vehicleAgeManual && !datesAreUsable) return;
    if (!vehicleAgeManual) vehicleAgeMonths = ageMonthsFromDates();
    vehicleAgeDisplay =
        vehicleAgeMonths == null ? '' : '${vehicleAgeMonths! ~/ 12}';
    applyCoverGating(vehicleAgeMonths);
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
  // Covers
  // ===========================================================================

  /// `applyCoverTypeAgeGating`: [ageMonths] is the server's
  /// vehicle_age_months after a calculate, or the page's own age before.
  /// When the selected cover is ruled out, switches to Package and sets
  /// [coverChangedNotice].
  void applyCoverGating(int? ageMonths) {
    final months = (ageMonths != null && vehicleAgeIsKnown) ? ageMonths : null;
    blockedCovers = {
      for (final c in TwCover.values)
        if (twCoverAgeBlock(config, c, months) case final block?) c: block,
    };
    final block = blockedCovers[cover];
    if (block != null) {
      final from = cover;
      _selectCover(TwCover.package, byGating: true);
      coverChangedNotice =
          '${from.label} ${block.reason}, so the cover was changed to '
          '${TwCover.package.label}.';
    }
  }

  /// `coverAgeBannerText`: the step 1 banner, or null when nothing is
  /// blocked.
  String? get coverBlockedBanner {
    if (blockedCovers.isEmpty) return null;
    final lines = [
      for (final c in TwCover.values)
        if (blockedCovers[c] case final b?) '${c.label} ${b.reason}.',
    ];
    final available = [
      for (final c in TwCover.values)
        if (!blockedCovers.containsKey(c)) c.label,
    ];
    if (available.isNotEmpty) lines.add('Available: ${available.join(', ')}.');
    return lines.join('\n');
  }

  /// `handleCoverSelection`, as the agent's tap.
  void selectCover(TwCover next) => _selectCover(next);

  void _selectCover(TwCover next, {bool byGating = false}) {
    if (blockedCovers.containsKey(next)) return;
    // The agent choosing a cover answers the notice.
    if (!byGating) coverChangedNotice = null;
    final wasBundled = cover.isBundled;
    cover = next;
    _syncBundledIdvFields(wasBundled);
    if (cover.isBundled) {
      if (purchDate.isEmpty) {
        purchDate = _bundledPurchaseDefault;
        purchDateAutoFilled = true;
        syncVehicleAge();
      }
    } else if (purchDateAutoFilled) {
      purchDate = '';
      purchDateAutoFilled = false;
      syncVehicleAge();
    }
    _syncDefaultPolicyEnd();
  }

  /// `syncBundledIdvFields`: moving into or out of the bundled covers clears
  /// every IDV box, so an IDV typed for one kind of cover never prices the
  /// other. Between the two bundled covers nothing clears.
  void _syncBundledIdvFields(bool wasBundled) {
    if (wasBundled == cover.isBundled) return;
    exShowroomPrice = '';
    oldIdv = '';
    depreciation = '';
    newIdv = '';
    newIdvManual = false;
  }

  /// `showBundledIdv`: a bundled cover's read-only New IDV is the IDV of its
  /// last priced answer, and blank after a refusal.
  void showBundledIdv(Map<String, dynamic>? result) {
    if (!cover.isBundled) return;
    final idv = result?['idv'];
    newIdv = idv is num && idv != 0 ? _jsNumber(idv) : '';
  }

  /// `String(n)` for a JSON number: 81000 not 81000.0.
  static String _jsNumber(num n) =>
      n == n.roundToDouble() ? n.toInt().toString() : n.toString();

  // ===========================================================================
  // IDV
  // ===========================================================================

  /// JS `parseFloat`: the leading number of [s], or null (NaN).
  static double? jsParseFloat(String s) {
    final m = RegExp(
      r'^\s*([+-]?(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?)',
    ).firstMatch(s);
    return m == null ? null : double.parse(m.group(1)!);
  }

  /// `recalcNewIdv`: New IDV = Old IDV x (1 - depreciation% / 100), unless the
  /// agent typed New IDV.
  void _recalcNewIdv() {
    if (newIdvManual) return;
    final old = jsParseFloat(oldIdv);
    final dep = depreciation.isEmpty ? 0.0 : jsParseFloat(depreciation);
    if (old == null || old <= 0 || dep == null) return;
    newIdv = (old * (1 - dep / 100)).toStringAsFixed(2);
  }

  /// Old IDV's `oninput`.
  void setOldIdv(String value) {
    oldIdv = value;
    newIdvManual = false;
    _recalcNewIdv();
  }

  /// Depreciation %'s `oninput`.
  void setDepreciation(String value) {
    depreciation = value;
    newIdvManual = false;
    _recalcNewIdv();
  }

  /// `handleNewIdvInput`: typing is an override; clearing reverts to auto.
  void setNewIdv(String value) {
    newIdv = value;
    newIdvManual = value.trim().isNotEmpty;
    if (!newIdvManual) _recalcNewIdv();
  }

  // ===========================================================================
  // Basic / Advanced
  // ===========================================================================

  /// `ADVANCED_DEFAULTS`: (uiState value Basic resets to, payload key, label).
  static const _advancedDefaults = [
    ('voluntaryDeduct', '0', 'voluntary_deductible', 'Voluntary Deductible'),
    ('elecFittings', '', 'electrical_si', 'Electrical Fittings'),
  ];

  /// `handleComplexityMode`: Basic resets every Advanced choice and names the
  /// ones whose payload changed in [advancedVoidedNotice].
  void setAdvanced(bool value) {
    final before = buildPayload();
    advanced = value;
    if (!value) {
      voluntaryDeduct = '0';
      elecFittings = '';
      final after = buildPayload();
      final voided = [
        for (final (_, _, payload, label) in _advancedDefaults)
          if ('${before[payload]}' != '${after[payload]}') label,
      ];
      if (voided.isNotEmpty) {
        advancedVoidedNotice =
            'Options chosen in Advanced are no longer applied: '
            '${voided.join(', ')}.';
      }
    } else {
      advancedVoidedNotice = null;
    }
  }

  // ===========================================================================
  // Add-ons
  // ===========================================================================

  bool get isElectric => fuelType == 'EV';

  /// The boxes step 5 draws: Battery Protection for an EV only, Engine
  /// Protection for anything else.
  List<TwAddon> get addonList => [
    for (final a in twAddons)
      if ((!a.electricOnly || isElectric) &&
          !(a.hideWhenElectric && isElectric))
        a,
  ];

  /// `syncCheckbox`
  void setAddon(String id, bool on) {
    if (on) {
      addons.add(id);
    } else {
      addons.remove(id);
    }
  }

  // ===========================================================================
  // Steps
  // ===========================================================================

  /// `checkStepDisabled`
  bool stepSkipped(int step) {
    if (cover.isLiability && (step == 4 || step == 5)) return true;
    return step == 5 && !cover.allowsAddons;
  }

  List<int> get activeSteps => [
    for (var s = 1; s <= 6; s++)
      if (!stepSkipped(s)) s,
  ];

  // ===========================================================================
  // The request
  // ===========================================================================

  static String _or(String value, String fallback) =>
      value.isEmpty ? fallback : value;

  /// `buildPayload()`, field for field. Keys the web leaves `undefined` (and
  /// `JSON.stringify` therefore drops) are left out.
  Map<String, dynamic> buildPayload() {
    const addonMap = {
      'nilDep': 'nil_dep',
      'returnToInvoice': 'return_to_invoice',
      'consumables': 'consumables',
      'engineProtect': 'engine_protect',
      'ncbProtection': 'ncb_protection',
      'roadTaxCover': 'road_tax_cover',
      'rsa': 'roadside_assistance',
      'batteryProtect': 'battery_protect',
    };
    final bundled = cover.isBundled;
    return {
      'cc': engineCc,
      'zone': _or(zone, 'Zone A'),
      'fuel_type': _or(fuelType, 'Petrol'),
      'cover_type': cover.code,
      if (!bundled) 'idv': _or(newIdv, '0'),
      if (bundled) 'ex_showroom_price': exShowroomPrice,
      'old_idv': bundled ? '0' : _or(oldIdv, '0'),
      'depreciation': bundled ? '0' : _or(depreciation, '0'),
      'purchDate': purchDate,
      'startDate': startDate,
      if (vehicleAgeManual) 'vehicle_age_months_override': vehicleAgeMonths,
      'endDate': endDate,
      'od_discount': _or(odDiscount, '0'),
      'ncb': _or(ncb, '0%'),
      'voluntary_deductible': _or(voluntaryDeduct, '0'),
      'electrical_si': _or(elecFittings, '0'),
      'geo_extension': geoExt.isNotEmpty && geoExt != 'None' ? 'Yes' : 'No',
      'divyangjan': _or(divyangjan, 'No'),
      'addons': {
        for (final MapEntry(:key, :value) in addonMap.entries)
          if (addons.contains(key)) value: true,
      },
      'road_tax_amount':
          addons.contains('roadTaxCover') ? _or(roadTaxAmount, '0') : '0',
      'roadside_assistance_cover': _or(rsaCover, 'Basic').toLowerCase(),
      'war_risk': addons.contains('warRisk') ? 'Yes' : 'No',
      'pa_owner': paOwner == 'Yes',
      'pa_owner_term': _or(paOwnerTerm, '1 Year'),
      'unnamed_pa': unnamedPa == 'Yes',
      'unnamed_pa_persons': '2', // rider and pillion
      'unnamed_pa_si': _or(unnamedPaSi, '100000'),
      'restrict_tppd': restrictTppd == 'Yes',
      'vehicle_type': 'two_wheeler',
    };
  }

  /// `payloadKey`: a price is current only while this is unchanged.
  String get payloadKey => jsonEncode(buildPayload());
}

class TwDateRange {
  const TwDateRange(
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
