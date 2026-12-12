import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insureflowai/core/network/api_exception.dart';
import 'package:insureflowai/core/theme/app_theme.dart';
import 'package:insureflowai/features/auth/data/auth_repository.dart';
import 'package:insureflowai/features/auth/domain/app_user.dart';
import 'package:insureflowai/features/auth/presentation/auth_controller.dart';
import 'package:insureflowai/features/auth/presentation/complete_profile_screen.dart';
import 'package:insureflowai/features/subscriptions/domain/subscription_plan.dart';
import 'package:provider/provider.dart';

const _incomplete = AppUser(
  id: 2,
  email: 'fluttertest@insureflow.local',
  firstName: 'Flutter',
  lastName: 'Tester',
  role: UserRole.agent,
  plan: SubscriptionPlan.basic,
  branch: Branch(id: 1, branchCode: '760100', name: 'Kochi Main'),
  profileComplete: false,
);

const _complete = AppUser(
  id: 2,
  email: 'fluttertest@insureflow.local',
  firstName: 'Flutter',
  lastName: 'Tester',
  role: UserRole.agent,
  plan: SubscriptionPlan.basic,
  branchName: 'Kochi Main',
  branchEmail: 'kochi@example.com',
);

/// Answers the first PATCH with the server's 400, the second with success.
class _Repo implements AuthRepository {
  final sent = <Map<String, String>>[];

  @override
  Future<bool> hasStoredSession() async => true;

  @override
  Future<AppUser> fetchProfile() async => _incomplete;

  @override
  Future<AppUser> updateProfile(Map<String, String> fields) async {
    sent.add(fields);
    if (sent.length == 1) {
      throw const ApiException(
        message: 'The two branch emails do not match.',
        kind: ApiErrorKind.validation,
        statusCode: 400,
        fieldErrors: {
          'branch_email_confirm': 'The two branch emails do not match.',
        },
      );
    }
    return _complete;
  }

  @override
  Future<bool> profileRequired() async => true;

  @override
  Future<AppUser> signIn({required String email, required String password}) =>
      throw UnimplementedError();

  @override
  Future<AppUser> signInWithGoogle(String firebaseIdToken) =>
      throw UnimplementedError();

  @override
  Future<void> signOut() async {}
}

void main() {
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

  testWidgets('shows server field errors, then saves', (tester) async {
    final repo = _Repo();
    final controller = AuthController(repository: repo);
    await controller.restoreSession();
    expect(controller.needsProfile, isTrue);

    await tester.pumpWidget(
      ChangeNotifierProvider<AuthController>.value(
        value: controller,
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: const CompleteProfileScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Complete your profile'), findsOneWidget);
    expect(
      find.text('Inspection reports will be sent to your branch email.'),
      findsOneWidget,
    );
    // No pre-fill from the old branch link: the API does not send the
    // web's source for it (Branch.display_name).
    expect(find.widgetWithText(TextField, 'Kochi Main'), findsNothing);

    // The saved names are filled in and can be changed.
    expect(find.text('First name *'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Flutter'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Tester'), findsOneWidget);

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'Anu');
    await tester.enterText(fields.at(2), 'kochi@example.com');
    await tester.enterText(fields.at(3), 'other@example.com');
    await tester.enterText(fields.at(4), 'Kochi Main');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Save'));
    await tester.pumpAndSettle();

    expect(repo.sent.single['first_name'], 'Anu');
    expect(repo.sent.single['last_name'], 'Tester');
    expect(repo.sent.single['branch_email'], 'kochi@example.com');
    expect(repo.sent.single['branch_email_confirm'], 'other@example.com');
    expect(repo.sent.single['branch_name'], 'Kochi Main');
    // The error sits under its own field.
    expect(find.text('The two branch emails do not match.'), findsOneWidget);
    expect(controller.needsProfile, isTrue);

    await tester.enterText(fields.at(3), 'kochi@example.com');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Save'));
    await tester.pumpAndSettle();

    expect(repo.sent, hasLength(2));
    expect(controller.needsProfile, isFalse);
  });

  testWidgets('shows a name error from the server under the name', (
    tester,
  ) async {
    final repo = _NameErrorRepo();
    final controller = AuthController(repository: repo);
    await controller.restoreSession();

    await tester.pumpWidget(
      ChangeNotifierProvider<AuthController>.value(
        value: controller,
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: const CompleteProfileScreen(editing: true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Your profile'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(1), '');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Save'));
    await tester.pumpAndSettle();

    expect(repo.sent.single['last_name'], '');
    expect(find.text('Last name is required.'), findsOneWidget);
    expect(find.text('Please correct the highlighted fields.'), findsOneWidget);
  });
}

class _NameErrorRepo extends _Repo {
  @override
  Future<AppUser> fetchProfile() async => _complete;

  @override
  Future<bool> profileRequired() async => false;

  @override
  Future<AppUser> updateProfile(Map<String, String> fields) async {
    sent.add(fields);
    throw const ApiException(
      message: 'Last name is required.',
      kind: ApiErrorKind.validation,
      statusCode: 400,
      fieldErrors: {'last_name': 'Last name is required.'},
    );
  }
}
