import '../../../core/config/app_config.dart';
import '../../../core/data/paged.dart';
import '../../../core/network/api_client.dart';

/// `GET /api/v1/ocr/access/`: whether this user may use OCR (plan, admin
/// switch, per-user exception) and how many PDF pages to read. The document
/// itself is read on the phone and never sent - see apps/ocr/api/views.py.
class OcrAccess {
  const OcrAccess({
    required this.allowed,
    required this.reason,
    required this.message,
    required this.maxPages,
  });

  factory OcrAccess.fromJson(Map<String, dynamic> j) => OcrAccess(
    allowed: j['allowed'] == true,
    reason: asString(j['reason']),
    message: asString(j['message']),
    maxPages: asInt(j['max_pages']) ?? 10,
  );

  final bool allowed;
  final String reason;
  final String message;
  final int maxPages;

  bool get upgradeRequired => reason == 'plan_not_entitled';
}

class OcrRepository {
  OcrRepository({required ApiClient client}) : _client = client;

  final ApiClient _client;

  Future<OcrAccess> access() async =>
      OcrAccess.fromJson(await _client.get(AppConfig.ocrAccess));
}
