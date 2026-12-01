import '../../../core/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../domain/dashboard_stats.dart';
import '../domain/news_item.dart';

class DashboardRepository {
  DashboardRepository({required ApiClient client}) : _client = client;

  final ApiClient _client;

  /// GET /dashboard/stats/ -> `{status, data{...}}`.
  Future<DashboardStats> fetchStats() async {
    final response = await _client.get(AppConfig.dashboardStats);
    final data = response['data'];
    if (data is! Map) {
      throw const ApiException(
        message: 'The server returned an unexpected dashboard response.',
        kind: ApiErrorKind.server,
      );
    }
    return DashboardStats.fromJson(Map<String, dynamic>.from(data));
  }

  /// GET /api/insurance-news -> `{status, data[...]}`.
  ///
  /// The feed is third-party and the Django view already swallows upstream
  /// failures into a `status != 'success'` body, so a bad payload here yields
  /// an empty list rather than an error: the news section is decoration, and
  /// must never take the dashboard down with it.
  Future<List<NewsItem>> fetchNews() async {
    final response = await _client.get(AppConfig.insuranceNews);
    if (response['status'] != 'success') return const [];

    final data = response['data'];
    if (data is! List) return const [];

    return data
        .whereType<Map>()
        .map((e) => NewsItem.fromJson(Map<String, dynamic>.from(e)))
        .whereType<NewsItem>()
        .toList(growable: false);
  }
}
