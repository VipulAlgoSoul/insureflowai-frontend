import 'package:flutter_test/flutter_test.dart';
import 'package:insureflowai/core/network/api_exception.dart';
import 'package:insureflowai/features/auth/data/auth_repository.dart';
import 'package:insureflowai/features/auth/domain/app_user.dart';
import 'package:insureflowai/features/auth/presentation/auth_controller.dart';
import 'package:insureflowai/features/subscriptions/domain/subscription_plan.dart';

const _user = AppUser(
  id: 2,
  email: 'fluttertest@insureflow.local',
  firstName: 'Flutter',
  lastName: 'Tester',
  role: UserRole.agent,
  plan: SubscriptionPlan.basic,
);

/// `implements` rather than a mocking package: the repository's surface is
/// four methods, so a hand-written fake is clearer than generated mocks.
class _FakeAuthRepository implements AuthRepository {
  _FakeAuthRepository({
    this.storedSession = false,
    this.signInResult,
    this.signInError,
    this.profileResult,
    this.profileError,
  });

  bool storedSession;
  AppUser? signInResult;
  ApiException? signInError;
  AppUser? profileResult;
  ApiException? profileError;

  int signOutCalls = 0;
  int signInCalls = 0;
  String? lastEmail;
  String? lastPassword;

  @override
  Future<bool> hasStoredSession() async => storedSession;

  @override
  Future<AppUser> signIn({
    required String email,
    required String password,
  }) async {
    signInCalls++;
    lastEmail = email;
    lastPassword = password;
    if (signInError != null) throw signInError!;
    return signInResult!;
  }

  @override
  Future<AppUser> fetchProfile() async {
    if (profileError != null) throw profileError!;
    return profileResult!;
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
    storedSession = false;
  }
}

void main() {
  group('restoreSession', () {
    test(
      'with no stored token, lands signed out without a network call',
      () async {
        final repo = _FakeAuthRepository(storedSession: false);
        final controller = AuthController(repository: repo);

        await controller.restoreSession();

        expect(controller.status, AuthStatus.signedOut);
        expect(controller.user, isNull);
        expect(controller.errorMessage, isNull);
      },
    );

    test('with a valid stored token, restores the user', () async {
      final repo = _FakeAuthRepository(
        storedSession: true,
        profileResult: _user,
      );
      final controller = AuthController(repository: repo);

      await controller.restoreSession();

      expect(controller.status, AuthStatus.signedIn);
      expect(controller.isSignedIn, isTrue);
      expect(controller.user!.email, _user.email);
    });

    test('an expired token signs out quietly - no error shown', () async {
      // Being asked to sign in after a week away is normal, not an error.
      final repo = _FakeAuthRepository(
        storedSession: true,
        profileError: const ApiException(
          message: 'Given token not valid for any token type',
          kind: ApiErrorKind.unauthorized,
          statusCode: 401,
        ),
      );
      final controller = AuthController(repository: repo);

      await controller.restoreSession();

      expect(controller.status, AuthStatus.signedOut);
      expect(controller.errorMessage, isNull);
      // The dead token is cleared so the next launch skips the round trip.
      expect(repo.signOutCalls, 1);
    });

    test(
      'a network failure does surface, and keeps the stored token',
      () async {
        // The session may well still be valid - the server was unreachable, so
        // say so rather than silently discarding a good credential.
        final repo = _FakeAuthRepository(
          storedSession: true,
          profileError: const ApiException(
            message: 'Cannot reach the InsureFlowAI server.',
            kind: ApiErrorKind.network,
          ),
        );
        final controller = AuthController(repository: repo);

        await controller.restoreSession();

        expect(controller.status, AuthStatus.signedOut);
        expect(controller.errorMessage, contains('Cannot reach'));
        expect(repo.signOutCalls, 0);
      },
    );
  });

  group('signIn', () {
    test('a successful sign-in exposes the user and notifies', () async {
      final repo = _FakeAuthRepository(signInResult: _user);
      final controller = AuthController(repository: repo);
      var notifications = 0;
      controller.addListener(() => notifications++);

      final ok = await controller.signIn(
        email: 'fluttertest@insureflow.local',
        password: 'FlutterTest@123',
      );

      expect(ok, isTrue);
      expect(controller.status, AuthStatus.signedIn);
      expect(controller.user!.role, UserRole.agent);
      expect(controller.errorMessage, isNull);
      // authenticating -> signedIn, so the gate rebuilds.
      expect(notifications, greaterThanOrEqualTo(2));
    });

    test('bad credentials return false and hold the backend message', () async {
      final repo = _FakeAuthRepository(
        signInError: const ApiException(
          message: 'No active account found with the given credentials',
          kind: ApiErrorKind.unauthorized,
          statusCode: 401,
        ),
      );
      final controller = AuthController(repository: repo);

      final ok = await controller.signIn(email: 'a@b.com', password: 'wrong');

      expect(ok, isFalse);
      expect(controller.status, AuthStatus.signedOut);
      expect(controller.user, isNull);
      expect(
        controller.errorMessage,
        'No active account found with the given credentials',
      );
    });

    test('credentials are passed through untouched', () async {
      final repo = _FakeAuthRepository(signInResult: _user);
      final controller = AuthController(repository: repo);

      await controller.signIn(email: 'Agent@Example.com ', password: 'p@ss');

      // Trimming/normalising is the repository's job, not the controller's.
      expect(repo.lastEmail, 'Agent@Example.com ');
      expect(repo.lastPassword, 'p@ss');
    });

    test('an unexpected exception is caught, not propagated', () async {
      final repo = _FakeAuthRepository(); // signInResult null -> throws
      final controller = AuthController(repository: repo);

      final ok = await controller.signIn(email: 'a@b.com', password: 'x');

      expect(ok, isFalse);
      expect(controller.status, AuthStatus.signedOut);
      expect(controller.errorMessage, contains('Unexpected error'));
    });

    test('clearError drops the message', () async {
      final repo = _FakeAuthRepository(
        signInError: const ApiException(
          message: 'nope',
          kind: ApiErrorKind.unauthorized,
        ),
      );
      final controller = AuthController(repository: repo);
      await controller.signIn(email: 'a@b.com', password: 'x');

      expect(controller.errorMessage, 'nope');
      controller.clearError();
      expect(controller.errorMessage, isNull);
    });
  });

  group('session lifecycle', () {
    test('signOut clears the user and the stored token', () async {
      final repo = _FakeAuthRepository(signInResult: _user);
      final controller = AuthController(repository: repo);
      await controller.signIn(email: 'a@b.com', password: 'x');

      await controller.signOut();

      expect(controller.status, AuthStatus.signedOut);
      expect(controller.user, isNull);
      expect(repo.signOutCalls, 1);
    });

    test(
      'handleSessionExpired ejects a signed-in user with a reason',
      () async {
        final repo = _FakeAuthRepository(signInResult: _user);
        final controller = AuthController(repository: repo);
        await controller.signIn(email: 'a@b.com', password: 'x');

        controller.handleSessionExpired();

        expect(controller.status, AuthStatus.signedOut);
        expect(controller.user, isNull);
        expect(controller.errorMessage, contains('session has expired'));
      },
    );

    test('handleSessionExpired is a no-op when already signed out', () async {
      // Several parallel 401s can each fire this; it must not overwrite a
      // sign-in error the user is currently reading.
      final repo = _FakeAuthRepository(
        signInError: const ApiException(
          message: 'No active account found with the given credentials',
          kind: ApiErrorKind.unauthorized,
        ),
      );
      final controller = AuthController(repository: repo);
      await controller.signIn(email: 'a@b.com', password: 'wrong');

      controller.handleSessionExpired();

      expect(
        controller.errorMessage,
        'No active account found with the given credentials',
      );
    });

    test('refreshUser updates the user in place', () async {
      final repo = _FakeAuthRepository(
        signInResult: _user,
        profileResult: const AppUser(
          id: 2,
          email: 'fluttertest@insureflow.local',
          firstName: 'Flutter',
          lastName: 'Tester',
          role: UserRole.agent,
          // The plan was upgraded server-side.
          plan: SubscriptionPlan.advanced,
        ),
      );
      final controller = AuthController(repository: repo);
      await controller.signIn(email: 'a@b.com', password: 'x');
      expect(controller.user!.plan, SubscriptionPlan.basic);

      await controller.refreshUser();

      expect(controller.user!.plan, SubscriptionPlan.advanced);
      expect(controller.status, AuthStatus.signedIn);
    });

    test('a failed refresh keeps the user signed in', () async {
      final repo = _FakeAuthRepository(
        signInResult: _user,
        profileError: const ApiException(
          message: 'offline',
          kind: ApiErrorKind.network,
        ),
      );
      final controller = AuthController(repository: repo);
      await controller.signIn(email: 'a@b.com', password: 'x');

      await controller.refreshUser();

      // Losing the network is not grounds for ejecting someone mid-session.
      expect(controller.status, AuthStatus.signedIn);
      expect(controller.user, isNotNull);
    });

    test('refreshUser does nothing when signed out', () async {
      final repo = _FakeAuthRepository();
      final controller = AuthController(repository: repo);

      await controller.refreshUser();

      expect(controller.user, isNull);
    });
  });
}
