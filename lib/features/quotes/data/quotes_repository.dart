import '../../../core/config/app_config.dart';
import '../../../core/data/paged.dart';
import '../../../core/network/api_client.dart';
import '../domain/quote.dart';

/// `api/v1/quotes/`: the agent's saved quotes, as the web My Quotes page.
class QuotesRepository {
  QuotesRepository({required ApiClient client}) : _client = client;

  final ApiClient _client;

  Future<QuoteSummary> summary() async =>
      QuoteSummary.fromJson(await _client.get(AppConfig.quotesSummary));

  Future<PageResult<QuoteRow>> list({
    int page = 1,
    String query = '',
    String status = '',
    String product = '',
  }) async {
    final json = await _client.get(
      AppConfig.quotesList,
      query: {
        'page': page,
        if (query.isNotEmpty) 'q': query,
        if (status.isNotEmpty) 'status': status,
        if (product.isNotEmpty) 'product': product,
      },
    );
    return PageResult.fromJson(json, QuoteRow.fromJson);
  }

  Future<QuoteDetail> detail(String kind, int pk) async =>
      QuoteDetail(await _client.get(AppConfig.quoteDetail(kind, pk)));

  Future<void> setStatus(String kind, int pk, String status) =>
      _client.post(AppConfig.quoteStatus(kind, pk), body: {'status': status});
}
