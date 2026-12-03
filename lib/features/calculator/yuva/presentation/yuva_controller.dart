import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../core/format/money.dart';
import '../../../../core/network/api_exception.dart';
import '../../data/calc_product.dart';
import '../../data/calculator_repository.dart';
import '../../data/save_attempt.dart';
import '../../presentation/widgets/customer_save_section.dart';
import '../domain/yuva_form.dart';

sealed class YuvaSaveOutcome {
  const YuvaSaveOutcome();
}

class YuvaSaved extends YuvaSaveOutcome {
  const YuvaSaved(this.quote);
  final SavedQuote quote;
}

class YuvaSaveFailed extends YuvaSaveOutcome {
  const YuvaSaveFailed(this.message);
  final String message;
}

/// Drives the Yuva Bharat screen: owns the [YuvaForm], prices it on the
/// server as it changes, and saves it.
///
/// Like the web page (`calculateYuvaPremium`), nothing is sent while a member
/// has a problem the page can see for itself; the ledger shows one line
/// saying what to fix instead.
class YuvaController extends ChangeNotifier {
  YuvaController({required CalculatorRepository repository, YuvaForm? form})
    : _repository = repository,
      form = form ?? YuvaForm() {
    // The page prices once on load, which turns the empty ledger into
    // "Enter the proposer's age to see the premium."
    _schedule(0);
  }

  final CalculatorRepository _repository;
  final YuvaForm form;

  /// The last price, and the member uids it was priced for, in order, so a
  /// rider price can be found for a card (`lastResultKeys`).
  Map<String, dynamic>? result;
  List<String> resultKeys = const [];

  /// Why there is no premium: something to fill in or fix.
  String message = '';

  /// The server refused, or could not be reached.
  String error = '';

  bool pending = false;
  bool saving = false;

  /// Member uids whose cards are folded to their one-line summary.
  final Set<String> collapsed = {};

  /// "✓ Spouse added", shown briefly.
  String? toast;

  Timer? _timer;
  Timer? _toastTimer;
  int _seq = 0;
  bool _disposed = false;
  final _saveAttempt = SaveAttempt();

  // ===========================================================================
  // Editing
  // ===========================================================================

  /// Applies a change and re-prices after [delayMs] (`scheduleRecalc`).
  void edit(void Function(YuvaForm f) change, {int delayMs = 250}) {
    change(form);
    form.pruneAllRiders();
    _unfoldProblems();
    _schedule(delayMs);
    _notify();
  }

  void setCoverType(String value) =>
      edit((f) => f.setCoverType(value), delayMs: 200);

  void setPlan(String value) {
    YuvaMember? added;
    edit((f) => added = f.setPlan(value), delayMs: 200);
    if (added != null) _added(added!, platinum: true);
  }

  /// `addMember`: finished cards fold away so the new one is in view.
  void addMember(YuvaRole role) {
    final unfinished = {
      for (final m in form.members)
        if (!form.memberCheck(m).ok) m.uid,
    };
    final member = form.addMember(role);
    if (member == null) return;
    for (final m in form.members) {
      if (m != member && !unfinished.contains(m.uid)) collapsed.add(m.uid);
    }
    _added(member);
    _schedule(250);
    _notify();
  }

  void removeMember(YuvaMember m) {
    collapsed.remove(m.uid);
    edit((f) => f.removeMember(m));
  }

  void _added(YuvaMember m, {bool platinum = false}) {
    final name = form.memberName(m);
    toast = platinum ? '✓ $name added for Platinum' : '✓ $name added';
    _toastTimer?.cancel();
    _toastTimer = Timer(const Duration(seconds: 4), () {
      toast = null;
      _notify();
    });
  }

  /// "Done" on a card: fold it, unless it still has a problem.
  bool finishMember(YuvaMember m) {
    if (!form.memberCheck(m).ok) return false;
    collapsed.add(m.uid);
    _notify();
    return true;
  }

  void expandMember(YuvaMember m) {
    collapsed.remove(m.uid);
    _notify();
  }

  /// A folded card with a problem opens again (`refreshCard`).
  void _unfoldProblems() {
    collapsed.removeWhere((uid) {
      final m = form.members.where((x) => x.uid == uid).firstOrNull;
      return m == null || !form.memberCheck(m).ok;
    });
  }

  // ===========================================================================
  // Pricing
  // ===========================================================================

  void _schedule(int delayMs) {
    _timer?.cancel();
    _timer = Timer(Duration(milliseconds: delayMs), calculate);
  }

  Future<void> calculate() async {
    final seq = ++_seq;
    _timer?.cancel();
    final problems = form.inputProblems();
    if (problems.isNotEmpty) {
      _unfoldProblems();
      result = null;
      resultKeys = const [];
      error = '';
      pending = false;
      message = form.blockingMessage(problems);
      _notify();
      return;
    }

    final keys = [for (final m in form.members) m.uid];
    pending = true;
    _notify();
    final outcome = await _repository.price(
      CalcProduct.yuva,
      form.buildPayload(),
    );
    if (_disposed || seq != _seq) return; // a newer request has been sent
    pending = false;
    switch (outcome) {
      case Priced(:final result):
        this.result = result;
        resultKeys = keys;
        message = '';
        error = '';
      case Refused(:final message):
        result = null;
        resultKeys = const [];
        this.message = '';
        error = message;
      case Unreachable(:final message):
        result = null;
        resultKeys = const [];
        this.message = '';
        error = message;
    }
    _notify();
  }

  /// A rider's charge for [m] across the term (`riderPrice`), or ''.
  String riderPrice(YuvaMember m, String code) {
    final r = result;
    if (r == null || !m.riders.contains(code)) return '';
    final index = resultKeys.indexOf(m.uid);
    final priced = r['breakdown']?['members'];
    if (index < 0 || priced is! List || index >= priced.length) return '';
    final lines = (priced[index]['lines'] as List?) ?? const [];
    num total = 0;
    var found = false;
    for (final line in lines) {
      if (line is Map && line['code'] == code) {
        total += (line['amount'] as num) * (line['times'] as num);
        found = true;
      }
    }
    return found ? formatRupees(total, decimals: 0) : '';
  }

  // ===========================================================================
  // Saving
  // ===========================================================================

  Future<YuvaSaveOutcome?> save(CustomerDetails customer) async {
    if (saving) return null;
    final problems = form.inputProblems();
    if (problems.isNotEmpty) {
      _unfoldProblems();
      _notify();
      return YuvaSaveFailed(
        'Correct the highlighted details before saving: '
        '${problems.join(', ')}.',
      );
    }
    final payload = {...form.buildPayload(), ...customer.toPayload()};
    saving = true;
    _notify();
    var saved = false;
    try {
      final quote = await _repository.save(
        CalcProduct.yuva,
        _saveAttempt.withToken(payload),
      );
      saved = true;
      return YuvaSaved(quote);
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.network || e.kind == ApiErrorKind.timeout) {
        return const YuvaSaveFailed(
          "Couldn't confirm the save. Try again: the retry will not save the "
          'quote twice.',
        );
      }
      if (e.kind == ApiErrorKind.validation) {
        error = e.message;
        result = null;
      }
      return YuvaSaveFailed(e.message);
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
    _toastTimer?.cancel();
    super.dispose();
  }
}
