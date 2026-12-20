import 'package:flutter_test/flutter_test.dart';
import 'package:insureflowai/core/network/api_exception.dart';
import 'package:insureflowai/features/auth/data/auth_repository.dart';
import 'package:insureflowai/features/auth/data/google_identity.dart';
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

/// Google's account picker, answering with a fixed Firebase token.
class _FakeGoogle implements GoogleIdentity {
  const _FakeGoogle();

  @override
  bool get isAvailable => true;

  @override
  Future<String> firebaseIdToken() async => 'firebase-token';

  @override
  Future<void> signOut() async {}
}

const _google = _FakeGoogle();

/// `implements` rather than a mocking package: the repository's surface is
/// four methods, so a hand-written fake is clearer than generated mocks.
class _FakeAuthRepository implements AuthRepository {
  _FakeAuthRepository({
    this.storedSession = false,
    this.signInResult,
    this.signInError,
    this.profileResult,
    this.profileError,
    this.updateResult,
    this.updateError,
    this.requiredAnswer = true,
    this.requiredError,
  });

  bool storedSession;
  AppUser? signInResult;
  ApiException? signInError;
  AppUser? profileResult;
  ApiException? profileError;
  AppUser? updateResult;
  ApiException? updateError;
  Map<String, String>? lastProfileUpdate;
  bool requiredAnswer;
  ApiException? requiredError;
  int requiredCalls = 0;

  /// What the server's gated probe says; only asked when
  /// profile_complete is false.
  @override
  Future<bool> profileRequired() async {
    requiredCalls++;
    if (requiredError != null) throw requiredError!;
    return requiredAnswer;
  }

  /// Simulates the API client's refresh being refused mid-call.
  void Function()? beforeProfileError;

  int signOutCalls = 0;
  int signInCalls = 0;

  @override
  Future<bool> hasStoredSession() async => storedSession;

  @override
  Future<AppUser> signInWithGoogle(String firebaseIdToken) async {
    signInCalls++;
    if (signInError != null) throw signInError!;
    return signInResult!;
  }

  @override
  Future<AppUser> fetchProfile() async {
    beforeProfileError?.call();
    if (profileError != null) throw profileError!;
    return profileResult!;
  }

  @override
  Future<AppUser> updateProfile(Map<String, String> fields) async {
    lastProfileUpdate = fields;
    if (updateError != null) throw updateError!;
    return updateResult!;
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
        final controller = AuthController(repository: repo, googleIdentity: _google);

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
      final controller = AuthController(repository: repo, googleIdentity: _google);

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
      final controller = AuthController(repository: repo, googleIdentity: _google);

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
        final controller = AuthController(repository: repo, googleIdentity: _google);

        await controller.restoreSession();

        expect(controller.status, AuthStatus.signedOut);
        expect(controller.errorMessage, contains('Cannot reach'));
        expect(repo.signOutCalls, 0);
      },
    );
  });

  group('signInWithGoogle', () {
    test('a successful sign-in exposes the user and notifies', () async {
      final repo = _FakeAuthRepository(signInResult: _user);
      final controller = AuthController(repository: repo, googleIdentity: _google);
      var notifications = 0;
      controller.addListener(() => notifications++);

      final ok = await controller.signInWithGoogle();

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
      final controller = AuthController(repository: repo, googleIdentity: _google);

      final ok = await controller.signInWithGoogle();

      expect(ok, isFalse);
      expect(controller.status, AuthStatus.signedOut);
      expect(controller.user, isNull);
      expect(
        controller.errorMessage,
        'No active account found with the given credentials',
      );
    });

    test('an unexpected exception is caught, not propagated', () async {
      final repo = _FakeAuthRepository(); // signInResult null -> throws
      final controller = AuthController(repository: repo, googleIdentity: _google);

      final ok = await controller.signInWithGoogle();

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
      final controller = AuthController(repository: repo, googleIdentity: _google);
      await controller.signInWithGoogle();

      expect(controller.errorMessage, 'nope');
      controller.clearError();
      expect(controller.errorMessage, isNull);
    });
  });

  group('session lifecycle', () {
    test('signOut clears the user and the stored token', () async {
      final repo = _FakeAuthRepository(signInResult: _user);
      final controller = AuthController(repository: repo, googleIdentity: _google);
      await controller.signInWithGoogle();

      await controller.signOut();

      expect(controller.status, AuthStatus.signedOut);
      expect(controller.user, isNull);
      expect(repo.signOutCalls, 1);
    });

    test(
      'handleSessionExpired ejects a signed-in user with a reason',
      () async {
        final repo = _FakeAuthRepository(signInResult: _user);
        final controller = AuthController(repository: repo, googleIdentity: _google);
        await controller.signInWithGoogle();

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
      final controller = AuthController(repository: repo, googleIdentity: _google);
      await controller.signInWithGoogle();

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
      final controller = AuthController(repository: repo, googleIdentity: _google);
      await controller.signInWithGoogle();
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
      final controller = AuthController(repository: repo, googleIdentity: _google);
      await controller.signInWithGoogle();

      await controller.refreshUser();

      // Losing the network is not grounds for ejecting someone mid-session.
      expect(controller.status, AuthStatus.signedIn);
      expect(controller.user, isNotNull);
    });

    test('refreshUser does nothing when signed out', () async {
      final repo = _FakeAuthRepository();
      final controller = AuthController(repository: repo, googleIdentity: _google);

      await controller.refreshUser();

      expect(controller.user, isNull);
    });
  });

  group('profile first', () {
    const incomplete = AppUser(
      id: 2,
      email: 'fluttertest@insureflow.local',
      firstName: 'Flutter',
      lastName: 'Tester',
      role: UserRole.agent,
      plan: SubscriptionPlan.basic,
      profileComplete: false,
    );

    test('a restored user with no branch email needs a profile', () async {
      final repo = _FakeAuthRepository(
        storedSession: true,
        profileResult: incomplete,
      );
      final controller = AuthController(repository: repo, googleIdentity: _google);

      await controller.restoreSession();

      // Signed in (the tokens are good), but held at the profile screen.
      expect(controller.status, AuthStatus.signedIn);
      expect(controller.needsProfile, isTrue);
    });

    test('a complete profile does not', () async {
      final repo = _FakeAuthRepository(
        storedSession: true,
        profileResult: _user,
      );
      final controller = AuthController(repository: repo, googleIdentity: _google);
      await controller.restoreSession();
      expect(controller.needsProfile, isFalse);
    });

    test('saving the profile releases the gate', () async {
      final repo = _FakeAuthRepository(
        storedSession: true,
        profileResult: incomplete,
        updateResult: _user,
      );
      final controller = AuthController(repository: repo, googleIdentity: _google);
      await controller.restoreSession();

      final error = await controller.saveProfile({
        'branch_email': 'kochi@example.com',
        'branch_email_confirm': 'kochi@example.com',
      });

      expect(error, isNull);
      expect(controller.needsProfile, isFalse);
      expect(repo.lastProfileUpdate!['branch_email'], 'kochi@example.com');
    });

    test(
      'a refused save returns the field errors and keeps the gate',
      () async {
        final repo = _FakeAuthRepository(
          storedSession: true,
          profileResult: incomplete,
          updateError: const ApiException(
            message: 'The two branch emails do not match.',
            kind: ApiErrorKind.validation,
            statusCode: 400,
            fieldErrors: {
              'branch_email_confirm': 'The two branch emails do not match.',
            },
          ),
        );
        final controller = AuthController(repository: repo, googleIdentity: _google);
        await controller.restoreSession();

        final error = await controller.saveProfile({'branch_email': 'x@y.com'});

        expect(error, isNotNull);
        expect(error!.fieldErrors, contains('branch_email_confirm'));
        expect(controller.needsProfile, isTrue);
        expect(controller.status, AuthStatus.signedIn);
      },
    );

    test('a 403 profile_incomplete mid-session shows the gate', () async {
      final repo = _FakeAuthRepository(
        storedSession: true,
        profileResult: _user,
      );
      final controller = AuthController(repository: repo, googleIdentity: _google);
      await controller.restoreSession();
      expect(controller.needsProfile, isFalse);

      controller.handleProfileIncomplete();

      expect(controller.needsProfile, isTrue);
      expect(controller.user!.email, _user.email);
    });

    test('handleProfileIncomplete does nothing when signed out', () {
      final controller = AuthController(repository: _FakeAuthRepository());
      controller.handleProfileIncomplete();
      expect(controller.needsProfile, isFalse);
      expect(controller.user, isNull);
    });
  });

  group('session expiry reasons', () {
    test('password sign-in off shows the server reason', () async {
      final repo = _FakeAuthRepository(
        storedSession: true,
        profileResult: _user,
      );
      final controller = AuthController(repository: repo, googleIdentity: _google);
      await controller.restoreSession();

      controller.handleSessionExpired(
        'Password sign-in is turned off. Please sign in with Google.',
      );

      expect(controller.status, AuthStatus.signedOut);
      expect(controller.errorMessage, contains('sign in with Google'));
    });

    test('no reason keeps the usual wording', () async {
      final repo = _FakeAuthRepository(
        storedSession: true,
        profileResult: _user,
      );
      final controller = AuthController(repository: repo, googleIdentity: _google);
      await controller.restoreSession();

      controller.handleSessionExpired();

      expect(controller.errorMessage, contains('session has expired'));
    });
  });

  group('profile gate follows the server, not the flag alone', () {
    const adminNoEmail = AppUser(
      id: 9,
      email: 'ad@x.example',
      firstName: '',
      lastName: '',
      role: UserRole.admin,
      plan: SubscriptionPlan.basic,
      profileComplete: false,
    );

    test('complete profile: no probe call', () async {
      final repo = _FakeAuthRepository(
        storedSession: true,
        profileResult: _user,
      );
      final controller = AuthController(repository: repo, googleIdentity: _google);
      await controller.restoreSession();
      expect(repo.requiredCalls, 0);
      expect(controller.needsProfile, isFalse);
    });

    test(
      'operator with no branch email is not gated (server serves it)',
      () async {
        // The live API: admin and superuser get profile_complete: false but
        // are served; the probe answers 200.
        final repo = _FakeAuthRepository(
          storedSession: true,
          profileResult: adminNoEmail,
          requiredAnswer: false,
        );
        final controller = AuthController(repository: repo, googleIdentity: _google);
        await controller.restoreSession();
        expect(repo.requiredCalls, 1);
        expect(controller.needsProfile, isFalse);
      },
    );

    test('probe unreachable: admin role exempt, others gated', () async {
      const offline = ApiException(
        message: 'offline',
        kind: ApiErrorKind.network,
      );
      final adminRepo = _FakeAuthRepository(
        storedSession: true,
        profileResult: adminNoEmail,
        requiredError: offline,
      );
      final admin = AuthController(repository: adminRepo);
      await admin.restoreSession();
      expect(admin.needsProfile, isFalse);

      final agentRepo = _FakeAuthRepository(
        storedSession: true,
        profileResult: const AppUser(
          id: 3,
          email: 'a@b.com',
          firstName: '',
          lastName: '',
          role: UserRole.agent,
          plan: SubscriptionPlan.basic,
          profileComplete: false,
        ),
        requiredError: offline,
      );
      final agent = AuthController(repository: agentRepo);
      await agent.restoreSession();
      expect(agent.needsProfile, isTrue);
    });

    test('sign-in also settles the gate', () async {
      final repo = _FakeAuthRepository(
        signInResult: const AppUser(
          id: 3,
          email: 'a@b.com',
          firstName: '',
          lastName: '',
          role: UserRole.agent,
          plan: SubscriptionPlan.basic,
          profileComplete: false,
        ),
      );
      final controller = AuthController(repository: repo, googleIdentity: _google);
      await controller.signInWithGoogle();
      expect(controller.needsProfile, isTrue);
    });
  });

  group('password sign-in off at launch', () {
    test('restore keeps the server reason after the refused refresh', () async {
      const reason =
          'Password sign-in is turned off. Please sign in with Google.';
      final repo = _FakeAuthRepository(
        storedSession: true,
        profileError: const ApiException(
          message: 'Given token not valid for any token type',
          kind: ApiErrorKind.unauthorized,
          statusCode: 401,
        ),
      );
      final controller = AuthController(repository: repo, googleIdentity: _google);
      // What ApiClient does when the refresh is refused: it calls
      // onSessionExpired(reason) before the profile call fails.
      repo.beforeProfileError = () => controller.handleSessionExpired(reason);

      await controller.restoreSession();

      expect(controller.status, AuthStatus.signedOut);
      expect(controller.errorMessage, reason);
    });
  });
}
