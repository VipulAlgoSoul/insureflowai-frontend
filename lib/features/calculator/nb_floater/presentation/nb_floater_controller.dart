import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../../core/network/api_exception.dart';
import '../../data/calc_product.dart';
import '../../data/calculator_repository.dart';
import '../../data/save_attempt.dart';
import '../../presentation/widgets/customer_save_section.dart';
import '../domain/nb_floater_form.dart';

sealed class NbFloaterSaveOutcome {
  const NbFloaterSaveOutcome();
}

class NbFloaterSaved extends NbFloaterSaveOutcome {
  const NbFloaterSaved(this.quote);
  final SavedQuote quote;
}

class NbFloaterSaveFailed extends NbFloaterSaveOutcome {
  const NbFloaterSaveFailed(this.message);
  final String message;
}

/// Drives the Floater Mediclaim screen: owns the [NbFloaterForm], prices it
/// on the server as it changes (`scheduleCalc` / `calculatePremium`), and
/// saves exactly what was priced (`handleSaveQuote`).
class NbFloaterController extends ChangeNotifier {
  NbFloaterController({
    required CalculatorRepository repository,
    NbFloaterForm? form,
  }) : _repository = repository,
       form = form ?? NbFloaterForm() {
    // DOMContentLoaded ends with scheduleCalc().
    scheduleCalc();
  }

  /// `DEBOUNCE_MS`
  static const debounce = Duration(milliseconds: 400);

  final CalculatorRepository _repository;
  final NbFloaterForm form;

  /// The last good answer; null while [notice] is shown instead.
  Map<String, dynamic>? result;

  /// `premCalcNotice`: why there is no estimate (too few members, the
  /// server's refusal, a network error).
  String notice = '';

  /// `estimateStatus`: "Updating…" or a save flash.
  String status = '';

  bool saving = false;

  Timer? _timer; // `calcTimer`
  int _seq = 0; // `requestSeq`
  String? _pricedKey; // `pricedPayloadKey`
  bool _inFlight = false;
  String? _inFlightKey;
  bool _disposed = false;
  final _saveAttempt = SaveAttempt();

  bool get pending => _timer != null || _inFlight;

  /// `payloadKey`
  String payloadKey() => jsonEncode(form.buildPayload());

  /// `estimateIsCurrent`: Save only what the panel shows.
  bool get estimateIsCurrent =>
      _timer == null &&
      !_inFlight &&
      _pricedKey != null &&
      _pricedKey == payloadKey();

  // ===========================================================================
  // Editing
  // ===========================================================================

  /// Applies a change to sections 01-03, then `scheduleCalc`.
  void edit(void Function(NbFloaterForm f) change) {
    change(form);
    scheduleCalc();
    _notify();
  }

  // ===========================================================================
  // Pricing
  // ===========================================================================

  /// `scheduleCalc`
  void scheduleCalc() {
    final key = payloadKey();
    if (_timer == null &&
        ((key == _pricedKey && !_inFlight) ||
            (_inFlight && key == _inFlightKey))) {
      return;
    }
    _timer?.cancel();
    _timer = null;
    if (!form.canPrice) {
      _seq++; // anything in flight is now stale
      _inFlight = false;
      _pricedKey = null;
      _showError(NbFloaterConfig.minMembersMessage);
      status = '';
      _notify();
      return;
    }
    status = 'Updating…';
    _timer = Timer(debounce, () {
      _timer = null;
      calculatePremium();
    });
    _notify();
  }

  void _showError(String message) {
    notice = message;
    result = null;
  }

  /// `calculatePremium`
  Future<void> calculatePremium() async {
    final seq = ++_seq;
    _timer?.cancel();
    _timer = null;
    // Captured BEFORE the await: a reply for inputs since edited lands with
    // a key that no longer matches, and Save stays refused.
    final key = payloadKey();
    _inFlight = true;
    _inFlightKey = key;
    _notify();
    final outcome = await _repository.price(
      CalcProduct.nbFloater,
      jsonDecode(key) as Map<String, dynamic>,
    );
    if (_disposed || seq != _seq) return; // a newer request was sent since
    _inFlight = false;
    switch (outcome) {
      case Priced(:final result):
        _pricedKey = key;
        notice = '';
        this.result = result;
        form.applyServerAges(result);
        status = '';
        // A rider the server left out is unticked, so the inputs changed:
        // price again (and Save waits for it).
        if (form.renderRiders(result)) {
          Timer.run(() {
            if (!_disposed) scheduleCalc();
          });
        }
      case Refused(:final message):
        _pricedKey = null;
        _showError(message);
        status = '';
      case Unreachable():
        _pricedKey = null;
        _showError(nbFloaterNetworkError);
        status = '';
    }
    _notify();
  }

  // ===========================================================================
  // Saving
  // ===========================================================================

  /// `handleSaveQuote` (name and mobile are checked by CustomerSaveSection).
  Future<NbFloaterSaveOutcome?> save(CustomerDetails customer) async {
    if (saving) return null;
    if (!estimateIsCurrent) {
      return NbFloaterSaveFailed(
        _pricedKey == null && notice.isNotEmpty
            ? 'Fix the quote above before saving.'
            : 'The estimate is still updating. Save once it shows the new '
                'total.',
      );
    }
    final payload = {
      ...jsonDecode(_pricedKey!) as Map<String, dynamic>,
      ...customer.toPayload(),
    };
    saving = true;
    _notify();
    var saved = false;
    try {
      final quote = await _repository.save(
        CalcProduct.nbFloater,
        _saveAttempt.withToken(payload),
      );
      saved = true;
      return NbFloaterSaved(quote);
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.network || e.kind == ApiErrorKind.timeout) {
        return const NbFloaterSaveFailed(
          "Couldn't confirm the save. Try again: the retry will not save the "
          'quote twice.',
        );
      }
      if (e.kind == ApiErrorKind.validation) {
        // The page shows a refused save in the estimate panel.
        _showError(e.message);
      }
      return NbFloaterSaveFailed(e.message);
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
