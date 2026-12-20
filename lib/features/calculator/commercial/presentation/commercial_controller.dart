import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../core/network/api_exception.dart';
import '../../data/calc_product.dart';
import '../../data/calculator_repository.dart';
import '../../data/save_attempt.dart';
import '../../presentation/widgets/customer_save_section.dart';
import '../domain/commercial_form.dart';

/// Where the price stands relative to what is on screen.
enum PremiumState {
  /// Nothing priced yet.
  unpriced,

  /// The sub-type or one of its rated inputs (GVW, seating, CC) is missing,
  /// so nothing is sent (`calculatePremium`'s rule guard).
  incomplete,

  /// A request for exactly these inputs is on its way.
  pending,

  /// The price shown is for exactly these inputs.
  current,

  /// Inputs changed since the last price; a new one is coming.
  stale,

  /// The engine refused these inputs, with a reason.
  refused,

  /// A date is out of range, so nothing was sent.
  date,

  /// The server was not reached.
  offline,
}

enum CommercialView { inputs, customer }

sealed class CommercialSaveOutcome {
  const CommercialSaveOutcome();
}

class CommercialSaved extends CommercialSaveOutcome {
  const CommercialSaved(this.quote);
  final SavedQuote quote;
}

class CommercialSaveFailed extends CommercialSaveOutcome {
  const CommercialSaveFailed(this.message);
  final String message;
}

/// The note under the Nil Depreciation discount box (`discountNotes`):
/// [reduced] when a new maximum cut a typed value (amber), otherwise the
/// agent typed over the maximum (red). Cleared by a price for other inputs.
class DiscountNote {
  const DiscountNote(this.text, this.reduced, this.inputs);
  final String text;
  final bool reduced;
  final String inputs;
}

/// Drives the Commercial screen: owns the [CommercialForm], the wizard step,
/// the request loop that keeps the price in step with the inputs
/// (`calculatePremium`) and the add-on check (`cvRefreshAddonOffer`).
class CommercialController extends ChangeNotifier {
  CommercialController({
    required CalculatorRepository repository,
    CommercialForm? form,
  }) : _repository = repository,
       form = form ?? CommercialForm();

  final CalculatorRepository _repository;
  final CommercialForm form;
  final SaveAttempt _saveAttempt = SaveAttempt();

  // --- Wizard ----------------------------------------------------------------

  int step = 1;
  CommercialView view = CommercialView.inputs;

  static const stepTitles = [
    'Choose Coverage',
    'Vehicle Information',
    'Policy Information',
    'IDV & Discounts',
    'Add-On Covers',
    'Liability & PA',
  ];

  // --- Notices ---------------------------------------------------------------

  String? coverNotice;
  String? advancedNotice;
  DiscountNote? discountNote;

  /// "Maximum 15% (...)." under OD Discount (`showOdDiscountLimit`).
  String odLimitHint = '';

  // --- Pricing ---------------------------------------------------------------

  Map<String, dynamic>? result;
  String? _pricedKey;
  String? _inFlightKey;
  ({String key, PremiumState kind})? _failure;
  String calcMessage = '';
  List<String> warnings = const [];

  Timer? _timer;
  int _seq = 0;
  bool _disposed = false;
  String? _offerPendingKey;

  bool saving = false;

  bool get hasRealCalculation => result != null;

  PremiumState get premiumState {
    final key = form.payloadKey;
    if (_pricedKey != null && _pricedKey == key) return PremiumState.current;
    if (_inFlightKey == key) return PremiumState.pending;
    if (_failure != null && _failure!.key == key) return _failure!.kind;
    if (!form.pricingReady) return PremiumState.incomplete;
    return hasRealCalculation ? PremiumState.stale : PremiumState.unpriced;
  }

  bool get isCurrent => premiumState == PremiumState.current;

  /// Whether the add-on check is waiting on the server.
  bool get checkingAddons => _offerPendingKey == form.addonOfferKey;

  // ===========================================================================
  // Editing
  // ===========================================================================

  /// Applies a plain field change and re-prices.
  void edit(void Function(CommercialForm f) change, {int delayMs = 200}) {
    change(form);
    _changed(delayMs);
  }

  void _changed([int delayMs = 200]) {
    _keepStepActive();
    _schedule(delayMs);
    _notify();
  }

  void selectCover(String code) {
    // The agent choosing a cover answers the notice.
    if (!form.selectCover(code)) return;
    coverNotice = null;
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

  void setAdvanced(bool advanced) {
    final voided = form.setAdvanced(advanced);
    if (advanced) {
      advancedNotice = null;
    } else if (voided.isNotEmpty) {
      advancedNotice =
          'Options chosen in Advanced are no longer applied: '
          '${voided.join(', ')}.';
    }
    _changed();
  }

  void setNilDepDiscount(String value) {
    final note = form.setNilDepDiscount(value);
    discountNote =
        note == null ? null : DiscountNote(note, false, form.discountInputsKey);
    _changed(300);
  }

  void restoreNilDepDiscount() {
    form.restoreNilDepDiscount();
    _notify();
  }

  void clampTowing() {
    form.clampTowing();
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
  // Wizard
  // ===========================================================================

  List<int> get shownSteps => form.shownSteps;
  bool get isLastStep => step == 6;

  /// `evalActiveStepsSequence`: a skipped step moves on to step 6.
  void _keepStepActive() {
    if (form.stepSkipped(step)) step = 6;
  }

  /// `navigateWiz`. On step 6, "Bind Quote" goes to the customer panel.
  void next() {
    if (step == 6) {
      openCustomer();
      return;
    }
    var target = step + 1;
    if (target == 4 && form.stepSkipped(4)) target = 6;
    if (target == 5 && form.stepSkipped(5)) target = 6;
    step = target;
    if (step == 6) _schedule(0);
    _notify();
  }

  void back() {
    if (view == CommercialView.customer) {
      view = CommercialView.inputs;
      _notify();
      return;
    }
    var target = step - 1;
    if (target == 5 && form.stepSkipped(5)) target = 3;
    if (target == 4 && form.stepSkipped(4)) target = 3;
    if (target >= 1) step = target;
    _notify();
  }

  /// `jumpToStep`
  void jumpTo(int target) {
    if (form.stepSkipped(target)) return;
    view = CommercialView.inputs;
    step = target;
    _notify();
  }

  bool get canGoBack => view != CommercialView.inputs || step != 1;

  /// `handleFinalStep`: price, and show the customer panel.
  void openCustomer() {
    view = CommercialView.customer;
    if (!isCurrent) _schedule(0);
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
        _refreshAddonOffer();
        _notify();
        return;
      }
      calculate();
    });
  }

  /// `calculatePremium`. Also retries after a failure.
  Future<void> calculate() async {
    final seq = ++_seq;
    _timer?.cancel();
    _timer = null;

    // Nothing is priced from a date outside its range.
    if (!form.datesAreUsable) {
      _pricedKey = null;
      _inFlightKey = null;
      calcMessage = CommercialForm.dateEntryRefusal;
      _failure = (key: form.payloadKey, kind: PremiumState.date);
      _notify();
      return;
    }
    _refreshAddonOffer();
    // No request the engine is bound to refuse for a missing rated input.
    if (!form.pricingReady) {
      _inFlightKey = null;
      _notify();
      return;
    }

    final payload = form.buildPayload();
    final key = form.payloadKey;
    _inFlightKey = key;
    _notify();

    final outcome = await _repository.price(CalcProduct.commercial, payload);
    if (_disposed || seq != _seq) return; // a newer request has been sent
    _inFlightKey = null;
    if (key != form.payloadKey) {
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
        _applyResult(result);
      case Refused(:final message):
        _pricedKey = null;
        _failure = (key: key, kind: PremiumState.refused);
        calcMessage = message;
        warnings = const [];
      case Unreachable(:final message):
        _pricedKey = null;
        _failure = (key: key, kind: PremiumState.offline);
        calcMessage = message;
    }
    _notify();
  }

  /// `updatePremiumPanel`'s effects on the form.
  void _applyResult(Map<String, dynamic> r) {
    _showOdLimit(r);
    final raw = r['warnings'];
    warnings = [
      if (raw is List)
        for (final w in raw)
          if (w != null && '$w'.isNotEmpty) '$w',
    ];

    // `applyAddonDiscountCeilings`
    if (discountNote != null &&
        discountNote!.inputs != form.discountInputsKey) {
      discountNote = null;
    }
    final breakdown = r['addon_breakdown'];
    final nilDep = breakdown is Map ? breakdown['nil_dep'] : null;
    if (nilDep is Map && nilDep['max_discount_pct'] is num) {
      if (form.applyDiscountLimit(nilDep['max_discount_pct'] as num)) {
        _noteReduced();
      }
    }

    // The months the server priced.
    final months = r['vehicle_age_months'];
    final change = form.applyCoverGating(months is num ? months.toInt() : null);
    if (change != null) coverNotice = change.message;

    // A cut discount or a switched cover changed the request; a no-op
    // otherwise.
    _keepStepActive();
    _schedule(100);
  }

  void _noteReduced() {
    discountNote = DiscountNote(
      'Reduced to the ${form.nilDepDiscountMax}% maximum',
      true,
      form.discountInputsKey,
    );
  }

  /// `showOdDiscountLimit`
  void _showOdLimit(Map<String, dynamic> r) {
    final max = r['max_od_discount_pct'];
    odLimitHint = '';
    if (max is num && max < 100) {
      final label = '${r['od_discount_limit_label'] ?? ''}'.replaceFirst(
        RegExp(r'^[^,]*, '),
        '',
      );
      final shown = max == max.roundToDouble() ? '${max.toInt()}' : '$max';
      odLimitHint = 'Maximum $shown%${label.isEmpty ? '' : ' ($label)'}.';
    }
  }

  /// `cvRefreshAddonOffer`: price every add-on of the catalogue at once (each
  /// alone if the engine refuses the set) and offer the ones priced.
  Future<void> _refreshAddonOffer() async {
    final key = form.addonOfferKey;
    if (!form.addonOfferNeeded || _offerPendingKey == key) return;
    _offerPendingKey = key;
    final offer = AddonOffer(key);
    final catalogue = form.addonCatalogue;
    final all = await _repository.price(
      CalcProduct.commercial,
      form.addonProbePayload(catalogue),
    );
    if (_disposed) return;
    if (all is Priced) {
      offer.merge(all.result);
    } else if (all is Unreachable) {
      offer.message = 'Add-on availability could not be checked. Try again.';
    } else {
      offer.message = (all as Refused).message;
      for (final code in catalogue) {
        if (_offerPendingKey != key) break;
        final one = await _repository.price(
          CalcProduct.commercial,
          form.addonProbePayload([code]),
        );
        if (_disposed) return;
        if (one is Priced) {
          offer.merge(one.result);
          offer.message = '';
        }
      }
    }
    if (_offerPendingKey != key) return; // the inputs moved on meanwhile
    _offerPendingKey = null;
    if (key != form.addonOfferKey) {
      _refreshAddonOffer();
      _notify();
      return;
    }
    final cutBefore = form.nilDepDiscountManual;
    final typed = form.nilDepDiscountPct;
    if (form.applyAddonOffer(offer)) {
      if (cutBefore &&
          form.nilDepDiscountManual &&
          form.nilDepDiscountPct != typed) {
        _noteReduced();
      }
      _schedule(100);
    }
    _notify();
  }

  // ===========================================================================
  // Saving
  // ===========================================================================

  /// `handleSaveQuote`: price first if the price is not current, then save
  /// with a save token (a retry of the same quote is not saved twice).
  Future<CommercialSaveOutcome?> save(CustomerDetails customer) async {
    if (saving) return null;
    saving = true;
    _notify();
    var saved = false;
    try {
      if (!isCurrent) await calculate();
      if (!isCurrent) {
        return CommercialSaveFailed(
          calcMessage.isNotEmpty
              ? calcMessage
              : 'This quote cannot be priced yet. Fix the details above '
                  'before saving.',
        );
      }
      final total = result?['total_premium'];
      final payload = {
        ...form.buildPayload(),
        ...customer.toPayload(),
        'reg_no': customer.regNo.trim(),
      };
      final quote = await _repository.save(
        CalcProduct.commercial,
        _saveAttempt.withToken(payload),
      );
      saved = true;
      // The commercial save view answers {quote_id, redirect_url, result}
      // only (no total_premium), so the total comes from the price saved.
      return CommercialSaved(
        quote.totalPremium == 0 && total is num
            ? SavedQuote(
              id: quote.id,
              totalPremium: total,
              addedToCrm: quote.addedToCrm,
              crmFailed: quote.crmFailed,
              message: quote.message,
              alreadySaved: quote.alreadySaved,
            )
            : quote,
      );
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.network || e.kind == ApiErrorKind.timeout) {
        return const CommercialSaveFailed(
          "Couldn't confirm the save. Try again: the retry will not save the "
          'quote twice.',
        );
      }
      return CommercialSaveFailed(e.message);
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
