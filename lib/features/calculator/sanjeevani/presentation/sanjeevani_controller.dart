import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../../core/network/api_exception.dart';
import '../../data/calc_product.dart';
import '../../data/calculator_repository.dart';
import '../../data/save_attempt.dart';
import '../../presentation/widgets/customer_save_section.dart';
import '../domain/sanjeevani_form.dart';

sealed class SanjeevaniSaveOutcome {
  const SanjeevaniSaveOutcome();
}

class SanjeevaniSaved extends SanjeevaniSaveOutcome {
  const SanjeevaniSaved(this.quote);
  final SavedQuote quote;
}

class SanjeevaniSaveFailed extends SanjeevaniSaveOutcome {
  const SanjeevaniSaveFailed(this.message);
  final String message;
}

/// Drives the Arogya Sanjeevani screen: owns the [SanjeevaniForm], prices it
/// on the server as it changes (`scheduleCalc` / `calculatePremium`), and
/// saves exactly what was priced (`handleSaveQuote`).
///
/// The web page checks nothing itself before asking: every rule (entry ages,
/// a child without a parent, a Floater of one) is the server's, and its
/// refusal is shown in place of the estimate. This does the same.
class SanjeevaniController extends ChangeNotifier {
  SanjeevaniController({
    required CalculatorRepository repository,
    SanjeevaniForm? form,
  }) : _repository = repository,
       form = form ?? SanjeevaniForm() {
    // DOMContentLoaded: scheduleCalc().
    scheduleCalc();
  }

  /// `DEBOUNCE_MS`
  static const debounce = Duration(milliseconds: 400);

  final CalculatorRepository _repository;
  final SanjeevaniForm form;

  /// The server's last result, for the inputs in [_pricedKey].
  Map<String, dynamic>? result;

  /// `premCalcNotice`: the server's refusal, or why it was not reached.
  String error = '';

  /// `flash`: a short message about Save.
  String? flashMessage;

  bool saving = false;

  Timer? _timer; // calcTimer
  Timer? _flashTimer;
  int _seq = 0; // requestSeq
  String? _pricedKey; // pricedPayloadKey
  bool _inFlight = false;
  String? _inFlightKey;
  bool _disposed = false;
  final _saveAttempt = SaveAttempt();

  /// "Updating…" while a recalculation waits or is on its way.
  bool get updating => _timer != null || _inFlight;

  /// `estimateIsCurrent`
  bool get estimateIsCurrent =>
      _timer == null &&
      !_inFlight &&
      _pricedKey != null &&
      _pricedKey == form.payloadKey();

  /// The server's notes (`renderNotes`); before the first answer, the page's
  /// own Co-pay line.
  List<Map<String, dynamic>> get notes {
    final n = result?['notes'];
    if (n is List) {
      return [
        for (final x in n)
          if (x is Map) Map<String, dynamic>.from(x),
      ];
    }
    return const [
      {'code': 'copay', 'title': 'Co-pay', 'text': sanjeevaniCopayNote},
    ];
  }

  // ===========================================================================
  // Editing
  // ===========================================================================

  /// Applies a change and re-prices after the debounce.
  void edit(void Function(SanjeevaniForm f) change) {
    change(form);
    scheduleCalc();
    _notify();
  }

  void addMember() {
    if (form.addMember() == null) return;
    scheduleCalc();
    _notify();
  }

  void removeMember(SanjeevaniMember m) => edit((f) => f.removeMember(m));

  // ===========================================================================
  // Pricing
  // ===========================================================================

  /// `scheduleCalc`. Nothing new to price (the same inputs as on screen, or
  /// as the request on its way) sends nothing.
  void scheduleCalc() {
    final key = form.payloadKey();
    if (_timer == null &&
        ((key == _pricedKey && !_inFlight) ||
            (_inFlight && key == _inFlightKey))) {
      return;
    }
    _timer?.cancel();
    _timer = Timer(debounce, () {
      _timer = null;
      calculatePremium();
    });
    _notify();
  }

  /// `calculatePremium`
  Future<void> calculatePremium() async {
    final seq = ++_seq;
    _timer?.cancel();
    _timer = null;
    // Captured BEFORE the await: a reply for inputs since edited lands with
    // a key that no longer matches, and Save stays refused.
    final key = form.payloadKey();
    final keys = [for (final m in form.members) m.uid];
    _inFlight = true;
    _inFlightKey = key;
    _notify();
    final outcome = await _repository.price(
      CalcProduct.sanjeevani,
      jsonDecode(key) as Map<String, dynamic>,
    );
    if (_disposed || seq != _seq) return; // a newer request was sent since
    _inFlight = false;
    switch (outcome) {
      case Priced(:final result):
        _pricedKey = key;
        this.result = result;
        error = '';
        // A rider left out by the server is unticked, so the inputs
        // changed: price again (and Save waits for it).
        if (form.applyResult(result, keys)) {
          Timer.run(() {
            if (!_disposed) scheduleCalc();
          });
        }
      case Refused(:final message):
        _pricedKey = null;
        result = null;
        error = message.isEmpty ? 'This quote cannot be priced.' : message;
      case Unreachable(:final message):
        _pricedKey = null;
        result = null;
        error =
            message.isEmpty
                ? 'Network error. The estimate will update when the '
                    'connection is back.'
                : message;
    }
    _notify();
  }

  /// "Try again" after a network failure.
  void retry() {
    _timer?.cancel();
    _timer = null;
    calculatePremium();
  }

  // ===========================================================================
  // Saving
  // ===========================================================================

  /// `flash`
  void _flash(String message) {
    flashMessage = message;
    _flashTimer?.cancel();
    _flashTimer = Timer(const Duration(milliseconds: 2400), () {
      flashMessage = null;
      _notify();
    });
    _notify();
  }

  /// `handleSaveQuote`: saves only what the estimate shows, refused while a
  /// recalculation is pending or the estimate is for other inputs.
  Future<SanjeevaniSaveOutcome?> save(CustomerDetails customer) async {
    if (saving) return null;
    if (!estimateIsCurrent) {
      final message =
          _pricedKey == null && error.isNotEmpty
              ? 'Fix the quote above before saving.'
              : 'The estimate is still updating. Save once it shows the new '
                  'total.';
      _flash(message);
      return SanjeevaniSaveFailed(message);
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
        CalcProduct.sanjeevani,
        _saveAttempt.withToken(payload),
      );
      saved = true;
      return SanjeevaniSaved(quote);
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.network || e.kind == ApiErrorKind.timeout) {
        return const SanjeevaniSaveFailed(
          "Couldn't confirm the save. Try again: the retry will not save the "
          'quote twice.',
        );
      }
      if (e.kind == ApiErrorKind.validation) {
        // showError(data.message): the refusal replaces the estimate.
        error = e.message;
        result = null;
        _pricedKey = null;
      }
      return SanjeevaniSaveFailed(e.message);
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
    _flashTimer?.cancel();
    super.dispose();
  }
}
