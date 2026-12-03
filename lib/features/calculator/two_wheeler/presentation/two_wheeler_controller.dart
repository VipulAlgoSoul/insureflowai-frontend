import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../core/network/api_exception.dart';
import '../../data/calc_product.dart';
import '../../data/calculator_repository.dart';
import '../../data/save_attempt.dart';
import '../domain/two_wheeler_form.dart';
import '../domain/two_wheeler_rules.dart';

/// Where the price stands relative to what is on screen.
enum TwPremiumState {
  /// Nothing priced yet (the web prices nothing on page load).
  unpriced,

  /// A request for exactly these inputs is on its way.
  pending,

  /// The price shown is for exactly these inputs
  /// (`premiumVerdictIsCurrent`).
  current,

  /// Inputs changed since the last price; a new one is coming.
  stale,

  /// The engine refused these inputs, and said why.
  refused,

  /// A date is outside its range, so nothing was sent (`DATE_ENTRY_REFUSAL`).
  date,

  /// The server was not reached.
  offline,
}

/// The wizard's inputs, or the customer panel the web opens on "Bind Quote".
enum TwView { inputs, customer }

/// The web's Wizard / Stacked / List pills (`handleLayoutMode`): one step at a
/// time, every step as a folding card, or every step in one long form.
enum TwLayout { wizard, stacked, list }

sealed class TwSaveOutcome {
  const TwSaveOutcome();
}

class TwSaved extends TwSaveOutcome {
  const TwSaved(this.quote);
  final SavedQuote quote;
}

class TwSaveFailed extends TwSaveOutcome {
  const TwSaveFailed(this.message);
  final String message;
}

/// Drives the Two Wheeler screen: owns the [TwoWheelerForm], the wizard step
/// and the request loop that keeps a price in step with the inputs.
///
/// The loop is the web page's `calculatePremium`: edits are debounced, every
/// request is numbered and only the latest one's answer is used, and the
/// verdict is tied to the exact payload that earned it, so a stale price
/// never authorises a save.
class TwoWheelerController extends ChangeNotifier {
  TwoWheelerController({
    required CalculatorRepository repository,
    TwoWheelerForm? form,
  }) : _repository = repository,
       form = form ?? TwoWheelerForm();

  final CalculatorRepository _repository;
  final TwoWheelerForm form;

  int step = 1;
  TwView view = TwView.inputs;
  TwLayout layout = TwLayout.wizard;

  // --- Pricing ---------------------------------------------------------------

  /// The last priced result (`window._lastResult`).
  Map<String, dynamic>? result;
  String? _pricedKey;
  String? _inFlightKey;
  ({String key, TwPremiumState kind})? _failure;

  /// `lastCalcMessage`: why the current inputs are not priced.
  String calcMessage = '';

  /// `lastCalcWarnings`: what the engine priced around.
  List<String> warnings = const [];

  /// `odLimitHint`: "Maximum 50% (...)." under OD Discount.
  String odLimitHint = '';

  Timer? _timer;
  int _seq = 0;
  bool _disposed = false;
  bool saving = false;
  final _saveAttempt = SaveAttempt();

  static const dateRefusal =
      'Correct the highlighted date before this quote can be priced.';
  static const saveUnknownMessage =
      'The save may have gone through. Check My Quotes before saving again.';

  bool get hasRealCalculation => result != null;

  TwPremiumState get premiumState {
    final key = form.payloadKey;
    if (_pricedKey != null && _pricedKey == key) return TwPremiumState.current;
    if (_inFlightKey == key) return TwPremiumState.pending;
    if (_failure != null && _failure!.key == key) return _failure!.kind;
    if (!form.datesAreUsable) return TwPremiumState.date;
    return hasRealCalculation ? TwPremiumState.stale : TwPremiumState.unpriced;
  }

  /// `premiumVerdictIsCurrent`
  bool get isCurrent => premiumState == TwPremiumState.current;

  // ===========================================================================
  // Editing
  // ===========================================================================

  /// Applies a field change and re-prices after [delayMs] (the page's change
  /// listener: 200 ms; IDV boxes 400 ms; checkboxes and NCB 100 ms).
  void edit(void Function(TwoWheelerForm f) change, {int delayMs = 200}) {
    change(form);
    _changed(delayMs);
  }

  void _changed([int delayMs = 200]) {
    _keepStepActive();
    _schedule(delayMs);
    _notify();
  }

  /// `handleCoverSelection` (blocked covers do nothing).
  void selectCover(TwCover cover) {
    if (form.blockedCovers.containsKey(cover)) return;
    edit((f) => f.selectCover(cover));
  }

  /// `handleComplexityMode`: re-prices only if Basic reset something.
  void setAdvanced(bool advanced) {
    final before = form.payloadKey;
    form.setAdvanced(advanced);
    if (form.payloadKey != before) {
      _changed();
    } else {
      _keepStepActive();
      _notify();
    }
  }

  void dismissCoverNotice() {
    form.coverChangedNotice = null;
    _notify();
  }

  void dismissAdvancedNotice() {
    form.advancedVoidedNotice = null;
    _notify();
  }

  // ===========================================================================
  // Wizard (`navigateWiz`, `jumpToStep`, `evalActiveStepsSequence`)
  // ===========================================================================

  List<int> get activeSteps => form.activeSteps;
  bool get isLastStep => step == 6;

  /// `evalActiveStepsSequence`: a step the cover no longer uses moves on to
  /// step 6, as the web does.
  void _keepStepActive() {
    if (form.stepSkipped(step)) step = 6;
  }

  /// Next. The web's wizard checks nothing on the way: the server decides.
  /// On step 6 this is "Bind Quote" (`handleFinalStep`): price now and open
  /// the customer panel.
  void next() {
    if (step == 6) {
      view = TwView.customer;
      if (!isCurrent) _schedule(0);
      _notify();
      return;
    }
    final active = activeSteps;
    step = active[active.indexOf(step) + 1];
    if (step == 6) _schedule(0);
    _notify();
  }

  /// Back: to the previous step the cover uses.
  ///
  /// The web's `navigateWiz(-1)` sends step 6 back to step 3 whenever step 5
  /// is skipped, which on Package and Bundled Package also skips IDV &
  /// Discounts. That is a slip in the web's skip logic; the app goes back to
  /// step 4 there.
  void back() {
    if (view == TwView.customer) {
      view = TwView.inputs;
      if (layout == TwLayout.wizard) step = 6;
    } else {
      final active = activeSteps;
      final index = active.indexOf(step);
      if (index > 0) step = active[index - 1];
    }
    _notify();
  }

  void setLayout(TwLayout value) {
    if (layout == value) return;
    layout = value;
    _notify();
  }

  /// "Save & Send Quote" in the premium panel, and "Bind Quote" when every
  /// step is on screen (`handleFinalStep`): price now, open the customer form.
  void bind() {
    view = TwView.customer;
    if (!isCurrent) _schedule(0);
    _notify();
  }

  /// `jumpToStep`
  void jumpTo(int target) {
    if (form.stepSkipped(target)) return;
    view = TwView.inputs;
    step = target;
    if (step == 6) _schedule(0);
    _notify();
  }

  bool get canGoBack =>
      view != TwView.inputs ||
      (layout == TwLayout.wizard && step != activeSteps.first);

  // ===========================================================================
  // Pricing (`calculatePremium`)
  // ===========================================================================

  void _schedule(int delayMs) {
    _timer?.cancel();
    _timer = Timer(Duration(milliseconds: delayMs), () {
      _timer = null;
      final key = form.payloadKey;
      final refused =
          _failure != null &&
          _failure!.kind == TwPremiumState.refused &&
          _failure!.key == key;
      if (key == _pricedKey || key == _inFlightKey || refused) {
        _notify();
        return;
      }
      calculate();
    });
  }

  /// Prices the current inputs now (also "Try again").
  Future<void> calculate() async {
    final seq = ++_seq;
    _timer?.cancel();
    _timer = null;

    // Nothing is priced from a date outside its range.
    if (!form.datesAreUsable) {
      _pricedKey = null;
      _inFlightKey = null;
      calcMessage = dateRefusal;
      _failure = (key: form.payloadKey, kind: TwPremiumState.date);
      _notify();
      return;
    }

    final payload = form.buildPayload();
    final key = form.payloadKey;
    _inFlightKey = key;
    _notify();

    final outcome = await _repository.price(CalcProduct.twoWheeler, payload);
    if (_disposed || seq != _seq) return; // a newer request has been sent
    _inFlightKey = null;

    switch (outcome) {
      case Priced(:final result):
        _pricedKey = key;
        _failure = null;
        calcMessage = '';
        this.result = result;
        form.showBundledIdv(result);
        _updatePremiumPanel(result);
      case Refused(:final message):
        _pricedKey = null;
        _failure = (key: key, kind: TwPremiumState.refused);
        calcMessage = message;
        form.showBundledIdv(null);
        warnings = const [];
      case Unreachable(:final message):
        _pricedKey = null;
        _failure = (key: key, kind: TwPremiumState.offline);
        calcMessage = message;
    }
    // Filling a bundled New IDV does not change the request (bundled covers
    // send no idv), so the verdict stays current; but the inputs may have
    // moved while this was in flight.
    if (key != form.payloadKey) _schedule(200);
    _notify();
  }

  /// `updatePremiumPanel`'s side effects: the OD discount limit, the
  /// warnings, and cover gating on the months the SERVER priced.
  void _updatePremiumPanel(Map<String, dynamic> r) {
    _showOdDiscountLimit(r);
    final raw = r['warnings'];
    warnings = [
      if (raw is List)
        for (final w in raw)
          if (w != null && '$w'.isNotEmpty) '$w',
    ];
    final months = r['vehicle_age_months'];
    form.applyCoverGating(months is num ? months.toInt() : null);
    _keepStepActive();
  }

  /// `showOdDiscountLimit`: a 100% maximum means no limit, so nothing shows.
  void _showOdDiscountLimit(Map<String, dynamic> r) {
    final max = r['max_od_discount_pct'];
    odLimitHint = '';
    if (max is num && max < 100) {
      final label = '${r['od_discount_limit_label'] ?? ''}'.replaceFirst(
        RegExp(r'^[^,]*, '),
        '',
      );
      final pct = max == max.roundToDouble() ? '${max.toInt()}' : '$max';
      odLimitHint = 'Maximum $pct%${label.isEmpty ? '' : ' ($label)'}.';
    }
  }

  // ===========================================================================
  // Saving (`handleSaveQuote`)
  // ===========================================================================

  /// Re-prices first if the verdict is not current, and refuses without a
  /// priced answer. [extras] are the customer fields (`proposer_name`,
  /// `mobile`, `email`, `reg_no`, `add_to_crm`); `save_token` is added here.
  /// [showWarnings] is the web's one-off alert of the engine's notes, shown
  /// before the quote is saved with them; the save then goes ahead.
  Future<TwSaveOutcome?> save(
    Map<String, dynamic> extras, {
    Future<void> Function(List<String> warnings)? showWarnings,
  }) async {
    if (saving) return null;
    saving = true;
    _notify();
    var saved = false;
    try {
      if (!isCurrent) await calculate();
      if (!isCurrent) {
        return TwSaveFailed(
          calcMessage.isNotEmpty
              ? calcMessage
              : 'This quote cannot be priced yet. Fix the details above '
                  'before saving.',
        );
      }
      if (warnings.isNotEmpty && showWarnings != null) {
        await showWarnings(warnings);
      }
      final quote = await _repository.save(
        CalcProduct.twoWheeler,
        _saveAttempt.withToken({...form.buildPayload(), ...extras}),
      );
      saved = true;
      return TwSaved(quote);
    } on ApiException catch (e) {
      final unknown =
          e.kind == ApiErrorKind.network || e.kind == ApiErrorKind.timeout;
      return TwSaveFailed(unknown ? saveUnknownMessage : e.message);
    } finally {
      // Stays locked after a success, so a second tap cannot save twice.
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
