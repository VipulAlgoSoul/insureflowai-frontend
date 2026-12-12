import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insureflowai/core/network/api_exception.dart';

DioException _badResponse(int status, dynamic body) {
  final options = RequestOptions(path: '/auth/login/');
  return DioException(
    requestOptions: options,
    type: DioExceptionType.badResponse,
    response: Response<dynamic>(
      requestOptions: options,
      statusCode: status,
      data: body,
    ),
  );
}

void main() {
  group('ApiException.fromDio', () {
    test('surfaces SimpleJWT\'s own wording for bad credentials', () {
      // Verbatim from the live backend's 401 on a wrong password.
      final e = ApiException.fromDio(
        _badResponse(401, {
          'detail': 'No active account found with the given credentials',
        }),
      );

      expect(e.kind, ApiErrorKind.unauthorized);
      expect(e.isUnauthorized, isTrue);
      expect(e.statusCode, 401);
      expect(e.message, 'No active account found with the given credentials');
    });

    test('flattens DRF field errors', () {
      final e = ApiException.fromDio(
        _badResponse(400, {
          'refresh': ['This field may not be blank.'],
        }),
      );

      expect(e.kind, ApiErrorKind.validation);
      expect(e.fieldErrors['refresh'], 'This field may not be blank.');
      // With no `detail`, the first field error becomes the display message.
      expect(e.message, 'This field may not be blank.');
    });

    test('non_field_errors is promoted to the main message, not a field', () {
      final e = ApiException.fromDio(
        _badResponse(400, {
          'non_field_errors': ['Unable to log in with provided credentials.'],
        }),
      );

      expect(e.message, 'Unable to log in with provided credentials.');
      expect(e.fieldErrors.containsKey('non_field_errors'), isFalse);
    });

    test('the `code` key is metadata, not a field error', () {
      final e = ApiException.fromDio(
        _badResponse(401, {
          'detail': 'Given token not valid for any token type',
          'code': 'token_not_valid',
        }),
      );

      expect(e.fieldErrors, isEmpty);
      expect(e.message, 'Given token not valid for any token type');
    });

    test('5xx gets a retry-flavoured message', () {
      final e = ApiException.fromDio(_badResponse(500, null));

      expect(e.kind, ApiErrorKind.server);
      expect(e.message, contains('Please try again'));
    });

    test('403 and 404 map to their own kinds', () {
      expect(
        ApiException.fromDio(_badResponse(403, null)).kind,
        ApiErrorKind.forbidden,
      );
      expect(
        ApiException.fromDio(_badResponse(404, null)).kind,
        ApiErrorKind.notFound,
      );
    });

    test('a connection failure reads as unreachable, not as a crash', () {
      final e = ApiException.fromDio(
        DioException(
          requestOptions: RequestOptions(path: '/auth/login/'),
          type: DioExceptionType.connectionError,
        ),
      );

      expect(e.kind, ApiErrorKind.network);
      expect(e.message, contains('Cannot reach'));
      expect(e.isUnauthorized, isFalse);
    });

    test('every timeout flavour maps to the timeout kind', () {
      for (final type in [
        DioExceptionType.connectionTimeout,
        DioExceptionType.sendTimeout,
        DioExceptionType.receiveTimeout,
        DioExceptionType.transformTimeout,
      ]) {
        final e = ApiException.fromDio(
          DioException(requestOptions: RequestOptions(path: '/x/'), type: type),
        );
        expect(e.kind, ApiErrorKind.timeout, reason: '$type');
      }
    });

    test('an HTML error page does not become the user-facing message', () {
      // A long non-JSON body (a Django debug page) must not be shown raw.
      final e = ApiException.fromDio(_badResponse(500, 'x' * 5000));

      expect(e.message, isNot(contains('xxxx')));
      expect(e.kind, ApiErrorKind.server);
    });
  });

  group('profile first and password sign-in off (server, 9 Dec 2026)', () {
    test('403 profile_incomplete keeps its code', () {
      // Exactly apps.users.tests_profile_api's INCOMPLETE body.
      final e = ApiException.fromDio(
        _badResponse(403, {
          'code': 'profile_incomplete',
          'detail': 'Complete your profile first.',
        }),
      );

      expect(e.kind, ApiErrorKind.forbidden);
      expect(e.code, 'profile_incomplete');
      expect(e.isProfileIncomplete, isTrue);
      expect(e.message, 'Complete your profile first.');
      expect(e.fieldErrors, isEmpty);
    });

    test('a plain 403 is not profile_incomplete', () {
      final e = ApiException.fromDio(
        _badResponse(403, {
          'detail': 'You do not have permission to perform this action.',
        }),
      );
      expect(e.isProfileIncomplete, isFalse);
      expect(e.code, isNull);
    });

    test('PATCH profile 400 nests field errors under "errors"', () {
      final e = ApiException.fromDio(
        _badResponse(400, {
          'status': 'error',
          'errors': {
            'branch_email_confirm': ['The two branch emails do not match.'],
            'mobile': [
              'This mobile number is already used by another account.',
            ],
          },
        }),
      );

      expect(e.kind, ApiErrorKind.validation);
      expect(
        e.fieldErrors['branch_email_confirm'],
        'The two branch emails do not match.',
      );
      expect(e.fieldErrors, contains('mobile'));
      expect(e.fieldErrors, isNot(contains('status')));
      expect(e.message, isNot(contains('HTTP')));
    });

    test('a form-wide __all__ error becomes the message', () {
      final e = ApiException.fromDio(
        _badResponse(400, {
          'status': 'error',
          'errors': {
            '__all__': ['Send a JSON object.'],
          },
        }),
      );
      expect(e.message, 'Send a JSON object.');
      expect(e.fieldErrors, isEmpty);
    });

    test('401 password sign-in off is recognised by its wording', () {
      // DRF drops the code from a string AuthenticationFailed: the body is
      // only {"detail": ...} (apps.users.tests_google_signin).
      final e = ApiException.fromDio(
        _badResponse(401, {
          'detail':
              'Password sign-in is turned off. Please sign in with Google.',
        }),
      );
      expect(e.isPasswordLoginDisabled, isTrue);
      expect(e.message, contains('sign in with Google'));
    });

    test('401 password sign-in off is recognised by code too', () {
      final e = ApiException.fromDio(
        _badResponse(401, {
          'detail': 'Anything',
          'code': 'password_login_disabled',
        }),
      );
      expect(e.isPasswordLoginDisabled, isTrue);
    });

    test('an ordinary 401 is not password sign-in off', () {
      final e = ApiException.fromDio(
        _badResponse(401, {
          'detail': 'No active account found with the given credentials',
        }),
      );
      expect(e.isPasswordLoginDisabled, isFalse);
    });
  });
}
