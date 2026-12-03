import '../../../core/config/app_config.dart';
import '../../../core/data/paged.dart';
import '../../../core/network/api_client.dart';
import '../domain/renewal.dart';

/// `api/v1/renewals/`: an agent's own renewal register, month by month.
class RenewalsRepository {
  RenewalsRepository({required ApiClient client}) : _client = client;

  final ApiClient _client;

  Future<PageResult<RenewalRow>> list({
    int page = 1,
    String month = '',
    bool expired = false,
    String query = '',
    String status = '',
  }) async {
    final json = await _client.get(
      AppConfig.renewals,
      query: {
        'page': page,
        if (month.isNotEmpty) 'month': month,
        if (expired) 'view': 'expired',
        if (query.isNotEmpty) 'q': query,
        if (status.isNotEmpty) 'status': status,
      },
    );
    return PageResult.fromJson(json, RenewalRow.fromJson);
  }

  Future<Map<String, dynamic>> setStatus(int id, String status) =>
      _client.post(AppConfig.renewalStatus(id), body: {'status': status});
}
