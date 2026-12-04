import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../core/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../domain/lashwana_models.dart';

/// A chat as the server returns it.
class LashwanaSessionData {
  const LashwanaSessionData({required this.id, required this.messages});
  final String id;
  final List<LashwanaMessage> messages;
}

/// A file picked from the camera or the device, ready to upload.
class PickedDocument {
  const PickedDocument({
    required this.name,
    this.path,
    this.bytes,
    required this.size,
  });

  final String name;
  final String? path;
  final Uint8List? bytes;
  final int size;
}

/// `/api/v1/lashwana-ai/` - see apps/lashwana_ai/api/views.py.
class LashwanaRepository {
  LashwanaRepository({required ApiClient client}) : _client = client;

  final ApiClient _client;

  Future<LashwanaAccess> access() async =>
      LashwanaAccess.fromJson(await _client.get(AppConfig.lashwanaAccess));

  Future<LashwanaSessionData> startSession() async =>
      _session(await _client.post(AppConfig.lashwanaSessions));

  Future<LashwanaSessionData> fetchSession(String id) async =>
      _session(await _client.get(AppConfig.lashwanaSession(id)));

  Future<void> deleteSession(String id) =>
      _client.delete(AppConfig.lashwanaSession(id));

  /// The new messages: the user's own (as stored) and the reply.
  Future<List<LashwanaMessage>> sendText(String sessionId, String text) async =>
      _messages(
        await _client.post(
          AppConfig.lashwanaMessages(sessionId),
          body: {'text': text},
          receiveTimeout: AppConfig.aiReceiveTimeout,
        ),
      );

  Future<List<LashwanaMessage>> uploadDocument(
    String sessionId,
    PickedDocument doc, {
    String text = '',
  }) async {
    final file =
        doc.bytes != null
            ? MultipartFile.fromBytes(doc.bytes!, filename: doc.name)
            : await MultipartFile.fromFile(doc.path!, filename: doc.name);
    final form = FormData.fromMap({
      'file': file,
      if (text.isNotEmpty) 'text': text,
    });
    return _messages(
      await _client.postForm(
        AppConfig.lashwanaDocuments(sessionId),
        form,
        receiveTimeout: AppConfig.aiReceiveTimeout,
      ),
    );
  }

  LashwanaSessionData _session(Map<String, dynamic> j) {
    final session = j['session'] as Map? ?? const {};
    return LashwanaSessionData(
      id: '${session['id'] ?? ''}',
      messages: _messages(j),
    );
  }

  List<LashwanaMessage> _messages(Map<String, dynamic> j) => [
    for (final m in (j['messages'] as List? ?? const []))
      if (m is Map) LashwanaMessage.fromJson(Map<String, dynamic>.from(m)),
  ];
}
