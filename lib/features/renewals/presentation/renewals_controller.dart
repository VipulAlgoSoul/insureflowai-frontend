import '../../../core/data/paged.dart';
import '../data/renewals_repository.dart';
import '../domain/renewal.dart';

class RenewalsController extends PagedListController<RenewalRow> {
  RenewalsController(this._repo);

  final RenewalsRepository _repo;

  String month = '';
  bool expired = false;
  String query = '';
  String status = '';

  Map<String, int> kpis = const {};
  List<Choice> months = const [];
  List<Choice> statusChoices = const [];
  String sourceLabel = '';
  String emptyMessage = '';

  @override
  Future<PageResult<RenewalRow>> fetchPage(int page) => _repo.list(
    page: page,
    month: month,
    expired: expired,
    query: query,
    status: status,
  );

  @override
  void onFirstPage(PageResult<RenewalRow> result) {
    final x = result.extra;
    kpis = asCounts(x['kpis']);
    months = Choice.listFrom(x['months']);
    statusChoices = Choice.listFrom(x['status_choices']);
    sourceLabel = asString(x['source_label']);
    emptyMessage = asString(x['empty_message']);
    if (!expired) month = asString(x['month']);
  }

  String get monthLabel =>
      months
          .firstWhere(
            (m) => m.value == month,
            orElse: () => const Choice('', ''),
          )
          .label;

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

  /// Saves the status and returns what the server says about it. A CRM
  /// failure still saves the Lost: it comes back as [StatusResult.crmFailed].
  Future<StatusResult> setStatus(
    RenewalRow row,
    String newStatus, {
    bool addToCrm = false,
  }) async {
    final res = await _repo.setStatus(row.id, newStatus, addToCrm: addToCrm);
    final saved = asString(res['status']);
    replaceWhere(
      (r) => r.id == row.id,
      row.withStatus(
        saved.isEmpty ? newStatus : saved,
        asString(res['status_label']),
      ),
    );
    return StatusResult(
      message: asString(res['message']),
      crmAdded: res['crm_added'] == true,
      crmFailed: res['crm_failed'] == true,
    );
  }
}

class StatusResult {
  const StatusResult({
    required this.message,
    required this.crmAdded,
    required this.crmFailed,
  });

  final String message;
  final bool crmAdded;
  final bool crmFailed;
}
