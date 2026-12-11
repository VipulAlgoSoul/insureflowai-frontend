import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../config/app_config.dart';
import 'api_exception.dart';
import 'token_store.dart';

/// The single HTTP entry point to the Django backend.
///
/// Responsibilities kept here so no feature has to think about them:
///  - attach `Authorization: Bearer <access>` to authenticated calls,
///  - transparently refresh an expired access token once and replay the
///    request,
///  - sign the user out when the refresh token itself is dead,
///  - turn every transport/HTTP failure into an [ApiException].
class ApiClient {
  ApiClient({required TokenStore tokenStore, Dio? dio})
    : _tokenStore = tokenStore,
      _dio = dio ?? Dio() {
    _dio.options
      ..baseUrl = AppConfig.apiRoot
      ..connectTimeout = AppConfig.connectTimeout
      ..receiveTimeout = AppConfig.receiveTimeout
      ..headers.addAll({
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      })
      // Let every status through to the interceptor rather than having Dio
      // throw first, so 401 handling lives in one place.
      ..validateStatus = (status) => status != null && status < 400;

    _dio.interceptors.add(
      InterceptorsWrapper(onRequest: _onRequest, onError: _onError),
    );

    if (kDebugMode) {
      _dio.interceptors.add(
        LogInterceptor(requestBody: false, responseBody: false),
      );
    }
  }

  final Dio _dio;
  final TokenStore _tokenStore;

  /// Called when the refresh token is rejected, i.e. the session is
  /// unrecoverable and the user must sign in again. [AuthController] listens
  /// so the UI can drop straight back to the sign-in screen from anywhere.
  ///
  /// The argument is the server's reason when it gave one worth showing
  /// (password sign-in switched off), otherwise null.
  void Function(String? reason)? onSessionExpired;

  /// Called when any call answers `403 {"code": "profile_incomplete"}`:
  /// the user must complete their profile before anything else works.
  /// [AuthController] listens and the app shows the profile screen.
  VoidCallback? onProfileIncomplete;

  /// The server's message when the last refresh was refused for a reason
  /// the user should see; read once by the session-expired path.
  String? _refreshRefusal;

  /// In-flight refresh, shared so a burst of parallel 401s triggers exactly
  /// one refresh call instead of one per request (which, with rotation on,
  /// would invalidate each other).
  Future<bool>? _refreshing;

  /// Endpoints that must never carry a bearer token or be retried: they are
  /// how a token is obtained in the first place.
  static const _unauthenticatedPaths = {
    AppConfig.login,
    AppConfig.googleSignIn,
    AppConfig.tokenRefresh,
    // Signing out sends the refresh token in the body; an expired access
    // token must not set off a refresh (which would rotate it) first.
    AppConfig.logout,
  };

  bool _isUnauthenticatedPath(String? path) =>
      path != null && _unauthenticatedPaths.any(path.endsWith);

  Future<void> _onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (!_isUnauthenticatedPath(options.path)) {
      final token = await _tokenStore.readAccessToken();
      if (token != null) {
        options.headers['Authorization'] = 'Bearer $token';
      }
    }
    handler.next(options);
  }

  Future<void> _onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final status = err.response?.statusCode;
    final options = err.requestOptions;

    final isRetryable401 =
        status == 401 &&
        !_isUnauthenticatedPath(options.path) &&
        options.extra['ifa_retried'] != true;

    if (!isRetryable401) {
      if (status == 403 && !_isUnauthenticatedPath(options.path)) {
        final data = err.response?.data;
        if (data is Map && data['code'] == ApiException.profileIncompleteCode) {
          onProfileIncomplete?.call();
        }
      }
      return handler.next(err);
    }

    final refreshed = await _refreshAccessToken();
    if (!refreshed) {
      // Refresh token gone or rejected -> the session is over.
      await _tokenStore.clear();
      final reason = _refreshRefusal;
      _refreshRefusal = null;
      onSessionExpired?.call(reason);
      return handler.next(err);
    }

    // Replay once, with the new token. `ifa_retried` is the loop guard: a
    // second 401 on the replay falls through to the caller as a real error.
    try {
      final token = await _tokenStore.readAccessToken();
      // A multipart body is consumed by the first send; replay a fresh copy.
      final body = options.data;
      if (body is FormData) options.data = body.clone();
      final replay = await _dio.fetch<dynamic>(
        options
          ..extra['ifa_retried'] = true
          ..headers['Authorization'] = 'Bearer $token',
      );
      return handler.resolve(replay);
    } on DioException catch (e) {
      return handler.next(e);
    }
  }

  /// Exchanges the stored refresh token for a fresh pair. Returns false if
  /// there is nothing to refresh with or the backend refuses it.
  Future<bool> _refreshAccessToken() {
    // Coalesce concurrent callers onto one request.
    return _refreshing ??= _doRefresh().whenComplete(() {
      _refreshing = null;
    });
  }

  Future<bool> _doRefresh() async {
    final refreshToken = await _tokenStore.readRefreshToken();
    if (refreshToken == null) return false;

    try {
      // A bare Dio: this must not pass back through the auth interceptor,
      // or a 401 here would recurse.
      final response = await Dio(
        BaseOptions(
          baseUrl: AppConfig.apiRoot,
          connectTimeout: AppConfig.connectTimeout,
          receiveTimeout: AppConfig.receiveTimeout,
          headers: const {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
        ),
      ).post<Map<String, dynamic>>(
        AppConfig.tokenRefresh,
        data: {'refresh': refreshToken},
      );

      final data = response.data;
      final access = data?['access'] as String?;
      if (access == null) return false;

      // ROTATE_REFRESH_TOKENS is on server-side, so a new refresh token comes
      // back with the access token and has to replace the stored one.
      final rotated = data?['refresh'] as String?;
      if (rotated != null) {
        await _tokenStore.save(access: access, refresh: rotated);
      } else {
        await _tokenStore.saveAccessToken(access);
      }
      return true;
    } on DioException catch (e) {
      // Password sign-in switched off: a session that came from a password
      // can no longer refresh (a Google one can), and the user should be
      // told why.
      final refusal = ApiException.fromDio(e);
      if (refusal.isPasswordLoginDisabled) _refreshRefusal = refusal.message;
      return false;
    }
  }

  // --- Verbs ---------------------------------------------------------------

  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, dynamic>? query,
  }) => _send(() => _dio.get<dynamic>(path, queryParameters: query));

  /// [receiveTimeout] overrides [AppConfig.receiveTimeout] for calls that do
  /// real work on the server (an AI turn, reading a document).
  Future<Map<String, dynamic>> post(
    String path, {
    Object? body,
    Duration? receiveTimeout,
  }) => _send(
    () => _dio.post<dynamic>(
      path,
      data: body,
      options:
          receiveTimeout == null
              ? null
              : Options(receiveTimeout: receiveTimeout),
    ),
  );

  /// Multipart upload, e.g. a document for LashwanaAI.
  Future<Map<String, dynamic>> postForm(
    String path,
    FormData form, {
    Duration? receiveTimeout,
  }) => _send(
    () => _dio.post<dynamic>(
      path,
      data: form,
      options: Options(
        contentType: 'multipart/form-data',
        receiveTimeout: receiveTimeout,
        sendTimeout: const Duration(seconds: 60),
      ),
    ),
  );

  Future<Map<String, dynamic>> patch(String path, {Object? body}) =>
      _send(() => _dio.patch<dynamic>(path, data: body));

  Future<Map<String, dynamic>> delete(String path, {Object? body}) =>
      _send(() => _dio.delete<dynamic>(path, data: body));

  Future<Map<String, dynamic>> _send(
    Future<Response<dynamic>> Function() request,
  ) async {
    try {
      final response = await request();
      final data = response.data;
      if (data == null) return const {};
      if (data is Map<String, dynamic>) return data;
      if (data is Map) return Map<String, dynamic>.from(data);
      // A list or scalar body: wrap it so callers keep a uniform return type.
      return {'data': data};
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// The bearer header, for requests that do not go through Dio (an
  /// [Image.network] of an access-controlled photo).
  Future<Map<String, String>> authHeaders() async {
    final token = await _tokenStore.readAccessToken();
    return token == null ? const {} : {'Authorization': 'Bearer $token'};
  }

  /// Exposed for tests that need to assert on the configured Dio.
  @visibleForTesting
  Dio get dio => _dio;
}
