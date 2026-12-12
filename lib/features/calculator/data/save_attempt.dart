import 'dart:convert';
import 'dart:math';

/// The web's `saveTokenFor`: one random token per save attempt.
///
/// While the quote being saved is unchanged, a retry (a double tap, or a save
/// sent again after the connection dropped) reuses the token, and the server
/// answers with the quote it already saved instead of saving a second one.
/// Any change to the payload starts a new attempt with a new token.
class SaveAttempt {
  String? _body;
  String? _token;

  String tokenFor(Map<String, dynamic> payload) {
    final body = jsonEncode(payload);
    if (_token == null || _body != body) {
      final random = Random.secure();
      _token =
          [
            for (var i = 0; i < 16; i++)
              random.nextInt(256).toRadixString(16).padLeft(2, '0'),
          ].join();
      _body = body;
    }
    return _token!;
  }

  /// [payload] with its `save_token`.
  Map<String, dynamic> withToken(Map<String, dynamic> payload) => {
    ...payload,
    'save_token': tokenFor(payload),
  };
}
