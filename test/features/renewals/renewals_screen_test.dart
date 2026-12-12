import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insureflowai/core/theme/app_theme.dart';
import 'package:insureflowai/features/auth/data/auth_repository.dart';
import 'package:insureflowai/features/auth/domain/app_user.dart';
import 'package:insureflowai/features/auth/presentation/auth_controller.dart';
import 'package:insureflowai/features/renewals/data/renewal_register.dart';
import 'package:insureflowai/features/renewals/data/renewal_store.dart';
import 'package:insureflowai/features/renewals/domain/register_parser.dart';
import 'package:insureflowai/features/renewals/presentation/renewals_screen.dart';
import 'package:insureflowai/features/subscriptions/domain/subscription_plan.dart';
import 'package:provider/provider.dart';
import 'package:sqlite3/sqlite3.dart';

final _clock = DateTime(2026, 12, 11, 10);

AppUser _user(UserRole role) => AppUser(
  id: 6,
  email: 'agent@example.com',
  firstName: 'Sample',
  lastName: 'Agent',
  role: role,
  plan: SubscriptionPlan.basic,
  agentCode: 'AG12345678',
);

class _Repo implements AuthRepository {
  _Repo(this.user);
  final AppUser user;

  @override
  Future<bool> hasStoredSession() async => true;
  @override
  Future<AppUser> fetchProfile() async => user;
  @override
  Future<bool> profileRequired() async => false;
  @override
  Future<AppUser> updateProfile(Map<String, String> fields) async => user;
  @override
  Future<AppUser> signIn({required String email, required String password}) =>
      throw UnimplementedError();
  @override
  Future<AppUser> signInWithGoogle(String firebaseIdToken) =>
      throw UnimplementedError();
  @override
  Future<void> signOut() async {}
}

/// The register on in-memory SQLite (no SQLCipher on the test host).
class _MemoryRegister extends RenewalRegister {
  final store = RenewalStore(sqlite3.openInMemory());
  final opened = <int>[];

  @override
  Future<RenewalStore> storeFor(int userId) async {
    opened.add(userId);
    return store;
  }

  @override
  void close() {}
}

ParsedRenewal _policy(String policy, String name, int day) => ParsedRenewal(
  sourceRow: 1,
  policyNumber: policy,
  clientName: name,
  expiryDate: DateTime.utc(2026, 12, day),
  policyExpiryDate: DateTime.utc(2026, 12, day),
  odExpiryDate: null,
  contactNumber: '9000000001',
  productCode: 'PC',
  productName: 'Private Car',
  registrationNo: '',
  insuredCode: '',
  insuredPinCode: '',
  operatingOffice: '',
  sumInsuredPaise: 50000000,
  grossPremiumPaise: 1000000,
  gstPaise: 180000,
);

void _seedDecember(RenewalStore store) => store.replaceMonth(
  ParsedRegister(
    month: DateTime.utc(2026, 12),
    rows: [
      _policy('P-1', 'Meena Nair', 16),
      _policy('P-2', 'Ravi Menon', 30),
      _policy('P-0', 'Old Expired', 2),
    ],
    skipped: 0,
    warnings: const [],
    partyCode: 'AG12345678',
    partyName: '',
  ),
  fileName: 'dec.xlsx',
  now: _clock,
);

Future<_MemoryRegister> _pump(
  WidgetTester tester, {
  UserRole role = UserRole.agent,
  Future<PickedRegister?> Function()? pick,
  bool seed = true,
}) async {
  final register = _MemoryRegister();
  if (seed) _seedDecember(register.store);
  final auth = AuthController(repository: _Repo(_user(role)));
  await auth.restoreSession();
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthController>.value(value: auth),
        Provider<RenewalRegister>.value(value: register),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        home: RenewalsScreen(
          clock: () => _clock,
          pickFile: pick ?? () async => null,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return register;
}

/// Lets the import's background isolate run, then settles the UI.
Future<void> _waitForImport(WidgetTester tester) async {
  for (var i = 0; i < 50; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    await tester.pump();
    if (find.text('Importing…').evaluate().isEmpty) break;
  }
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = const Size(420, 2400);
    view.devicePixelRatio = 1.0;
    addTearDown(() {
      view.resetPhysicalSize();
      view.resetDevicePixelRatio();
    });
  });

  testWidgets('shows this month from the phone, soonest first', (tester) async {
    final register = await _pump(tester);
    expect(register.opened, [6]);
    expect(find.text('On this phone only'), findsOneWidget);
    expect(find.text('Imported 11 Dec · 3 policies'), findsOneWidget);
    expect(find.text("Dec '26 register · includes expired"), findsOneWidget);
    expect(find.text('5 days left'), findsOneWidget);
    expect(find.text('2 results'), findsOneWidget);
    final meena = tester.getTopLeft(find.text('Meena Nair')).dy;
    final ravi = tester.getTopLeft(find.text('Ravi Menon')).dy;
    expect(meena, lessThan(ravi));
    expect(find.text('Old Expired'), findsNothing);

    await tester.tap(find.text('Expired'));
    await tester.pumpAndSettle();
    expect(find.text('Old Expired'), findsOneWidget);
    expect(find.text('Expired 9 days ago'), findsOneWidget);

    await tester.tap(find.text("Jan '27"));
    await tester.pumpAndSettle();
    expect(
      find.textContaining("No register imported for Jan '27."),
      findsOneWidget,
    );
  });

  testWidgets('a status change is saved on the phone', (tester) async {
    final register = await _pump(tester);
    await tester.tap(find.text('Meena Nair'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Approved').last);
    await tester.pumpAndSettle();
    expect(find.text('Meena Nair marked as Approved.'), findsOneWidget);
    final saved = register.store
        .month('2026-12')
        .firstWhere((r) => r.policyNumber == 'P-1');
    expect(saved.status, 'approved');
  });

  testWidgets('imports a month\'s report and shows it', (tester) async {
    final bytes =
        File('test/fixtures/renewals/agent_register_jan_2027.xlsx').readAsBytesSync();
    final register = await _pump(
      tester,
      pick: () async => (name: 'jan.xlsx', bytes: bytes),
    );
    await tester.tap(find.text('Import Excel register'));
    await _waitForImport(tester);
    expect(
      find.text("Jan '27 register imported: 4 policies (4 new)."),
      findsOneWidget,
    );
    expect(register.store.month('2027-01'), hasLength(4));
    expect(find.text('Arun Test'), findsOneWidget); // "Mr." dropped
    expect(find.text('4 results'), findsOneWidget);
  });

  testWidgets('another agent\'s report is refused and nothing changes', (
    tester,
  ) async {
    final bytes =
        File('test/fixtures/renewals/agent_register_jan_2027.xlsx').readAsBytesSync();
    final auth = AuthController(
      repository: _Repo(
        AppUser(
          id: 7,
          email: 'other@example.com',
          firstName: 'Other',
          lastName: 'Agent',
          role: UserRole.agent,
          plan: SubscriptionPlan.basic,
          agentCode: 'AG87654321',
        ),
      ),
    );
    await auth.restoreSession();
    final register = _MemoryRegister();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthController>.value(value: auth),
          Provider<RenewalRegister>.value(value: register),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: RenewalsScreen(
            clock: () => _clock,
            pickFile: () async => (name: 'jan.xlsx', bytes: bytes),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Import Excel register'));
    await _waitForImport(tester);
    expect(
      find.text('Agent file Party Code does not match the logged-in Agent.'),
      findsOneWidget,
    );
    expect(register.store.all(), isEmpty);
  });

  testWidgets('staff are told renewals are for agents', (tester) async {
    final register = await _pump(tester, role: UserRole.staff, seed: false);
    expect(find.text('For agents'), findsOneWidget);
    expect(register.opened, isEmpty);
  });
}
