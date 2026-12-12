import '../../../core/config/app_config.dart';
import '../../../core/data/paged.dart';
import '../../../core/network/api_client.dart';
import '../domain/crm_lead.dart';

/// `api/v1/crm/`: the agent's own contacts (private to them; admin sees all).
class CrmRepository {
  CrmRepository({required ApiClient client}) : _client = client;

  final ApiClient _client;

  Future<CrmSummary> summary() async =>
      CrmSummary.fromJson(await _client.get(AppConfig.crm));

  Future<PageResult<CrmLead>> leads({
    int page = 1,
    String query = '',
    String status = '',
  }) async {
    final json = await _client.get(
      AppConfig.crmLeads,
      query: {
        'page': page,
        if (query.isNotEmpty) 'q': query,
        if (status.isNotEmpty) 'status': status,
      },
    );
    return PageResult.fromJson(json, CrmLead.fromJson);
  }

  Future<CrmLead> lead(int id) async =>
      CrmLead.fromJson(await _client.get(AppConfig.crmLead(id)));

  /// The web "Add Lead" form. Name and phone are required; a new lead always
  /// starts as New, whatever is sent.
  Future<CrmLead> create(Map<String, dynamic> fields) async =>
      CrmLead.fromJson(await _client.post(AppConfig.crmLeads, body: fields));

  Future<void> setStatus(int id, String status) =>
      _client.post(AppConfig.crmLeadStatus(id), body: {'status': status});

  Future<void> delete(int id) => _client.delete(AppConfig.crmLead(id));
}
