import 'dart:typed_data';

import '../../../core/data/paged.dart';
import '../../../core/network/api_exception.dart';
import '../data/renewal_register.dart';
import '../data/renewal_store.dart';
import '../domain/register_parser.dart';
import '../domain/renewal.dart';

/// Reads an agent's register file; swapped out in tests.
typedef RegisterParser =
    Future<ParsedRegister> Function(
      Uint8List bytes, {
      required String agentCode,
      required DateTime today,
    });

/// The agent's renewal register, read from this phone (never the server):
/// month tabs with Expired, the Total tracked figures, search and status
/// filter, status changes and notes, and importing a month's Excel report.
class RenewalsController extends PagedListController<RenewalRow> {
  RenewalsController({
    required Future<RenewalStore> Function() openStore,
    required this.agentCode,
    DateTime Function()? clock,
    RegisterParser? parse,
  }) : _openStore = openStore,
       _clock = clock ?? DateTime.now,
       _parse = parse ?? parseRegisterFile;

  final Future<RenewalStore> Function() _openStore;
  final String agentCode;
  final DateTime Function() _clock;
  final RegisterParser _parse;

  RenewalStore? _store;
  bool _gone = false;

  @override
  void dispose() {
    _gone = true;
    super.dispose();
  }

  @override
  void notifyListeners() {
    // An import can finish after the screen has closed.
    if (!_gone) super.notifyListeners();
  }

  /// The selected register month (`2026-12`); '' until the first load.
  String month = '';
  bool expired = false;
  String query = '';
  String status = '';

  Map<String, int> kpis = const {};
  List<Choice> months = const [];
  final List<Choice> statusChoices = renewalStatuses;
  Map<String, RegisterInfo> registers = const {};
  String emptyMessage = '';
  bool importing = false;

  DateTime get today => dateOnly(_clock());

  Future<RenewalStore> _ready() async {
    final store = _store ??= await _openStore();
    // A month that has ended is deleted from the phone.
    store.pruneBefore(monthKey(activeRegisterMonths(today).first));
    return store;
  }

  @override
  Future<PageResult<RenewalRow>> fetchPage(int page) async {
    final RenewalStore store;
    try {
      store = await _ready();
    } on RegisterUnavailable catch (e) {
      throw ApiException(message: e.message, kind: ApiErrorKind.unknown);
    } catch (_) {
      throw const ApiException(
        message: 'Your renewal register could not be opened on this phone.',
        kind: ApiErrorKind.unknown,
      );
    }
    final now = today;
    final active = activeRegisterMonths(now);
    months = [for (final m in active) Choice(monthKey(m), monthLabel(m))];
    if (!months.any((m) => m.value == month)) month = months.first.value;
    final current = months.first.value;
    registers = store.registers();
    kpis = renewalKpis(store.month(current), now);

    // Expired lists this month's register, as on the web.
    final shown = expired ? current : month;
    final rows = selectRenewals(
      store.month(shown),
      today: now,
      expired: expired,
      query: query,
      status: status,
    );
    emptyMessage = _emptyMessage(shown);
    return PageResult(items: rows, count: rows.length, hasNext: false);
  }

  String _emptyMessage(String shown) {
    if (expired) return 'No expired renewals this month.';
    if (query.isNotEmpty || status.isNotEmpty) return 'No matching renewals.';
    if (!registers.containsKey(shown)) {
      return 'No register imported for ${_label(shown)}. '
          'Import the New India expiry report for that month.';
    }
    return 'No renewals to show for this month.';
  }

  String _label(String key) =>
      months
          .firstWhere((m) => m.value == key, orElse: () => Choice(key, key))
          .label;

  /// "Imported 11 Dec · 24 policies" for the month on screen, or ''.
  String get sourceLabel {
    final info = registers[expired ? months.firstOrNull?.value : month];
    if (info == null) return '';
    final at = info.importedAt.toLocal();
    final n = info.rowCount;
    return 'Imported ${formatDay(at).substring(0, 6)} · $n ${n == 1 ? 'policy' : 'policies'}';
  }

  void pickMonth(String m) {
    expired = false;
    month = m;
    load(silent: true);
  }

  void pickExpired() {
    expired = true;
    load(silent: true);
  }

  void search(String q) {
    if (q == query) return;
    query = q;
    load(silent: true);
  }

  void filterStatus(String s) {
    status = s;
    load(silent: true);
  }

  /// Reads, checks and stores one month's report, then shows that month.
  /// Throws [RegisterRejected], [XlsxReadError] or [RegisterUnavailable]
  /// with the message to show; nothing is changed then.
  Future<ImportSummary> importRegister(String fileName, Uint8List bytes) async {
    importing = true;
    notifyListeners();
    try {
      final parsed = await _parse(bytes, agentCode: agentCode, today: today);
      final store = await _ready();
      final summary = store.replaceMonth(
        parsed,
        fileName: fileName,
        now: _clock(),
      );
      expired = false;
      month = monthKey(parsed.month);
      query = '';
      status = '';
      await load(silent: true);
      return summary;
    } finally {
      importing = false;
      notifyListeners();
    }
  }

  /// Any status may be chosen (`status_workflow.change_status`). Returns
  /// the line to show.
  String setStatus(RenewalRow row, String newStatus) {
    final saved = _store?.setStatus(row.id, newStatus, now: _clock());
    if (saved == null) return 'That renewal is no longer on this phone.';
    _replace(saved);
    return '${saved.displayName} marked as ${saved.statusLabel}.';
  }

  /// The customer was messaged on WhatsApp from the app: Draft moves to
  /// Contacted; later statuses stay.
  RenewalRow? markContacted(RenewalRow row) {
    final saved = _store?.markContacted(row.id, now: _clock());
    if (saved != null && saved.status != row.status) _replace(saved);
    return saved;
  }

  RenewalRow? saveNotes(RenewalRow row, String notes) {
    final saved = _store?.setNotes(row.id, notes, now: _clock());
    if (saved != null) replaceWhere((r) => r.id == saved.id, saved);
    return saved;
  }

  /// Deletes every register from this phone.
  Future<void> deleteAll() async {
    (await _ready()).clear();
    await load(silent: true);
  }

  void _replace(RenewalRow saved) {
    // A row that no longer matches the status filter leaves the list; the
    // figures follow the change.
    if (status.isNotEmpty && saved.status != status) {
      removeWhere((r) => r.id == saved.id);
    } else {
      replaceWhere((r) => r.id == saved.id, saved);
    }
    final current = months.firstOrNull?.value;
    if (current != null && _store != null) {
      kpis = renewalKpis(_store!.month(current), today);
      notifyListeners();
    }
  }
}
