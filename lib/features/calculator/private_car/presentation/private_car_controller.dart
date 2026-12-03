import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../../core/network/api_exception.dart';
import '../../data/calc_product.dart';
import '../../data/calculator_repository.dart';
import '../domain/private_car_form.dart';
import '../domain/private_car_rules.dart';

/// Where the price stands relative to what is on screen (`premiumPanelState`).
enum PremiumState {
  /// Nothing priced yet.
  unpriced,

  /// A request for exactly these inputs is on its way.
  pending,

  /// The price shown is for exactly these inputs.
  current,

  /// Inputs changed since the last price; a new one is coming.
  stale,

  /// The engine (or a check before it) refused these inputs, with a reason.
  refused,

  /// A date or the typed age is invalid, so nothing was sent.
  date,

  /// The server was not reached.
  offline,
}

enum FinalView { inputs, review, customer }

/// What happened to a save.
sealed class SaveOutcome {
  const SaveOutcome();
}

class SaveDone extends SaveOutcome {
  const SaveDone(this.quote);
  final SavedQuote quote;
}

class SaveFailed extends SaveOutcome {
  const SaveFailed(this.message);
  final String message;
}

/// Drives the Private Car screen: owns the [PrivateCarForm], the wizard step
/// and the request loop that keeps a price in step with the inputs.
///
/// The loop is the web page's (`scheduleCalculation` / `calculatePremium`):
/// edits are debounced, a request is skipped when it would repeat the last
/// answer, a reply for inputs that have since changed is discarded, and a
/// refusal triggers a probe that still learns the add-ons' discount limits.
class PrivateCarController extends ChangeNotifier {
  PrivateCarController({
    required CalculatorRepository repository,
    PrivateCarForm? form,
  }) : _repository = repository,
       form = form ?? PrivateCarForm();

  final CalculatorRepository _repository;
  final PrivateCarForm form;

  // --- Wizard ----------------------------------------------------------------

  int step = 1;
  FinalView view = FinalView.inputs;

  /// The problem stopping the wizard, shown on [issueStep].
  StepIssue? issue;
  int? issueStep;

  // --- Notices ---------------------------------------------------------------

  /// The cover was switched automatically because of the vehicle's age.
  String? coverNotice;

  /// Advanced-only options stopped applying when Basic was chosen.
  String? advancedNotice;

  /// The last add-on change, e.g. "Nil Depreciation removed: not available".
  String? addonNotice;

  /// Per add-on id: the note under its discount box.
  final Map<String, DiscountNote> discountNotes = {};

  /// "Maximum 50% (vehicle up to 5 years)." under OD Discount.
  String odLimitHint = '';

  // --- Pricing ---------------------------------------------------------------

  Map<String, dynamic>? result;
  String? _pricedKey;
  String? _inFlightKey;
  ({String key, PremiumState kind})? _failure;

  /// Why the current inputs are not priced, for the agent.
  String calcMessage = '';

  /// Notes the engine attached to the price; the save repeats them.
  List<String> warnings = const [];

  Timer? _timer;
  int _seq = 0;
  bool _disposed = false;

  bool saving = false;

  bool get hasRealCalculation => result != null;

  static const _newIdvRefusal =
      'Complete or clear New IDV before pricing or saving.';
  static const _dateRefusal =
      'Correct the highlighted date before this quote can be priced.';
  static const _ageRefusal =
      'Correct the vehicle age before this quote can be priced.';
  static const saveUnknownMessage =
      'The save may have gone through. Check My Quotes before saving again.';

  PremiumState get premiumState {
    if (form.newIdvIncomplete) return PremiumState.refused;
    final key = form.payloadKey;
    if (_pricedKey != null && _pricedKey == key) return PremiumState.current;
    if (_inFlightKey == key) return PremiumState.pending;
    if (_failure != null && _failure!.key == key) return _failure!.kind;
    return hasRealCalculation ? PremiumState.stale : PremiumState.unpriced;
  }

  bool get isCurrent => premiumState == PremiumState.current;

  // ===========================================================================
  // Editing
  // ===========================================================================

  /// Applies a plain field change and re-prices.
  void edit(void Function(PrivateCarForm f) change, {int delayMs = 200}) {
    change(form);
    _changed(delayMs);
  }

  void _changed([int delayMs = 200]) {
    if (issue != null &&
        issueStep != null &&
        form.stepIssue(issueStep!) == null) {
      _clearIssue();
    }
    _keepStepActive();
    _schedule(delayMs);
    _notify();
  }

  void selectCover(CoverType cover) {
    if (!form.coverSelectable(cover)) return;
    coverNotice = null;
    form.selectCover(cover);
    final change = form.syncVehicleAge();
    if (change != null) coverNotice = change.message;
    _changed();
  }

  void setDate(String key, String value) {
    final change = form.setDate(key, value);
    if (change != null) coverNotice = change.message;
    _changed();
  }

  void setManualAge(String raw) {
    final change = form.setManualAge(raw);
    if (change != null) coverNotice = change.message;
    _changed();
  }

  void restoreAutoAge() => setManualAge('');

  void setFuelType(String value) {
    form.setFuelType(value);
    _changed();
  }

  void setAdvanced(bool advanced) {
    final voided = form.setAdvanced(advanced);
    advancedNotice =
        voided.isEmpty
            ? null
            : 'Options chosen in Advanced are no longer applied: '
                '${voided.join(', ')}.';
    _changed();
  }

  void setAddon(AddonDef def, bool on) {
    form.setAddon(def, on);
    addonNotice = '${def.label} ${on ? 'added' : 'removed'}.';
    _changed(100);
  }

  void setAddonDiscount(String id, String value) {
    final note = form.setAddonDiscount(id, value);
    if (note == null) {
      discountNotes.remove(id);
    } else {
      discountNotes[id] = DiscountNote(note, false, form.discountInputsKey);
    }
    _changed(300);
  }

  void restoreAddonDiscount(String id) {
    form.restoreAddonDiscount(id);
    _notify();
  }

  void confirmHighValuePaSeating() {
    form.highValuePaConfirmed = true;
    _changed();
  }

  void dismissCoverNotice() {
    coverNotice = null;
    _notify();
  }

  void dismissAdvancedNotice() {
    advancedNotice = null;
    _notify();
  }

  // ===========================================================================
  // Wizard navigation
  // ===========================================================================

  List<int> get activeSteps => form.activeSteps;
  bool get isLastStep => step == activeSteps.last;

  void _keepStepActive() {
    final active = activeSteps;
    if (active.contains(step)) return;
    final earlier = active.where((s) => s < step);
    step = earlier.isEmpty ? 1 : earlier.last;
  }

  void _clearIssue() {
    issue = null;
    issueStep = null;
  }

  /// `pcValidateWizard`: the first problem in steps 1..[through] wins, and
  /// the wizard moves to its step.
  bool _validateThrough(int through) {
    for (var s = 1; s <= through; s++) {
      if (form.stepSkipped(s)) continue;
      final found = form.stepIssue(s);
      if (found != null) {
        issue = found;
        issueStep = s;
        step = s;
        _notify();
        return false;
      }
    }
    _clearIssue();
    return true;
  }

  void next() {
    if (!_validateThrough(step)) return;
    final active = activeSteps;
    final index = active.indexOf(step);
    if (index == active.length - 1) {
      openReview();
      return;
    }
    step = active[index + 1];
    if (step == 6) _schedule(200);
    _notify();
  }

  void back() {
    if (view == FinalView.customer) {
      view = FinalView.review;
    } else if (view == FinalView.review) {
      view = FinalView.inputs;
      step = activeSteps.last;
    } else {
      final active = activeSteps;
      final index = active.indexOf(step);
      if (index > 0) step = active[index - 1];
      _clearIssue();
    }
    _notify();
  }

  /// `jumpToStep`: backwards freely, forwards only past valid steps.
  void jumpTo(int target) {
    if (view != FinalView.inputs) view = FinalView.inputs;
    if (form.stepSkipped(target)) return;
    if (target > step && !_validateThrough(target - 1)) return;
    _clearIssue();
    step = target;
    if (step == 6) _schedule(200);
    _notify();
  }

  bool get canGoBack => view != FinalView.inputs || step != activeSteps.first;

  void openReview() {
    if (!_validateThrough(6)) return;
    view = FinalView.review;
    if (!isCurrent) _schedule(0);
    _notify();
  }

  void continueToCustomer() {
    if (!isCurrent) return;
    view = FinalView.customer;
    _notify();
  }

  void editStep(int target) {
    view = FinalView.inputs;
    _clearIssue();
    step = form.stepSkipped(target) ? activeSteps.first : target;
    _notify();
  }

  // ===========================================================================
  // Pricing
  // ===========================================================================

  void _schedule(int delayMs) {
    _timer?.cancel();
    _timer = Timer(Duration(milliseconds: delayMs), () {
      _timer = null;
      final key = form.payloadKey;
      final refused =
          _failure != null &&
          _failure!.kind == PremiumState.refused &&
          _failure!.key == key;
      if (key == _pricedKey || key == _inFlightKey || refused) {
        _notify();
        return;
      }
      calculate();
    });
  }

  /// Retry after a failure, or price now.
  Future<void> calculate() async {
    final seq = ++_seq;
    _timer?.cancel();
    _timer = null;

    void hold(PremiumState kind, String message) {
      _pricedKey = null;
      _inFlightKey = null;
      calcMessage = message;
      _failure = (key: form.payloadKey, kind: kind);
      _notify();
    }

    // The checks the web makes before spending a request.
    if (form.newIdvIncomplete) {
      return hold(PremiumState.refused, _newIdvRefusal);
    }
    final standalone = form.standaloneIssue();
    if (standalone != null) {
      return hold(PremiumState.refused, standalone.message);
    }
    if (!form.datesAreUsable) return hold(PremiumState.date, _dateRefusal);
    if (form.ageEntryRefused) return hold(PremiumState.date, _ageRefusal);

    final payload = form.buildPayload();
    final key = form.payloadKey;
    _inFlightKey = key;
    _notify();

    final outcome = await _repository.price(CalcProduct.privateCar, payload);
    if (_disposed || seq != _seq) return; // a newer request has been sent
    _inFlightKey = null;
    if (key != form.payloadKey) {
      // The inputs moved while this was in flight: ask again.
      _schedule(200);
      _notify();
      return;
    }

    switch (outcome) {
      case Priced(:final result):
        _pricedKey = key;
        _failure = null;
        calcMessage = '';
        this.result = result;
        if (form.cover.isBundled) form.newIdv = _numText(result['idv']);
        _applyResult(result);
      case Refused(:final message):
        _pricedKey = null;
        _failure = (key: key, kind: PremiumState.refused);
        calcMessage = message;
        warnings = const [];
        if (form.cover.isBundled) form.newIdv = '';
        _probeDiscountLimits(payload, seq);
      case Unreachable(:final message):
        _pricedKey = null;
        _failure = (key: key, kind: PremiumState.offline);
        calcMessage = message;
    }
    _notify();
  }

  /// `updatePremiumPanel`'s side effects on the form.
  void _applyResult(Map<String, dynamic> r) {
    _showOdLimit(r);
    final raw = r['warnings'];
    warnings = [
      if (raw is List)
        for (final w in raw)
          if (w != null && '$w'.isNotEmpty) '$w',
    ];

    // Notes about discounts typed for inputs that have since changed are
    // no longer true.
    final inputs = form.discountInputsKey;
    discountNotes.removeWhere((_, note) => note.inputs != inputs);

    final availability = r['addon_availability'];
    if (availability is Map) {
      _applyAvailability(Map<String, dynamic>.from(availability));
    }

    final months = r['vehicle_age_months'];
    final change = form.applyCoverGating(months is num ? months.toInt() : null);
    if (change != null) coverNotice = change.message;

    // Removing an add-on or cutting a discount changes the request; this is a
    // no-op when nothing changed.
    _schedule(100);
  }

  void _applyAvailability(Map<String, dynamic> availability) {
    final applied = form.applyAvailability(availability);
    if (applied.removed.isNotEmpty) {
      addonNotice =
          '${applied.removed.join(', ')} removed: not available for this '
          'vehicle.';
    }
    for (final id in applied.cut) {
      discountNotes[id] = DiscountNote(
        'Reduced to the ${form.discountMax[id]}% maximum',
        true,
        form.discountInputsKey,
      );
    }
  }

  void _showOdLimit(Map<String, dynamic> r) {
    final max = r['max_od_discount_pct'];
    odLimitHint = '';
    if (max is num && max < 100) {
      final label = '${r['od_discount_limit_label'] ?? ''}'.replaceFirst(
        RegExp(r'^[^,]*, '),
        '',
      );
      odLimitHint =
          'Maximum ${_numText(max)}%${label.isEmpty ? '' : ' ($label)'}.';
    }
  }

  /// `probeAddonDiscountLimits`: the engine refuses an OD cover without an
  /// IDV, but the add-on discount limits do not depend on IDV, so the same
  /// request with a stand-in IDV still reveals them.
  Future<void> _probeDiscountLimits(
    Map<String, dynamic> payload,
    int seq,
  ) async {
    final probe = {...payload, 'idv': '100000', 'od_discount': '0'};
    final outcome = await _repository.price(CalcProduct.privateCar, probe);
    if (_disposed || seq != _seq || outcome is! Priced) return;
    if (_discountKeyOf(payload) != form.discountInputsKey) return;
    _showOdLimit(outcome.result);
    final availability = outcome.result['addon_availability'];
    if (availability is Map) {
      _applyAvailability(Map<String, dynamic>.from(availability));
    }
    _schedule(100);
    _notify();
  }

  static String _discountKeyOf(Map<String, dynamic> payload) {
    final p = {...payload}
      ..removeWhere((key, _) => key.endsWith('_discount_pct'));
    return jsonEncode(p);
  }

  static String _numText(Object? value) {
    if (value is! num) return '';
    return value == value.roundToDouble()
        ? value.toInt().toString()
        : value.toString();
  }

  // ===========================================================================
  // Saving
  // ===========================================================================

  /// `handleSaveQuote`. Re-prices first if the price is not current, and
  /// stays locked after a success so a second tap cannot save twice (the API
  /// save, unlike the web's, has no duplicate protection).
  Future<SaveOutcome?> save({
    required String name,
    required String mobile,
    required String email,
    required String regNo,
    required bool addToCrm,
  }) async {
    if (saving) return null;
    if (name.trim().isEmpty || mobile.trim().isEmpty) {
      return const SaveFailed(
        'Please enter customer name and mobile number before saving.',
      );
    }
    saving = true;
    _notify();
    var saved = false;
    try {
      if (!isCurrent) await calculate();
      if (!isCurrent) {
        return SaveFailed(
          calcMessage.isNotEmpty
              ? calcMessage
              : 'This quote cannot be priced yet. Fix the details above '
                  'before saving.',
        );
      }
      final quote = await _repository.save(CalcProduct.privateCar, {
        ...form.buildPayload(),
        'proposer_name': name.trim(),
        'mobile': mobile.trim(),
        'email': email.trim(),
        'reg_no': regNo.trim(),
        'add_to_crm': addToCrm,
      });
      saved = true;
      return SaveDone(quote);
    } on ApiException catch (e) {
      final unknown =
          e.kind == ApiErrorKind.network || e.kind == ApiErrorKind.timeout;
      return SaveFailed(unknown ? saveUnknownMessage : e.message);
    } finally {
      if (!saved) {
        saving = false;
        _notify();
      }
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}

/// The note under an add-on's discount box: [reduced] when the engine cut a
/// typed value, otherwise the agent typed over the maximum.
class DiscountNote {
  const DiscountNote(this.text, this.reduced, this.inputs);
  final String text;
  final bool reduced;

  /// The [PrivateCarForm.discountInputsKey] it was true for.
  final String inputs;
}
