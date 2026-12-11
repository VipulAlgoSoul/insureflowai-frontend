import 'package:dio/dio.dart';

/// A failure already translated into something a screen can show a user.
///
/// Screens should never have to read a [DioException] or a status code to
/// decide what to render - [ApiException.message] is display-ready and
/// [kind] is enough to decide between "show inline error" and "bounce to
/// sign-in".
class ApiException implements Exception {
  const ApiException({
    required this.message,
    required this.kind,
    this.statusCode,
    this.fieldErrors = const {},
    this.code,
  });

  final String message;
  final ApiErrorKind kind;
  final int? statusCode;

  /// The backend's machine-readable reason, when it sends one (the body's
  /// `code`), e.g. `profile_incomplete`. Null when the body has none.
  final String? code;

  /// `403 {"code": "profile_incomplete"}`: every API call except login,
  /// refresh, logout and GET/PATCH `auth/profile/` answers this until the
  /// user has saved a branch email (profile first, phase 2).
  static const String profileIncompleteCode = 'profile_incomplete';

  /// Code for the password sign-in being switched off server-side.
  static const String passwordLoginDisabledCode = 'password_login_disabled';

  /// The server's wording for [passwordLoginDisabledCode]
  /// (`google_auth.PASSWORD_LOGIN_OFF_MESSAGE`). DRF drops the code from a
  /// string `AuthenticationFailed`, so the 401 body is only `{"detail": ...}`
  /// and this text is what identifies it.
  static const String passwordLoginDisabledMessage =
      'Password sign-in is turned off. Please sign in with Google.';

  /// DRF validation errors, `{"field": ["msg", ...]}`, flattened per field.
  final Map<String, String> fieldErrors;

  bool get isUnauthorized => kind == ApiErrorKind.unauthorized;

  bool get isProfileIncomplete =>
      statusCode == 403 && code == profileIncompleteCode;

  bool get isPasswordLoginDisabled =>
      statusCode == 401 &&
      (code == passwordLoginDisabledCode ||
          message == passwordLoginDisabledMessage);

  /// Maps a Dio failure onto something presentable.
  factory ApiException.fromDio(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      // transformTimeout is Dio's own response-decoding budget being blown,
      // not a network stall, but it is indistinguishable to the user and the
      // remedy ("try again") is the same.
      case DioExceptionType.transformTimeout:
        return const ApiException(
          message: 'The server took too long to respond. Please try again.',
          kind: ApiErrorKind.timeout,
        );
      case DioExceptionType.connectionError:
      case DioExceptionType.unknown:
        return const ApiException(
          message:
              'Cannot reach the InsureFlowAI server. Check your connection '
              'and that the backend is running.',
          kind: ApiErrorKind.network,
        );
      case DioExceptionType.cancel:
        return const ApiException(
          message: 'Request cancelled.',
          kind: ApiErrorKind.cancelled,
        );
      case DioExceptionType.badCertificate:
        return const ApiException(
          message: 'The server certificate could not be verified.',
          kind: ApiErrorKind.network,
        );
      case DioExceptionType.badResponse:
        return ApiException._fromResponse(e.response);
    }
  }

  factory ApiException._fromResponse(Response<dynamic>? response) {
    final status = response?.statusCode;
    final data = response?.data;

    final fields = <String, String>{};
    String? detail;
    String? code;

    if (data is Map) {
      final rawCode = data['code'];
      if (rawCode is String) code = rawCode;

      // SimpleJWT and DRF's permission layer both use {"detail": "..."}.
      final rawDetail = data['detail'];
      if (rawDetail is String) detail = rawDetail;

      // The project's own views (the calculators among them) answer
      // {"status": "error", "message": "..."}. Without this, "status" would
      // be read as a field error and the agent would see just "error".
      final rawMessage = data['message'];
      if (detail == null && rawMessage is String) detail = rawMessage;

      // Serializer errors: {"field": ["msg", ...]} or {"field": "msg"}.
      // Django forms behind an API view (PATCH auth/profile/) nest them:
      // {"status": "error", "errors": {"field": [...]}}.
      final rawErrors = data['errors'];
      final errorSource = rawErrors is Map ? rawErrors : data;
      for (final entry in errorSource.entries) {
        final key = entry.key.toString();
        if (const {
          'detail',
          'code',
          'status',
          'message',
          'errors',
        }.contains(key)) {
          continue;
        }
        final value = entry.value;
        if (value is List && value.isNotEmpty) {
          fields[key] = value.map((e) => e.toString()).join(' ');
        } else if (value is String) {
          fields[key] = value;
        }
      }
      // DRF puts form-wide errors under non_field_errors; Django forms
      // under __all__.
      detail ??= fields.remove('non_field_errors');
      detail ??= fields.remove('__all__');
    } else if (data is String && data.isNotEmpty && data.length < 300) {
      detail = data;
    }

    final kind = switch (status) {
      401 => ApiErrorKind.unauthorized,
      403 => ApiErrorKind.forbidden,
      404 => ApiErrorKind.notFound,
      422 => ApiErrorKind.validation,
      400 => ApiErrorKind.validation,
      _ when status != null && status >= 500 => ApiErrorKind.server,
      _ => ApiErrorKind.unknown,
    };

    final message =
        detail ??
        (fields.isNotEmpty
            ? fields.values.first
            : switch (kind) {
              ApiErrorKind.unauthorized =>
                'Your session has expired. '
                    'Please sign in again.',
              ApiErrorKind.forbidden =>
                'You do not have permission to do that.',
              ApiErrorKind.notFound => 'That resource was not found.',
              ApiErrorKind.server =>
                'The server ran into a problem. Please try again shortly.',
              _ => 'Something went wrong (HTTP ${status ?? '?'}).',
            });

    return ApiException(
      message: message,
      kind: kind,
      statusCode: status,
      fieldErrors: fields,
      code: code,
    );
  }

  @override
  String toString() => 'ApiException($statusCode, $kind): $message';
}

enum ApiErrorKind {
  network,
  timeout,
  unauthorized,
  forbidden,
  notFound,
  validation,
  server,
  cancelled,
  unknown,
}
