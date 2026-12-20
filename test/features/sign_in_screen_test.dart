import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insureflowai/core/network/api_exception.dart';
import 'package:insureflowai/core/theme/app_theme.dart';
import 'package:insureflowai/core/theme/theme_controller.dart';
import 'package:insureflowai/features/auth/data/auth_repository.dart';
import 'package:insureflowai/features/auth/data/google_identity.dart';
import 'package:insureflowai/features/auth/domain/app_user.dart';
import 'package:insureflowai/features/auth/presentation/auth_controller.dart';
import 'package:insureflowai/features/auth/presentation/sign_in_screen.dart';
import 'package:insureflowai/features/subscriptions/domain/subscription_plan.dart';
import 'package:provider/provider.dart';

const _user = AppUser(
  id: 2,
  email: 'fluttertest@insureflow.local',
  firstName: 'Flutter',
  lastName: 'Tester',
  role: UserRole.agent,
  plan: SubscriptionPlan.basic,
);

class _StubAuthRepository implements AuthRepository {
  _StubAuthRepository({this.error});

  final ApiException? error;

  @override
  Future<bool> hasStoredSession() async => false;

  String? lastGoogleToken;

  @override
  Future<AppUser> signInWithGoogle(String firebaseIdToken) async {
    lastGoogleToken = firebaseIdToken;
    if (error != null) throw error!;
    return _user;
  }

  @override
  Future<AppUser> fetchProfile() async => _user;

  @override
  Future<AppUser> updateProfile(Map<String, String> fields) =>
      throw UnimplementedError();

  @override
  Future<bool> profileRequired() async => false;

  @override
  Future<void> signOut() async {}
}

Widget _wrap(AuthController controller) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthController>.value(value: controller),
      // The screen's theme toggle reads this. A real controller is fine: it
      // only touches SharedPreferences when toggled, which these tests do not
      // do.
      ChangeNotifierProvider<ThemeController>(create: (_) => ThemeController()),
    ],
    child: MaterialApp(theme: AppTheme.dark(), home: const SignInScreen()),
  );
}

/// Mounts the screen in the state the app actually shows it in: signed out
/// after the launch-time session check. A freshly constructed controller is
/// still `restoring`, which is never the case behind AuthGate.
Future<AuthController> _pumpSignIn(
  WidgetTester tester,
  AuthRepository repository, {
  GoogleIdentity google = const UnavailableGoogleIdentity(),
}) async {
  final controller = AuthController(
    repository: repository,
    googleIdentity: google,
  );
  await controller.restoreSession();
  await tester.pumpWidget(_wrap(controller));
  await tester.pumpAndSettle();
  return controller;
}

class _FakeGoogle implements GoogleIdentity {
  _FakeGoogle({this.failure});

  final Exception? failure;
  int signOuts = 0;

  @override
  bool get isAvailable => true;

  @override
  Future<String> firebaseIdToken() async {
    if (failure != null) throw failure!;
    return 'firebase-id-token';
  }

  @override
  Future<void> signOut() async => signOuts++;
}

void main() {
  // The default 800x600 test surface is shorter than the sign-in card renders
  // at under the test font, which puts the submit button below the viewport -
  // and a tap at an off-screen point silently hits nothing. A tall, narrow
  // phone-shaped surface keeps the whole form reachable.
  setUp(() {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = const Size(420, 1400);
    view.devicePixelRatio = 1.0;
    addTearDown(() {
      view.resetPhysicalSize();
      view.resetDevicePixelRatio();
    });
  });

  testWidgets('renders the brand and Google sign-in only', (tester) async {
    await _pumpSignIn(tester, _StubAuthRepository(), google: _FakeGoogle());

    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(
      find.text('Passwords are no longer used to sign in to InsureFlowAI.'),
      findsOneWidget,
    );
    // No password form: the server refuses every password.
    expect(find.byType(TextFormField), findsNothing);
    expect(find.text('Password'), findsNothing);
    expect(find.text('Forgot password?'), findsNothing);
    expect(find.text('Sign up / Register'), findsNothing);
    expect(
      find.text('Your intelligent insurance management platform.'),
      findsOneWidget,
    );
  });

  testWidgets('the Google button shows a spinner and blocks double taps', (
    tester,
  ) async {
    // A repository that never completes, to hold the busy state.
    await _pumpSignIn(tester, _SlowAuthRepository(), google: _FakeGoogle());

    await tester.tap(find.text('Continue with Google'));
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    final button = tester.widget<OutlinedButton>(find.byType(OutlinedButton));
    expect(button.onPressed, isNull);
  });

  group('Continue with Google', () {
    testWidgets('without Firebase, says this build cannot sign in', (
      tester,
    ) async {
      await _pumpSignIn(tester, _StubAuthRepository());
      expect(find.text('Continue with Google'), findsNothing);
      expect(
        find.textContaining('Google sign-in is not set up in this build'),
        findsOneWidget,
      );
    });

    testWidgets('signs in with the Firebase token', (tester) async {
      final repo = _StubAuthRepository();
      final controller = await _pumpSignIn(tester, repo, google: _FakeGoogle());

      await tester.tap(find.text('Continue with Google'));
      await tester.pumpAndSettle();

      expect(repo.lastGoogleToken, 'firebase-id-token');
      expect(controller.status, AuthStatus.signedIn);
    });

    testWidgets('closing the picker shows no error', (tester) async {
      final repo = _StubAuthRepository();
      final controller = await _pumpSignIn(
        tester,
        repo,
        google: _FakeGoogle(failure: const GoogleSignInCancelled()),
      );

      await tester.tap(find.text('Continue with Google'));
      await tester.pumpAndSettle();

      expect(controller.status, AuthStatus.signedOut);
      expect(controller.errorMessage, isNull);
      expect(repo.lastGoogleToken, isNull);
    });

    testWidgets('shows the server refusal and forgets the Google account', (
      tester,
    ) async {
      final google = _FakeGoogle();
      await _pumpSignIn(
        tester,
        _StubAuthRepository(
          error: const ApiException(
            message: 'Admin accounts sign in with their password.',
            kind: ApiErrorKind.forbidden,
            statusCode: 403,
          ),
        ),
        google: google,
      );

      await tester.tap(find.text('Continue with Google'));
      await tester.pumpAndSettle();

      expect(
        find.text('Admin accounts sign in with their password.'),
        findsOneWidget,
      );
      expect(google.signOuts, 1);
    });

    testWidgets('a 404 says Google sign-in is not available', (tester) async {
      await _pumpSignIn(
        tester,
        _StubAuthRepository(
          error: const ApiException(
            message: 'Not found.',
            kind: ApiErrorKind.notFound,
            statusCode: 404,
          ),
        ),
        google: _FakeGoogle(),
      );

      await tester.tap(find.text('Continue with Google'));
      await tester.pumpAndSettle();

      expect(
        find.text('Google sign-in is not available right now.'),
        findsOneWidget,
      );
    });
  });
}

class _SlowAuthRepository implements AuthRepository {
  @override
  Future<bool> hasStoredSession() async => false;

  @override
  Future<AppUser> signInWithGoogle(String firebaseIdToken) =>
      // Never resolves, so the UI stays in its authenticating state.
      Future.any([]);

  @override
  Future<AppUser> fetchProfile() async => _user;

  @override
  Future<AppUser> updateProfile(Map<String, String> fields) =>
      throw UnimplementedError();

  @override
  Future<bool> profileRequired() async => false;

  @override
  Future<void> signOut() async {}
}
