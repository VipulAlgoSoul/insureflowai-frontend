import 'dart:convert';

import '../../../core/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/ocr/device_document_reader.dart';
import '../domain/lashwana_models.dart';
import '../domain/lashwana_strings.dart';

/// What one call returns: the messages to show and the conversation to send
/// with the next call.
class LashwanaTurn {
  const LashwanaTurn({required this.conversation, required this.messages});

  /// Opaque, signed by the server. It holds the chat history (and any
  /// document text read in it), so it lives only in memory on this phone.
  final String conversation;
  final List<LashwanaMessage> messages;
}

/// `/api/v1/lashwana-ai/` - see apps/lashwana_ai/api/views.py.
///
/// The server keeps no chat: every call carries the conversation token and
/// gets a new one back. Documents are read on the phone; only their text (or,
/// when it could not be read, small page images) is sent.
class LashwanaRepository {
  LashwanaRepository({required ApiClient client}) : _client = client;

  final ApiClient _client;

  /// Sent with every call: what the server answers in. [LashwanaController]
  /// keeps it in step with the switch.
  LashwanaLanguage language = LashwanaLanguage.fallback;

  Future<LashwanaAccess> access() async => LashwanaAccess.fromJson(
    await _client.get(
      AppConfig.lashwanaAccess,
      query: {'language': language.code},
    ),
  );

  Future<LashwanaTurn> start() async => _turn(
    await _client.post(
      AppConfig.lashwanaStart,
      body: {'language': language.code},
    ),
  );

  Future<LashwanaTurn> sendText(String conversation, String text) async =>
      _turn(
        await _client.post(
          AppConfig.lashwanaMessages,
          body: {
            'conversation': conversation,
            'language': language.code,
            'text': text,
          },
          receiveTimeout: AppConfig.aiReceiveTimeout,
        ),
      );

  /// A filled quote form: priced by the server's calculator, not retyped.
  Future<LashwanaTurn> sendForm(
    String conversation,
    String product,
    Map<String, Object?> values,
  ) async => _turn(
    await _client.post(
      AppConfig.lashwanaMessages,
      body: {
        'conversation': conversation,
        'language': language.code,
        'form': {'product': product, 'values': values},
      },
      receiveTimeout: AppConfig.aiReceiveTimeout,
    ),
  );

  Future<LashwanaTurn> sendDocument(
    String conversation, {
    required PickedDocument doc,
    required DeviceReading reading,
    String message = '',
  }) async => _turn(
    await _client.post(
      AppConfig.lashwanaDocuments,
      body: {
        'conversation': conversation,
        'language': language.code,
        'file_name': doc.name,
        'size': doc.size,
        'source': reading.source,
        'page_count': reading.pageCount,
        'text': reading.text,
        if (reading.pageImages.isNotEmpty)
          'images': [for (final i in reading.pageImages) base64Encode(i)],
        if (message.isNotEmpty) 'message': message,
      },
      receiveTimeout: AppConfig.aiReceiveTimeout,
    ),
  );

  LashwanaTurn _turn(Map<String, dynamic> j) => LashwanaTurn(
    conversation: '${j['conversation'] ?? ''}',
    messages: [
      for (final m in (j['messages'] as List? ?? const []))
        if (m is Map) LashwanaMessage.fromJson(Map<String, dynamic>.from(m)),
    ],
  );
}
