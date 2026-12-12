import '../../../core/data/paged.dart';
import '../../../core/network/api_exception.dart';
import '../data/quotes_repository.dart';
import '../domain/quote.dart';

class QuotesController extends PagedListController<QuoteRow> {
  QuotesController(this._repo);

  final QuotesRepository _repo;

  QuoteSummary summary = const QuoteSummary();
  String query = '';
  String status = '';
  String product = '';

  @override
  Future<PageResult<QuoteRow>> fetchPage(int page) =>
      _repo.list(page: page, query: query, status: status, product: product);

  @override
  Future<void> load({bool silent = false}) async {
    await Future.wait([super.load(silent: silent), _loadSummary()]);
  }

  Future<void> _loadSummary() async {
    try {
      summary = await _repo.summary();
      notifyListeners();
    } on ApiException {
      // The list shows the error.
    }
  }

  void search(String q) {
    if (q == query) return;
    query = q;
    super.load(silent: true);
  }

  void setFilters({String? status, String? product}) {
    this.status = status ?? this.status;
    this.product = product ?? this.product;
    super.load(silent: true);
  }

  bool get filtered => status.isNotEmpty || product.isNotEmpty;

  Future<void> setStatus(QuoteRow row, String newStatus) async {
    await _repo.setStatus(row.kind, row.pk, newStatus);
    replaceWhere(
      (r) => r.kind == row.kind && r.pk == row.pk,
      row.withStatus(newStatus),
    );
    await _loadSummary();
  }

  Future<QuoteDetail> detail(QuoteRow row) => _repo.detail(row.kind, row.pk);
}
