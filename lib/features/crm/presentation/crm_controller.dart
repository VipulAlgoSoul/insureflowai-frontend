import '../../../core/data/paged.dart';
import '../../../core/network/api_exception.dart';
import '../data/crm_repository.dart';
import '../domain/crm_lead.dart';

/// The CRM page: its figures and the contact ledger with search and status.
class CrmController extends PagedListController<CrmLead> {
  CrmController(this._repo);

  final CrmRepository _repo;

  CrmSummary summary = const CrmSummary();
  String query = '';
  String status = '';

  @override
  Future<PageResult<CrmLead>> fetchPage(int page) =>
      _repo.leads(page: page, query: query, status: status);

  /// Figures and the first page together; a figures failure does not hide
  /// the list (it keeps the last figures).
  @override
  Future<void> load({bool silent = false}) async {
    await Future.wait([super.load(silent: silent), _loadSummary()]);
  }

  Future<void> _loadSummary() async {
    try {
      summary = await _repo.summary();
      notifyListeners();
    } on ApiException {
      // The ledger reports the error; the figures just stay as they were.
    }
  }

  void search(String q) {
    if (q == query) return;
    query = q;
    super.load(silent: true);
  }

  void filterStatus(String s) {
    if (s == status) return;
    status = s;
    super.load(silent: true);
  }

  Future<CrmLead> add(Map<String, dynamic> fields) async {
    final lead = await _repo.create(fields);
    await load(silent: true);
    return lead;
  }

  Future<void> setStatus(CrmLead lead, String newStatus) async {
    await _repo.setStatus(lead.id, newStatus);
    await load(silent: true);
  }

  Future<void> delete(CrmLead lead) async {
    await _repo.delete(lead.id);
    removeWhere((l) => l.id == lead.id);
    await _loadSummary();
  }

  Future<CrmLead> detail(int id) => _repo.lead(id);
}
