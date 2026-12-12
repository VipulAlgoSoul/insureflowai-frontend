import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:insureflowai/core/network/api_client.dart';
import 'package:insureflowai/core/network/api_exception.dart';

typedef FakeHandler =
    Map<String, dynamic> Function(Map<String, dynamic>? query, Object? body);

/// An [ApiClient] that answers from a table of `METHOD path` handlers and
/// records each call, so repositories and screens run against real response
/// shapes without a server.
class FakeApiClient implements ApiClient {
  FakeApiClient(this.routes);

  final Map<String, FakeHandler> routes;
  final calls = <(String, String, Map<String, dynamic>?, Object?)>[];

  @override
  void Function(String? reason)? onSessionExpired;

  @override
  VoidCallback? onProfileIncomplete;

  Future<Map<String, dynamic>> _answer(
    String method,
    String path,
    Map<String, dynamic>? query,
    Object? body,
  ) async {
    calls.add((method, path, query, body));
    final handler = routes['$method $path'];
    if (handler == null) {
      throw ApiException(
        message: 'No fake route for $method $path',
        kind: ApiErrorKind.notFound,
      );
    }
    return handler(query, body);
  }

  /// The calls made to [path] with [method].
  List<(String, String, Map<String, dynamic>?, Object?)> callsTo(
    String method,
    String path,
  ) => calls.where((c) => c.$1 == method && c.$2 == path).toList();

  @override
  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, dynamic>? query,
  }) => _answer('GET', path, query, null);

  @override
  Future<Map<String, dynamic>> post(
    String path, {
    Object? body,
    Duration? receiveTimeout,
  }) => _answer('POST', path, null, body);

  /// Recorded with the form's text fields and file names as the body.
  @override
  Future<Map<String, dynamic>> postForm(
    String path,
    FormData form, {
    Duration? receiveTimeout,
  }) => _answer('POST', path, null, {
    for (final f in form.fields) f.key: f.value,
    for (final f in form.files) f.key: f.value.filename,
  });

  @override
  Future<Map<String, dynamic>> patch(String path, {Object? body}) =>
      _answer('PATCH', path, null, body);

  @override
  Future<Map<String, dynamic>> delete(String path, {Object? body}) =>
      _answer('DELETE', path, null, body);

  @override
  Future<Map<String, String>> authHeaders() async => const {
    'Authorization': 'Bearer test',
  };

  @override
  Dio get dio => throw UnimplementedError();
}
