import '../../../core/config/app_config.dart';
import '../../../core/data/paged.dart';
import '../../../core/network/api_client.dart';
import '../domain/inspection.dart';

/// `api/v1/insuresnap/`: inspections the user may see (the web's rule).
class InsuresnapRepository {
  InsuresnapRepository({required ApiClient client}) : _client = client;

  final ApiClient _client;

  Future<PageResult<Inspection>> list({
    int page = 1,
    String status = '',
  }) async {
    final json = await _client.get(
      AppConfig.inspections,
      query: {'page': page, if (status.isNotEmpty) 'status': status},
    );
    return PageResult.fromJson(json, Inspection.fromJson);
  }

  Future<Inspection> create({
    required String customerName,
    required String customerMobile,
    required String registrationNumber,
    required String customerEmail,
    required String vehicleType,
  }) async => Inspection.fromJson(
    await _client.post(
      AppConfig.inspections,
      body: {
        'customer_name': customerName,
        'customer_mobile': customerMobile,
        'registration_number': registrationNumber,
        'customer_email': customerEmail,
        'vehicle_type': vehicleType,
      },
    ),
  );

  Future<Inspection> detail(int id) async =>
      Inspection.fromJson(await _client.get(AppConfig.inspection(id)));

  /// Marks the link sent and returns the WhatsApp link to open.
  Future<String> send(int id) async => asString(
    (await _client.post(AppConfig.inspectionSend(id)))['whatsapp_link'],
  );

  Future<String> regenerate(int id) async => asString(
    (await _client.post(AppConfig.inspectionRegenerate(id)))['message'],
  );

  Future<void> cancel(int id) => _client.post(AppConfig.inspectionCancel(id));

  /// For loading the access-controlled photos.
  Future<Map<String, String>> photoHeaders() => _client.authHeaders();
}
