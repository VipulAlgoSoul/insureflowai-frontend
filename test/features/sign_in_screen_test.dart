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
  String? lastEmail;
  String? lastPassword;
  int signInCalls = 0;

  @override
  Future<bool> hasStoredSession() async => false;

  @override
  Future<AppUser> signIn({
    required String email,
    required String password,
  }) async {
    signInCalls++;
    lastEmail = email;
    lastPassword = password;
    if (error != null) throw error!;
    return _user;
  }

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

  testWidgets('renders the brand, heading and both fields', (tester) async {
    await _pumpSignIn(tester, _StubAuthRepository());

    // Twice on purpose: the card heading and the submit button, same as the
    // web template's <h1> and its submit button.
    expect(find.text('Sign in'), findsNWidgets(2));
    expect(find.widgetWithText(ElevatedButton, 'Sign in'), findsOneWidget);
    expect(
      find.text('Enter your credentials to access your workspace.'),
      findsOneWidget,
    );
    expect(find.text('Email address'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Forgot password?'), findsOneWidget);
    expect(find.text('Sign up / Register'), findsOneWidget);
    // The wordmark is split into three spans; check the tagline instead.
    expect(
      find.text('Your intelligent insurance management platform.'),
      findsOneWidget,
    );
  });

  testWidgets('empty fields are rejected before any network call', (
    tester,
  ) async {
    final repo = _StubAuthRepository();
    await _pumpSignIn(tester, repo);

    await tester.tap(find.widgetWithText(ElevatedButton, 'Sign in'));
    await tester.pumpAndSettle();

    expect(find.text('Enter your email address'), findsOneWidget);
    expect(find.text('Password is required'), findsOneWidget);
    expect(repo.signInCalls, 0);
  });

  testWidgets('a malformed email is rejected locally', (tester) async {
    final repo = _StubAuthRepository();
    await _pumpSignIn(tester, repo);

    await tester.enterText(find.byType(TextFormField).first, 'notanemail');
    await tester.enterText(find.byType(TextFormField).last, 'something');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Sign in'));
    await tester.pumpAndSettle();

    expect(find.text('Enter a valid email address'), findsOneWidget);
    expect(repo.signInCalls, 0);
  });

  testWidgets('valid credentials reach the repository', (tester) async {
    final repo = _StubAuthRepository();
    final controller = await _pumpSignIn(tester, repo);

    await tester.enterText(
      find.byType(TextFormField).first,
      'fluttertest@insureflow.local',
    );
    await tester.enterText(find.byType(TextFormField).last, 'FlutterTest@123');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Sign in'));
    await tester.pumpAndSettle();

    expect(repo.signInCalls, 1);
    expect(repo.lastEmail, 'fluttertest@insureflow.local');
    expect(repo.lastPassword, 'FlutterTest@123');
    expect(controller.status, AuthStatus.signedIn);
  });

  testWidgets('a 401 renders the backend message inline', (tester) async {
    final repo = _StubAuthRepository(
      error: const ApiException(
        message: 'No active account found with the given credentials',
        kind: ApiErrorKind.unauthorized,
        statusCode: 401,
      ),
    );
    await _pumpSignIn(tester, repo);

    await tester.enterText(find.byType(TextFormField).first, 'a@b.com');
    await tester.enterText(find.byType(TextFormField).last, 'wrong');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Sign in'));
    await tester.pumpAndSettle();

    expect(
      find.text('No active account found with the given credentials'),
      findsOneWidget,
    );
    // Still on the form, not navigated away.
    expect(find.text('Email address'), findsOneWidget);
  });

  testWidgets('the eye button toggles password obscuring', (tester) async {
    await _pumpSignIn(tester, _StubAuthRepository());

    EditableText passwordField() => tester.widget<EditableText>(
      find.descendant(
        of: find.byType(TextFormField).last,
        matching: find.byType(EditableText),
      ),
    );

    expect(passwordField().obscureText, isTrue);

    await tester.tap(find.byIcon(Icons.visibility_outlined));
    await tester.pumpAndSettle();
    expect(passwordField().obscureText, isFalse);

    await tester.tap(find.byIcon(Icons.visibility_off_outlined));
    await tester.pumpAndSettle();
    expect(passwordField().obscureText, isTrue);
  });

  testWidgets('the button shows a spinner and blocks double submits', (
    tester,
  ) async {
    // A repository that never completes, to hold the busy state.
    await _pumpSignIn(tester, _SlowAuthRepository());

    await tester.enterText(find.byType(TextFormField).first, 'a@b.com');
    await tester.enterText(find.byType(TextFormField).last, 'pw');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Sign in'));
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    // Disabled while in flight.
    final button = tester.widget<ElevatedButton>(find.byType(ElevatedButton));
    expect(button.onPressed, isNull);
  });
  group('Continue with Google', () {
    testWidgets('is hidden without Firebase', (tester) async {
      await _pumpSignIn(tester, _StubAuthRepository());
      expect(find.text('Continue with Google'), findsNothing);
      expect(find.text('or sign in with email'), findsNothing);
    });

    testWidgets('signs in with the Firebase token', (tester) async {
      final repo = _StubAuthRepository();
      final controller = await _pumpSignIn(tester, repo, google: _FakeGoogle());
      expect(find.text('or sign in with email'), findsOneWidget);

      await tester.tap(find.text('Continue with Google'));
      await tester.pumpAndSettle();

      expect(repo.lastGoogleToken, 'firebase-id-token');
      expect(controller.status, AuthStatus.signedIn);
      expect(repo.signInCalls, 0);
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
  Future<AppUser> signIn({required String email, required String password}) =>
  // Never resolves, so the UI stays in its authenticating state.
  Future.any([]);

  @override
  Future<AppUser> signInWithGoogle(String firebaseIdToken) => Future.any([]);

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
