import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../../core/network/api_exception.dart';
import '../../data/calc_product.dart';
import '../../data/calculator_repository.dart';
import '../../data/save_attempt.dart';
import '../../presentation/widgets/customer_save_section.dart';
import '../domain/mediclaim_form.dart';

sealed class MediclaimSaveOutcome {
  const MediclaimSaveOutcome();
}

class MediclaimSaved extends MediclaimSaveOutcome {
  const MediclaimSaved(this.quote);
  final SavedQuote quote;
}

class MediclaimSaveFailed extends MediclaimSaveOutcome {
  const MediclaimSaveFailed(this.message);
  final String message;
}

/// Drives the Mediclaim screen: owns the [MediclaimForm], prices it on the
/// server as it changes (`scheduleCalc` / `calculatePremium`), and saves it
/// (`handleSaveQuote`).
///
/// As on the web page, every change is sent, blanks included: the server's
/// refusal ("Enter Proposer's date of birth or age.") is what the agent sees.
class MediclaimController extends ChangeNotifier {
  MediclaimController({
    required CalculatorRepository repository,
    MediclaimForm? form,
  }) : _repository = repository,
       form = form ?? MediclaimForm() {
    // The page prices once on load (`scheduleCalc()` on DOMContentLoaded).
    _schedule();
  }

  final CalculatorRepository _repository;
  final MediclaimForm form;

  /// The last price (`renderEstimate`), or null.
  Map<String, dynamic>? result;

  /// `premCalcNotice`: the server's refusal, or a network error.
  String error = '';

  /// `estimateStatus`: "Updating…" while a price is due.
  bool pending = false;
  bool saving = false;

  /// `pricedPayloadKey`: the inputs the estimate on screen was priced for.
  String? pricedKey;

  Timer? _timer;
  int _seq = 0;
  bool _inFlight = false;
  String? _inFlightKey;
  bool _disposed = false;
  final _saveAttempt = SaveAttempt();

  // ===========================================================================
  // Editing
  // ===========================================================================

  /// Applies a change and re-prices after the debounce.
  void edit(void Function(MediclaimForm f) change) {
    change(form);
    _schedule();
    _notify();
  }

  void addMember() => edit((f) => f.addMember());

  void removeMember(MediclaimMember m) => edit((f) => f.removeMember(m));

  // ===========================================================================
  // Pricing
  // ===========================================================================

  /// `estimateIsCurrent`: Save saves only what the estimate shows.
  bool get estimateIsCurrent =>
      _timer == null &&
      !_inFlight &&
      pricedKey != null &&
      pricedKey == form.payloadKey();

  /// `scheduleCalc`: nothing new to price, nothing sent.
  void _schedule() {
    final key = form.payloadKey();
    if (_timer == null &&
        (key == pricedKey && !_inFlight || _inFlight && key == _inFlightKey)) {
      return;
    }
    _timer?.cancel();
    pending = true;
    _timer = Timer(const Duration(milliseconds: mediclaimDebounceMs), () {
      _timer = null;
      calculate();
    });
  }

  /// `calculatePremium`
  Future<void> calculate() async {
    _timer?.cancel();
    _timer = null;
    final seq = ++_seq;
    // Captured before the await: a reply for inputs since edited lands with
    // a key that no longer matches, and Save stays refused.
    final key = form.payloadKey();
    _inFlight = true;
    _inFlightKey = key;
    pending = true;
    _notify();
    final outcome = await _repository.price(
      CalcProduct.mediclaim,
      jsonDecode(key) as Map<String, dynamic>,
    );
    if (_disposed || seq != _seq) return; // a newer request was sent since
    _inFlight = false;
    pending = _timer != null;
    switch (outcome) {
      case Priced(:final result):
        pricedKey = key;
        this.result = result;
        error = '';
        // A rider left out by the server is unticked, so the inputs
        // changed: price again (and Save waits for it).
        if (form.applyResult(result)) _schedule();
      case Refused(:final message):
        _showError(
          message.isEmpty ? 'This quote could not be priced.' : message,
        );
      case Unreachable(:final message):
        _showError(message);
    }
    _notify();
  }

  /// `showError`: in place of the premium, never a premium of 0.
  void _showError(String message) {
    pricedKey = null;
    result = null;
    error = message;
  }

  // ===========================================================================
  // Saving
  // ===========================================================================

  /// `handleSaveQuote`. The customer section has already insisted on a name
  /// and mobile number.
  Future<MediclaimSaveOutcome?> save(CustomerDetails customer) async {
    if (saving) return null;
    if (!estimateIsCurrent) {
      return MediclaimSaveFailed(
        pricedKey == null && error.isNotEmpty
            ? 'Fix the quote above before saving.'
            : 'The estimate is still updating. Save once it shows the new '
                'total.',
      );
    }
    final payload = {
      ...jsonDecode(pricedKey!) as Map<String, dynamic>,
      ...customer.toPayload(),
    };
    saving = true;
    _notify();
    var saved = false;
    try {
      final quote = await _repository.save(
        CalcProduct.mediclaim,
        _saveAttempt.withToken(payload),
      );
      saved = true;
      return MediclaimSaved(quote);
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.network || e.kind == ApiErrorKind.timeout) {
        return const MediclaimSaveFailed(
          "Couldn't confirm the save. Try again: the retry will not save the "
          'quote twice.',
        );
      }
      if (e.kind == ApiErrorKind.validation) _showError(e.message);
      return MediclaimSaveFailed(e.message);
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
