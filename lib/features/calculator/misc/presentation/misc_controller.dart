import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../core/network/api_exception.dart';
import '../../data/calc_product.dart';
import '../../data/calculator_repository.dart';
import '../../data/save_attempt.dart';
import '../../presentation/widgets/customer_save_section.dart';
import '../domain/misc_form.dart';

/// Where the price stands relative to the inputs on screen.
enum MiscPremiumState {
  /// Nothing priced yet (the page does not price on load).
  unpriced,

  /// A request for exactly these inputs is on its way.
  pending,

  /// The price shown is for exactly these inputs (`premiumVerdictIsCurrent`).
  current,

  /// Inputs changed since the last price; a new one is coming.
  stale,

  /// The engine refused these inputs, with a reason.
  refused,

  /// A date is outside its range, so nothing was sent.
  date,

  /// The server was not reached.
  offline,
}

/// The inputs wizard, or the page's customer panel ("Bind Quote").
enum MiscView { inputs, finish }

sealed class MiscSaveOutcome {
  const MiscSaveOutcome();
}

class MiscSaved extends MiscSaveOutcome {
  const MiscSaved(this.quote);
  final SavedQuote quote;
}

class MiscSaveFailed extends MiscSaveOutcome {
  const MiscSaveFailed(this.message);
  final String message;
}

/// Drives the Miscellaneous Vehicle screen: owns the [MiscForm], the wizard
/// step and the loop that keeps a price in step with the inputs
/// (`calculatePremium`, `miscRefreshAddonOffer`).
class MiscController extends ChangeNotifier {
  MiscController({required CalculatorRepository repository, MiscForm? form})
    : _repository = repository,
      form = form ?? MiscForm();

  final CalculatorRepository _repository;
  final MiscForm form;

  // --- Wizard ----------------------------------------------------------------

  /// `currentWizStep`
  int step = 1;
  MiscView view = MiscView.inputs;

  // --- Notices ---------------------------------------------------------------

  /// `showCoverChangedNotice`
  String? coverNotice;

  /// `showAdvancedVoidedNotice`
  String? advancedNotice;

  /// The note under Nil Dep's Discount % box.
  MiscDiscountNote? discountNote;

  /// `odLimitHint`, under OD Discount.
  String odLimitHint = '';

  // --- Pricing ---------------------------------------------------------------

  Map<String, dynamic>? result;
  String? _pricedKey;
  String? _inFlightKey;
  ({String key, MiscPremiumState kind})? _failure;

  /// `lastCalcMessage`: why the current inputs are not priced.
  String calcMessage = '';

  /// `lastCalcWarnings`
  List<String> warnings = const [];

  Timer? _timer;
  int _seq = 0;
  bool _disposed = false;

  /// `miscAddonOfferPending`
  String? _offerPending;

  bool saving = false;
  final _saveAttempt = SaveAttempt();

  static const dateRefusal =
      'Correct the highlighted date before this quote can be priced.';
  static const _notPricedYet =
      'This quote cannot be priced yet. Fix the details above before saving.';

  bool get hasResult => result != null;

  MiscPremiumState get premiumState {
    final key = form.payloadKey;
    if (_pricedKey != null && _pricedKey == key) {
      return MiscPremiumState.current;
    }
    if (_inFlightKey == key) return MiscPremiumState.pending;
    if (_failure != null && _failure!.key == key) return _failure!.kind;
    if (_timer != null || _inFlightKey != null) {
      return hasResult ? MiscPremiumState.stale : MiscPremiumState.pending;
    }
    return hasResult ? MiscPremiumState.stale : MiscPremiumState.unpriced;
  }

  bool get isCurrent => premiumState == MiscPremiumState.current;

  // ===========================================================================
  // Editing
  // ===========================================================================

  /// A plain field change, then a price (the page-wide `change` listener).
  void edit(void Function(MiscForm f) change, {int delayMs = 200}) {
    change(form);
    _changed(delayMs);
  }

  void _changed([int delayMs = 200]) {
    _keepStepActive();
    _schedule(delayMs);
    _notify();
  }

  void selectCover(String code) {
    if (!form.selectCover(code)) return;
    coverNotice = null; // the agent choosing a cover answers the notice
    _changed();
  }

  void setSubtype(String code) => edit((f) => f.setSubtype(code));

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
    advancedNotice =
        advanced
            ? null
            : voided.isEmpty
            ? advancedNotice
            : 'Options chosen in Advanced are no longer applied: '
                '${voided.join(', ')}.';
    _changed();
  }

  void setAddon(String code, bool on) =>
      edit((f) => f.setAddon(code, on), delayMs: 100);

  void setNilDepDiscount(String value) {
    final note = form.setNilDepDiscount(value);
    discountNote =
        note == null
            ? null
            : MiscDiscountNote(
              note,
              reduced: false,
              inputs: form.discountInputsKey,
            );
    _changed(300);
  }

  void restoreNilDepDiscount() {
    form.restoreNilDepDiscount();
    _notify();
  }

  void clampTowing() => edit((f) => f.clampTowing());

  void dismissCoverNotice() {
    coverNotice = null;
    _notify();
  }

  void dismissAdvancedNotice() {
    advancedNotice = null;
    _notify();
  }

  // ===========================================================================
  // Wizard (`navigateWiz`, `jumpToStep`)
  // ===========================================================================

  List<int> get activeSteps => form.activeSteps;

  /// "Step 2 of 5" counts the steps the cover shows.
  int get stepPlace => activeSteps.indexOf(step) + 1;

  bool get isLastStep => step == 6;

  void _keepStepActive() {
    final active = activeSteps;
    if (active.contains(step)) return;
    // `evalActiveStepsSequence`: a skipped step 4 or 5 lands on 6.
    step = active.firstWhere((s) => s > step, orElse: () => active.last);
  }

  void next() {
    if (step == 6) {
      finish();
      return;
    }
    final active = activeSteps;
    step = active.firstWhere((s) => s > step, orElse: () => 6);
    if (step == 6) _schedule(0);
    _notify();
  }

  void back() {
    if (view == MiscView.finish) {
      view = MiscView.inputs;
    } else {
      final earlier = activeSteps.where((s) => s < step);
      if (earlier.isNotEmpty) step = earlier.last;
    }
    _notify();
  }

  void jumpTo(int target) {
    if (form.stepSkipped(target)) return;
    view = MiscView.inputs;
    step = target;
    if (step == 6) _schedule(0);
    _notify();
  }

  bool get canGoBack => view == MiscView.finish || step != 1;

  /// `handleFinalStep`: price, and show the customer panel.
  void finish() {
    view = MiscView.finish;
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
          _failure!.kind == MiscPremiumState.refused &&
          _failure!.key == key;
      if (key == _pricedKey || key == _inFlightKey || refused) {
        _notify();
        return;
      }
      calculate();
    });
  }

  /// `calculatePremium`
  Future<void> calculate() async {
    final seq = ++_seq;
    _timer?.cancel();
    _timer = null;

    if (!form.datesAreUsable) {
      _pricedKey = null;
      _inFlightKey = null;
      calcMessage = dateRefusal;
      _failure = (key: form.payloadKey, kind: MiscPremiumState.date);
      _notify();
      return;
    }
    unawaited(_refreshAddonOffer());

    final payload = form.buildPayload();
    final key = form.payloadKey;
    _inFlightKey = key;
    _notify();

    final outcome = await _repository.price(CalcProduct.misc, payload);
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
        _failure = (key: key, kind: MiscPremiumState.refused);
        calcMessage = message;
        warnings = const [];
      case Unreachable(:final message):
        _pricedKey = null;
        _failure = (key: key, kind: MiscPremiumState.offline);
        calcMessage = message;
    }
    _notify();
  }

  /// `updatePremiumPanel`'s effects on the form.
  void _applyResult(Map<String, dynamic> r) {
    _showOdDiscountLimit(r);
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
    if (breakdown is Map) {
      breakdown.forEach((code, entry) {
        if (entry is! Map) return;
        final pct = entry['max_discount_pct'];
        if (form.applyDiscountCeiling('$code', pct is num ? pct : null)) {
          _reducedNote();
        }
      });
    }

    // The months the SERVER priced.
    final months = r['vehicle_age_months'];
    final change = form.applyCoverGating(months is num ? months.toInt() : null);
    if (change != null) coverNotice = change.message;

    // A cut discount or switched cover changes the request; a no-op otherwise.
    _schedule(100);
  }

  void _reducedNote() {
    discountNote = MiscDiscountNote(
      'Reduced to the ${form.discountMax['nil_dep']}% maximum',
      reduced: true,
      inputs: form.discountInputsKey,
    );
  }

  /// `showOdDiscountLimit`
  void _showOdDiscountLimit(Map<String, dynamic> r) {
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

  /// `miscRefreshAddonOffer`: asks the engine which add-ons it prices for this
  /// vehicle, all at once, then each alone if it refuses the combination.
  Future<void> _refreshAddonOffer() async {
    final key = form.addonOfferKey;
    if (!form.addonsAllowed ||
        _offerPending == key ||
        form.addonOffer?.key == key) {
      return;
    }
    _offerPending = key;
    final offer = MiscAddonOffer(key);
    final codes = form.config.addonCodes;
    final all = await _repository.price(
      CalcProduct.misc,
      form.probePayload(codes),
    );
    if (_disposed) return;
    switch (all) {
      case Priced(:final result):
        offer.merge(result);
      case Refused(:final message):
        offer.message = message;
        for (final code in codes) {
          final one = await _repository.price(
            CalcProduct.misc,
            form.probePayload([code]),
          );
          if (_disposed) return;
          if (one is Priced) {
            offer.merge(one.result);
            offer.message = '';
          }
        }
      case Unreachable():
        offer.message = 'Add-on availability could not be checked. Try again.';
    }
    if (_offerPending != key) return; // the inputs moved on meanwhile
    _offerPending = null;
    if (key != form.addonOfferKey) {
      unawaited(_refreshAddonOffer());
      return;
    }
    final cutBefore = form.discountMax['nil_dep'];
    final changed = form.applyAddonOffer(offer);
    if (changed &&
        form.nilDepDiscountManual &&
        form.discountMax['nil_dep'] != cutBefore) {
      _reducedNote();
    }
    if (changed) _schedule(0);
    _notify();
  }

  // ===========================================================================
  // Saving (`handleSaveQuote`)
  // ===========================================================================

  /// Makes sure the server's verdict is a price for exactly these inputs.
  /// Returns the reason it is not, or null.
  Future<String?> ensurePriced() async {
    if (!isCurrent) await calculate();
    if (isCurrent) return null;
    return calcMessage.isNotEmpty ? calcMessage : _notPricedYet;
  }

  Future<MiscSaveOutcome?> save(CustomerDetails customer) async {
    if (saving) return null;
    saving = true;
    _notify();
    var saved = false;
    try {
      final problem = await ensurePriced();
      if (problem != null) return MiscSaveFailed(problem);
      final payload = {
        ...form.buildPayload(),
        ...customer.toPayload(),
        'reg_no': customer.regNo,
      };
      final quote = await _repository.save(
        CalcProduct.misc,
        _saveAttempt.withToken(payload),
      );
      saved = true;
      // The misc save view answers {quote_id, redirect_url, result} without
      // a total_premium: show the total it was saved with.
      final total = result?['total_premium'];
      return MiscSaved(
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
        return const MiscSaveFailed(
          "Couldn't confirm the save. Try again: the retry will not save the "
          'quote twice.',
        );
      }
      return MiscSaveFailed(e.message);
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
