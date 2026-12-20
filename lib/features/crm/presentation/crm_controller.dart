import '../../../core/data/paged.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/storage/encrypted_db.dart';
import '../data/crm_store.dart';
import '../domain/crm_lead.dart';

/// The fields the form gave were refused; nothing was saved.
class CrmFormRejected implements Exception {
  const CrmFormRejected(this.fieldErrors);
  final Map<String, String> fieldErrors;
}

/// The CRM page, read from this phone (never the server): its figures and
/// the contact ledger with search and status filter.
class CrmController extends PagedListController<CrmLead> {
  CrmController({
    required Future<CrmStore> Function() openStore,
    DateTime Function()? clock,
  }) : _openStore = openStore,
       _clock = clock ?? DateTime.now;

  final Future<CrmStore> Function() _openStore;
  final DateTime Function() _clock;

  CrmStore? _store;
  bool _gone = false;

  CrmSummary summary = const CrmSummary();
  String query = '';
  String status = '';

  @override
  void dispose() {
    _gone = true;
    super.dispose();
  }

  @override
  void notifyListeners() {
    if (!_gone) super.notifyListeners();
  }

  Future<CrmStore> _ready() async {
    if (_store != null) return _store!;
    try {
      return _store = await _openStore();
    } on EncryptedStorageUnavailable catch (e) {
      throw ApiException(message: e.message, kind: ApiErrorKind.unknown);
    } catch (_) {
      throw const ApiException(
        message: 'Your CRM could not be opened on this phone.',
        kind: ApiErrorKind.unknown,
      );
    }
  }

  @override
  Future<PageResult<CrmLead>> fetchPage(int page) async {
    final store = await _ready();
    final all = store.all();
    summary = CrmSummary.of(all, _clock());
    final shown = [
      for (final l in all)
        if (l.matches(query) && (status.isEmpty || l.status == status)) l,
    ];
    return PageResult(items: shown, count: shown.length, hasNext: false);
  }

  void search(String q) {
    if (q == query) return;
    query = q;
    load(silent: true);
  }

  void filterStatus(String s) {
    if (s == status) return;
    status = s;
    load(silent: true);
  }

  /// Throws [CrmFormRejected] when a field is wrong.
  Future<CrmLead> add(CrmLeadFields fields) async {
    final errors = fields.validate();
    if (errors.isNotEmpty) throw CrmFormRejected(errors);
    final lead = (await _ready()).add(fields, now: _clock());
    await load(silent: true);
    return lead;
  }

  /// Throws [CrmFormRejected] when a field is wrong; null when the contact
  /// is no longer on this phone.
  Future<CrmLead?> edit(CrmLead lead, CrmLeadFields fields) async {
    final errors = fields.validate();
    if (errors.isNotEmpty) throw CrmFormRejected(errors);
    final saved = (await _ready()).update(lead.id, fields, now: _clock());
    await load(silent: true);
    return saved;
  }

  Future<CrmLead?> setStatus(CrmLead lead, String newStatus) async {
    final saved = (await _ready()).setStatus(lead.id, newStatus, now: _clock());
    await load(silent: true);
    return saved;
  }

  Future<void> delete(CrmLead lead) async {
    (await _ready()).delete(lead.id);
    await load(silent: true);
  }

  /// Deletes every contact from this phone.
  Future<void> deleteAll() async {
    (await _ready()).clear();
    await load(silent: true);
  }

  /// The contact with its history, or null when it is gone.
  Future<CrmLead?> detail(int id) async => (await _ready()).byId(id);
}
