import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../core/network/api_exception.dart';
import '../../data/calc_product.dart';
import '../../data/calculator_repository.dart';
import '../../data/save_attempt.dart';
import '../../presentation/widgets/customer_save_section.dart';
import '../domain/cancer_guard_form.dart';

sealed class CancerGuardSaveOutcome {
  const CancerGuardSaveOutcome();
}

class CancerGuardSaved extends CancerGuardSaveOutcome {
  const CancerGuardSaved(this.quote);
  final SavedQuote quote;
}

class CancerGuardSaveFailed extends CancerGuardSaveOutcome {
  const CancerGuardSaveFailed(this.message);
  final String message;
}

/// Drives the Cancer Guard screen: owns the [CancerGuardForm], prices it on
/// the server as it changes (`scheduleEstimate` / `calculatePremium`), and
/// saves it (`handleSaveQuote`).
///
/// Nothing is sent without a date of birth and a sum insured, the two things
/// the page checks itself; the premium bar says which is missing instead.
class CancerGuardController extends ChangeNotifier {
  CancerGuardController({
    required CalculatorRepository repository,
    CancerGuardForm? form,
  }) : _repository = repository,
       form = form ?? CancerGuardForm() {
    _schedule(0);
  }

  final CalculatorRepository _repository;
  final CancerGuardForm form;

  /// The last priced result, or null (`resultPanel` hidden).
  Map<String, dynamic>? result;

  /// Something to fill in first (one of the page's two checks).
  String message = '';

  /// The server refused, or could not be reached.
  String error = '';

  /// The riders the server unticked on the last answer, and why.
  String ridersNote = '';

  bool pending = false;
  bool saving = false;

  Timer? _timer;
  int _seq = 0;
  bool _disposed = false;
  final _saveAttempt = SaveAttempt();

  /// Applies a change, then `scheduleEstimate`: re-sync the sums insured and
  /// re-price after [delayMs].
  void edit(void Function(CancerGuardForm f) change, {int delayMs = 250}) {
    change(form);
    form.syncSumInsured();
    _schedule(delayMs);
    _notify();
  }

  /// A rider box's `change`: priced straight away, as the page does.
  void setRider(String code, bool on) =>
      edit((f) => f.setRider(code, on), delayMs: 0);

  void _schedule(int delayMs) {
    _timer?.cancel();
    _timer = Timer(Duration(milliseconds: delayMs), calculate);
  }

  /// `clearResult`: the rider ticks are kept and come back with the next
  /// answer.
  void _clearResult() {
    result = null;
    ridersNote = '';
  }

  /// `calculatePremium`
  Future<void> calculate() async {
    final seq = ++_seq;
    _timer?.cancel();
    form.syncSumInsured();
    final blocking = form.blockingMessage;
    if (blocking != null) {
      _clearResult();
      pending = false;
      error = '';
      message = blocking;
      _notify();
      return;
    }

    pending = true;
    _notify();
    final outcome = await _repository.price(
      CalcProduct.cancerGuard,
      form.buildPayload(),
    );
    if (_disposed || seq != _seq) return; // a newer request has been sent
    pending = false;
    message = '';
    switch (outcome) {
      case Priced(:final result):
        form.takeRidersFrom(result);
        ridersNote = CancerGuardForm.removedNotice(result);
        error = '';
        this.result = result;
      case Refused(:final message):
        _clearResult();
        error = message.isEmpty ? 'This quote could not be priced.' : message;
      case Unreachable(:final message):
        _clearResult();
        error = message;
    }
    _notify();
  }

  /// `handleSaveQuote`: the quote as the form stands, the customer, and a
  /// save token.
  Future<CancerGuardSaveOutcome?> save(CustomerDetails customer) async {
    if (saving) return null;
    if (result == null) {
      return const CancerGuardSaveFailed(
        'Calculate the premium before saving.',
      );
    }
    final payload = {...form.buildPayload(), ...customer.toPayload()};
    saving = true;
    _notify();
    var saved = false;
    try {
      final quote = await _repository.save(
        CalcProduct.cancerGuard,
        _saveAttempt.withToken(payload),
      );
      saved = true;
      return CancerGuardSaved(quote);
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.network || e.kind == ApiErrorKind.timeout) {
        return const CancerGuardSaveFailed(
          "Couldn't confirm the save. Try again: the retry will not save the "
          'quote twice.',
        );
      }
      return CancerGuardSaveFailed(e.message);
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
