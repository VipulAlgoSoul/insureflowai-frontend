import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../../core/network/api_exception.dart';
import '../../data/calc_product.dart';
import '../../data/calculator_repository.dart';
import '../../data/save_attempt.dart';
import '../../presentation/widgets/customer_save_section.dart';
import '../domain/ashakiran_form.dart';
import '../domain/ashakiran_result.dart';

sealed class AshakiranSaveOutcome {
  const AshakiranSaveOutcome();
}

class AshakiranSaved extends AshakiranSaveOutcome {
  const AshakiranSaved(this.quote);
  final SavedQuote quote;
}

class AshakiranSaveFailed extends AshakiranSaveOutcome {
  const AshakiranSaveFailed(this.message);
  final String message;
}

/// Drives the Asha Kiran screen: owns the [AshakiranForm], prices it on the
/// server as it changes (`scheduleCalc` / `calculatePremium`), keeps the
/// server's rider menus per member, and saves exactly what was priced.
class AshakiranController extends ChangeNotifier {
  AshakiranController({
    required CalculatorRepository repository,
    AshakiranForm? form,
    this.debounce = const Duration(milliseconds: 400),
  }) : _repository = repository,
       form = form ?? AshakiranForm() {
    // The page prices once on load.
    scheduleCalc();
  }

  final CalculatorRepository _repository;
  final AshakiranForm form;

  /// `DEBOUNCE_MS`
  final Duration debounce;

  /// The estimate on screen, and the member uids it was priced for, in the
  /// server's `members` order.
  Map<String, dynamic>? result;
  List<String> resultUids = const [];

  /// `premCalcNotice`: why there is no estimate (a refusal, the proposer's
  /// missing age, a network failure, a refused save).
  String error = '';

  /// `estimateStatus`: a short message flashed after Save.
  String? flash;

  /// The server's rider menu per member uid (`rider_options`), kept across
  /// refusals as the page keeps its lists.
  final Map<String, List<Map>> riderOptions = {};

  /// `riderNote` per member uid: riders the server took off.
  final Map<String, String> riderNotes = {};

  /// `cataractNote` / `cataractAmount`.
  String cataractNote = '';
  String? cataractAmount;

  /// Which member is priced from the primary table (the server's answer).
  String? primaryUid;

  bool saving = false;

  Timer? _timer;
  Timer? _flashTimer;
  int _seq = 0;
  String? _pricedKey;
  bool _inFlight = false;
  String? _inFlightKey;
  bool _disposed = false;
  final _saveAttempt = SaveAttempt();

  /// "Updating…": a recalculation waits or is on its way.
  bool get pending => _timer != null || _inFlight;

  /// `estimateIsCurrent`: Save only what the panel shows.
  bool get estimateIsCurrent =>
      _timer == null &&
      !_inFlight &&
      _pricedKey != null &&
      _pricedKey == form.payloadKey();

  // ===========================================================================
  // Editing
  // ===========================================================================

  /// Applies a change, then `scheduleCalc`.
  void edit(void Function(AshakiranForm f) change) {
    change(form);
    scheduleCalc();
    _notify();
  }

  /// `addMember` (the button).
  void addMember() => edit((f) => f.addMember());

  /// `removeMember`
  void removeMember(AshakiranMember m) {
    riderOptions.remove(m.uid);
    riderNotes.remove(m.uid);
    edit((f) => f.removeMember(m));
  }

  /// A rider check box: the member's note is cleared (`clearNote`).
  void setRider(AshakiranMember m, String code, bool on) {
    riderNotes.remove(m.uid);
    edit((_) => on ? m.riders.add(code) : m.riders.remove(code));
  }

  /// The cataract select: its note is cleared.
  void setCataract(String value) {
    cataractNote = '';
    edit((f) => f.cataractCover = value);
  }

  // ===========================================================================
  // Pricing
  // ===========================================================================

  /// `scheduleCalc`
  void scheduleCalc() {
    // Nothing new to price: leave the estimate (and Save) as they are.
    final key = form.payloadKey();
    if (_timer == null &&
        ((key == _pricedKey && !_inFlight) ||
            (_inFlight && key == _inFlightKey))) {
      return;
    }
    _timer?.cancel();
    _timer = null;
    final problem = form.blockingProblem;
    if (problem != null) {
      _seq++; // anything in flight is now stale
      _inFlight = false;
      _pricedKey = null;
      _showError(problem);
      _notify();
      return;
    }
    _timer = Timer(debounce, () {
      _timer = null;
      calculatePremium();
    });
    _notify();
  }

  /// `showError`
  void _showError(String message) {
    error = message;
    result = null;
    resultUids = const [];
  }

  /// `calculatePremium`
  Future<void> calculatePremium() async {
    _timer?.cancel();
    _timer = null;
    final seq = ++_seq;
    // Captured before the await: a reply for inputs since edited lands with
    // a key that no longer matches, and Save stays refused.
    final key = form.payloadKey();
    final payload = form.buildPayload();
    final uids = [for (final m in form.sentMembers) m.uid];
    _inFlight = true;
    _inFlightKey = key;
    _notify();
    final outcome = await _repository.price(CalcProduct.ashakiran, payload);
    if (_disposed || seq != _seq) return; // a newer request was sent since
    _inFlight = false;
    switch (outcome) {
      case Priced(:final result):
        _pricedKey = key;
        this.result = result;
        resultUids = uids;
        error = '';
        _applyServerAges(result);
        // A rider left out by the server is unticked here, so the inputs
        // changed: price again (and Save waits for it).
        final ridersGone = _renderRiders(result);
        final cataractGone = _renderCataract(result);
        if (ridersGone || cataractGone) scheduleCalc();
      case Refused(:final message):
        _pricedKey = null;
        _showError(
          message.isEmpty ? AshakiranConfig.noGirlChildMessage : message,
        );
      case Unreachable(:final message):
        _pricedKey = null;
        _showError(message);
    }
    _notify();
  }

  List<Map> _members(Map<String, dynamic> r) => [
    for (final m in (r['members'] as List? ?? const []))
      if (m is Map) m,
  ];

  AshakiranMember? _byUid(String uid) =>
      form.members.where((m) => m.uid == uid).firstOrNull;

  /// `applyServerAges`: where a member has a date of birth, the Age box
  /// shows the server's age, the one that prices.
  void _applyServerAges(Map<String, dynamic> r) {
    final priced = _members(r);
    for (var i = 0; i < resultUids.length && i < priced.length; i++) {
      final m = _byUid(resultUids[i]);
      if (m != null && m.dob.isNotEmpty && priced[i]['age'] != null) {
        m.age = '${priced[i]['age']}';
      }
    }
  }

  /// `renderRiders`. Returns true when the server left out a chosen rider.
  bool _renderRiders(Map<String, dynamic> r) {
    var removedAny = false;
    final priced = _members(r);
    final index = (r['primary_member_index'] as num?)?.toInt();
    primaryUid =
        index != null && index >= 0 && index < resultUids.length
            ? resultUids[index]
            : null;
    // Members the server did not price have no rider list.
    riderOptions.removeWhere((uid, _) => !resultUids.contains(uid));
    for (var i = 0; i < resultUids.length && i < priced.length; i++) {
      final m = _byUid(resultUids[i]);
      if (m == null) continue;
      final removed = (priced[i]['riders_removed'] as List?) ?? const [];
      if (removed.isNotEmpty) {
        removedAny = true;
        for (final g in removed) {
          if (g is Map) m.riders.remove(g['code']);
        }
        riderNotes[m.uid] = removedText(removed);
      }
      riderOptions[m.uid] = [
        for (final o in (priced[i]['rider_options'] as List? ?? const []))
          if (o is Map) o,
      ];
    }
    return removedAny;
  }

  /// `renderCataract`. Returns true when the server left the cover out.
  bool _renderCataract(Map<String, dynamic> r) {
    final gone = cataractRemoved(r);
    if (gone.isNotEmpty) {
      form.cataractCover = 'no';
      cataractNote = removedText(gone, label: 'Cataract cover');
    }
    cataractAmount = cataractAmountText(r);
    return gone.isNotEmpty;
  }

  /// Whether [m] shows its riders box: it was priced, and has options or a
  /// note.
  bool showsRiders(AshakiranMember m) =>
      resultUids.contains(m.uid) &&
      ((riderOptions[m.uid]?.isNotEmpty ?? false) ||
          riderNotes.containsKey(m.uid));

  // ===========================================================================
  // Saving
  // ===========================================================================

  /// `flash`
  void _flash(String message) {
    flash = message;
    _flashTimer?.cancel();
    _flashTimer = Timer(const Duration(milliseconds: 2400), () {
      flash = null;
      _notify();
    });
    _notify();
  }

  /// `handleSaveQuote`: saves the inputs the estimate was priced for, with a
  /// save token so a retry never saves twice.
  Future<AshakiranSaveOutcome?> save(CustomerDetails customer) async {
    if (saving) return null;
    if (!estimateIsCurrent) {
      final message =
          _pricedKey == null && error.isNotEmpty
              ? 'Fix the quote above before saving.'
              : 'The estimate is still updating. Save once it shows the new '
                  'total.';
      _flash(message);
      return AshakiranSaveFailed(message);
    }
    final payload = {
      ...(jsonDecode(_pricedKey!) as Map<String, dynamic>),
      ...customer.toPayload(),
    };
    saving = true;
    _notify();
    var saved = false;
    try {
      final quote = await _repository.save(
        CalcProduct.ashakiran,
        _saveAttempt.withToken(payload),
      );
      saved = true;
      _flash(quote.message);
      return AshakiranSaved(quote);
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.network || e.kind == ApiErrorKind.timeout) {
        const message = 'Network error. Please try again.';
        _flash(message);
        return const AshakiranSaveFailed(message);
      }
      if (e.kind == ApiErrorKind.validation) {
        _pricedKey = null;
        _showError(e.message);
      }
      return AshakiranSaveFailed(e.message);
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
