import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insureflowai/core/theme/app_theme.dart';
import 'package:insureflowai/features/auth/data/auth_repository.dart';
import 'package:insureflowai/features/auth/domain/app_user.dart';
import 'package:insureflowai/features/auth/presentation/auth_controller.dart';
import 'package:insureflowai/features/calculator/data/calc_product.dart';
import 'package:insureflowai/features/calculator/data/calculator_repository.dart';
import 'package:insureflowai/features/crm/data/crm_book.dart';
import 'package:insureflowai/features/crm/data/crm_store.dart';
import 'package:insureflowai/features/crm/domain/crm_lead.dart';
import 'package:insureflowai/features/crm/presentation/crm_screen.dart';
import 'package:insureflowai/features/subscriptions/domain/subscription_plan.dart';
import 'package:provider/provider.dart';
import 'package:sqlite3/sqlite3.dart';

import '../../helpers/fake_api_client.dart';

/// The store on plain in-memory SQLite: encryption is SQLCipher's job on
/// the phone (checked by CrmBook); the rows behave the same.
final _now = DateTime.utc(2026, 12, 20, 6);
final _today = DateTime(2026, 12, 20, 11);

CrmStore _store() => CrmStore(sqlite3.openInMemory());

CrmLeadFields _fields({
  String name = 'Ravi Kumar',
  String phone = '9876543210',
  DateTime? expiry,
  String product = 'motor',
}) => CrmLeadFields(
  clientName: name,
  phone: phone,
  productType: product,
  vehicleReg: 'kl07ab1234',
  premium: 12000,
  expiryDate: expiry,
);

QuoteContact _quote({
  String key = 'car:12',
  String name = 'Ravi Kumar',
  String mobile = '+91 98765 43210',
  String email = 'ravi@example.com',
}) => QuoteContact(
  quoteKey: key,
  name: name,
  mobile: mobile,
  email: email,
  vehicleReg: 'KL07AB1234',
  productType: 'motor',
  productLabel: 'Private Car',
  premium: 15400,
);

void main() {
  group('CrmStore', () {
    test('adds a New contact with a history line', () {
      final s = _store();
      final lead = s.add(_fields(), now: _now);
      expect(lead.status, CrmStatus.newLead);
      expect(lead.statusLabel, 'New');
      expect(lead.vehicleReg, 'KL07AB1234');
      expect(lead.premium, 12000);
      expect(lead.initials, 'RK');
      expect(lead.callLink, 'tel:9876543210');
      expect(lead.whatsappLink, startsWith('https://wa.me/919876543210?text='));
      expect(lead.activities.single.description, 'Contact added');
      expect(s.all().single.id, lead.id);
    });

    test('a +91 mobile is kept as its ten digits', () {
      final lead = _store().add(_fields(phone: '+91 98765-43210'), now: _now);
      expect(lead.phone, '9876543210');
    });

    test('status changes are logged once and unknown ones refused', () {
      final s = _store();
      final lead = s.add(_fields(), now: _now);
      s.setStatus(lead.id, CrmStatus.contacted, now: _now);
      final again = s.setStatus(lead.id, CrmStatus.contacted, now: _now)!;
      expect(again.status, CrmStatus.contacted);
      expect(again.activities.first.description, 'Status changed to Contacted');
      expect(again.activities, hasLength(2));
      expect(
        () => s.setStatus(lead.id, 'won', now: _now),
        throwsArgumentError,
      );
    });

    test('editing keeps the status and logs the edit', () {
      final s = _store();
      final lead = s.add(_fields(), now: _now);
      s.setStatus(lead.id, CrmStatus.interested, now: _now);
      final edited =
          s.update(lead.id, _fields(name: 'Ravi K Nair'), now: _now)!;
      expect(edited.clientName, 'Ravi K Nair');
      expect(edited.status, CrmStatus.interested);
      expect(edited.activities.first.description, 'Details edited');
      expect(s.update(999, _fields(), now: _now), isNull);
    });

    test('delete removes the contact and its history', () {
      final s = _store();
      final lead = s.add(_fields(), now: _now);
      s.delete(lead.id);
      expect(s.all(), isEmpty);
      expect(s.byId(lead.id), isNull);
    });

    test('clear removes every contact', () {
      final s = _store();
      s.add(_fields(), now: _now);
      s.add(_fields(name: 'Asha', phone: '9123456789'), now: _now);
      s.clear();
      expect(s.all(), isEmpty);
    });

    group('addFromQuote', () {
      test('makes a New contact from the quote', () {
        final s = _store();
        final (lead, created) = s.addFromQuote(_quote(), now: _now);
        expect(created, isTrue);
        expect(lead.clientName, 'Ravi Kumar');
        expect(lead.phone, '9876543210');
        expect(lead.email, 'ravi@example.com');
        expect(lead.premium, 15400);
        expect(lead.quoteKeys, ['car:12']);
        expect(lead.activities.first.description, 'Quote saved: Private Car');
      });

      test('the same phone fills only blank fields of the contact', () {
        final s = _store();
        final first = s.add(
          const CrmLeadFields(clientName: 'Ravi', phone: '9876543210'),
          now: _now,
        );
        final (lead, created) = s.addFromQuote(
          _quote(name: 'Someone Else'),
          now: _now,
        );
        expect(created, isFalse);
        expect(lead.id, first.id);
        expect(lead.clientName, 'Ravi');
        expect(lead.email, 'ravi@example.com');
        expect(lead.vehicleReg, 'KL07AB1234');
        expect(s.all(), hasLength(1));
      });

      test('the same quote added twice changes nothing', () {
        final s = _store();
        s.addFromQuote(_quote(), now: _now);
        final (lead, created) = s.addFromQuote(_quote(), now: _now);
        expect(created, isFalse);
        expect(lead.quoteKeys, ['car:12']);
        // "Contact added" and one "Quote saved".
        expect(lead.activities, hasLength(2));
      });

      test('another quote for the contact adds to its history', () {
        final s = _store();
        s.addFromQuote(_quote(), now: _now);
        final (lead, _) = s.addFromQuote(
          _quote(key: 'product:4', mobile: '9876543210'),
          now: _now,
        );
        expect(lead.quoteKeys, ['car:12', 'product:4']);
        expect(s.all(), hasLength(1));
      });
    });
  });

  group('CrmLeadFields.validate', () {
    test('needs a name and a phone of ten digits', () {
      expect(const CrmLeadFields(clientName: ' ').validate().keys, [
        'client_name',
        'phone',
      ]);
      expect(
        const CrmLeadFields(clientName: 'A', phone: '12345').validate(),
        {'phone': 'Enter a phone number of at least 10 digits.'},
      );
      expect(
        const CrmLeadFields(
          clientName: 'A',
          phone: '9876543210',
          email: 'not-an-email',
        ).validate().keys,
        ['email'],
      );
      expect(_fields().validate(), isEmpty);
    });
  });

  group('CrmSummary', () {
    test('works out the figures from the contacts', () {
      CrmLead lead(int id, String status, int? days) => CrmLead(
        id: id,
        clientName: 'C$id',
        status: status,
        expiryDate:
            days == null ? null : crmDay(_today).add(Duration(days: days)),
      );
      final s = CrmSummary.of([
        lead(1, CrmStatus.newLead, 3),
        lead(2, CrmStatus.converted, 5),
        lead(3, CrmStatus.contacted, 20),
        lead(4, CrmStatus.quoteSent, 45),
        lead(5, CrmStatus.newLead, -2),
        lead(6, CrmStatus.lost, null),
      ], _today);
      expect(s.kpis, {
        'total': 6,
        'new': 2,
        'contacted': 1,
        'quote_sent': 1,
        'renewal_due': 2,
      });
      expect(s.alerts, {'critical': 2, 'high': 1, 'medium': 1});
      expect(s.followUps.map((l) => l.id), [1]);
      expect(s.dueThisWeek, 2);
    });
  });

  group('Saving a quote with "Also add to my CRM"', () {
    FakeApiClient api() => FakeApiClient({
      'POST /calculator/private-car/save/':
          (_, __) => {
            'status': 'ok',
            'quote_id': 12,
            'total_premium': 15400,
            'message': 'Saved',
            'added_to_crm': false,
          },
      'POST /calculator/mediclaim/save/':
          (_, __) => {'status': 'ok', 'quote_id': 4, 'total_premium': 9000},
    });

    test('puts the customer into the CRM on this phone', () async {
      final store = _store();
      final repo = CalculatorRepository(
        client: api(),
        addToCrm: (c) async {
          store.addFromQuote(c, now: _now);
          return true;
        },
      );
      final quote = await repo.save(CalcProduct.privateCar, {
        'proposer_name': 'Ravi Kumar',
        'mobile': '9876543210',
        'email': '',
        'reg_no': 'kl07ab1234',
        'add_to_crm': true,
      });
      expect(quote.addedToCrm, isTrue);
      expect(quote.crmNote, contains('added to your CRM on this phone'));
      final lead = store.all().single;
      expect(lead.quoteKeys, ['car:12']);
      expect(lead.vehicleReg, 'KL07AB1234');
      expect(lead.productType, 'motor');
    });

    test('a health quote is a health contact under its product key', () {
      final c = quoteContactFor(
        CalcProduct.mediclaim,
        {'proposer_name': 'Asha', 'mobile': '9123456789'},
        const SavedQuote(
          id: 4,
          totalPremium: 9000,
          addedToCrm: false,
          message: '',
        ),
      );
      expect(c.quoteKey, 'product:4');
      expect(c.productType, 'health');
      expect(c.productLabel, 'Mediclaim');
    });

    test('every vehicle quote is the server car kind', () {
      const saved = SavedQuote(
        id: 7,
        totalPremium: 2100,
        addedToCrm: false,
        message: '',
      );
      final payload = {'proposer_name': 'Anil', 'mobile': '9000000001'};
      for (final p in [
        CalcProduct.twoWheeler,
        CalcProduct.commercial,
        CalcProduct.misc,
      ]) {
        expect(quoteContactFor(p, payload, saved).quoteKey, 'car:7');
      }
      expect(
        quoteContactFor(CalcProduct.commercial, payload, saved).productType,
        'commercial',
      );
    });

    test('a quote with no customer name is not added', () {
      expect(
        () => _store().addFromQuote(_quote(name: ' '), now: _now),
        throwsArgumentError,
      );
    });

    test('unticked, the CRM is left alone', () async {
      var calls = 0;
      final repo = CalculatorRepository(
        client: api(),
        addToCrm: (_) async {
          calls++;
          return true;
        },
      );
      final quote = await repo.save(CalcProduct.mediclaim, {
        'proposer_name': 'Asha',
        'mobile': '9123456789',
        'add_to_crm': false,
      });
      expect(calls, 0);
      expect(quote.addedToCrm, isFalse);
      expect(quote.crmNote, isEmpty);
    });

    test('a CRM failure keeps the saved quote and says so', () async {
      final repo = CalculatorRepository(
        client: api(),
        addToCrm: (_) async => throw StateError('no storage'),
      );
      final quote = await repo.save(CalcProduct.mediclaim, {
        'proposer_name': 'Asha',
        'mobile': '9123456789',
        'add_to_crm': true,
      });
      expect(quote.id, 4);
      expect(quote.crmFailed, isTrue);
      expect(quote.crmNote, contains('could not be added'));
    });
  });

  group('CrmScreen', () {
    late CrmStore store;

    setUp(() {
      store = _store();
      store.add(
        _fields(expiry: crmDay(_today).add(const Duration(days: 3))),
        now: _now,
      );
      store.add(
        _fields(name: 'Meera Das', phone: '9123456789', product: 'health'),
        now: _now,
      );
    });

    Future<void> pump(WidgetTester tester) async {
      final view = tester.view;
      view.physicalSize = const Size(420, 1600);
      view.devicePixelRatio = 1.0;
      addTearDown(view.reset);
      final auth = AuthController(repository: _Repo());
      await auth.restoreSession();
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthController>.value(value: auth),
            Provider<CrmBook>.value(value: _MemoryBook(store)),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: CrmScreen(clock: () => _today),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('shows the figures, the renewals strip and the ledger', (
      tester,
    ) async {
      await pump(tester);
      expect(find.text('Total Contacts'), findsOneWidget);
      expect(find.textContaining('1 renewals'), findsOneWidget);
      expect(find.text('Ravi Kumar'), findsOneWidget);
      expect(find.text('Meera Das'), findsOneWidget);
      expect(find.text('2 shown'), findsOneWidget);
      expect(find.textContaining('stored only on this phone'), findsOneWidget);
    });

    testWidgets('search filters on the phone', (tester) async {
      await pump(tester);
      await tester.enterText(find.byType(TextField).first, 'meera');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.text('Meera Das'), findsOneWidget);
      expect(find.text('Ravi Kumar'), findsNothing);

      await tester.enterText(find.byType(TextField).first, 'nobody');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.text('No matching leads'), findsOneWidget);
    });

    testWidgets('Add New Contact saves to the phone', (tester) async {
      await pump(tester);
      await tester.tap(find.text('Add New\nContact'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Save contact'));
      await tester.tap(find.text('Save contact'));
      await tester.pump();
      expect(find.text('Client name is required.'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Client name *'),
        'Anil Menon',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Phone *'),
        '9000000001',
      );
      await tester.ensureVisible(find.text('Save contact'));
      await tester.tap(find.text('Save contact'));
      await tester.pumpAndSettle();
      expect(find.text('Lead "Anil Menon" added.'), findsOneWidget);
      expect(store.all().map((l) => l.clientName), contains('Anil Menon'));
      expect(find.text('3 shown'), findsOneWidget);
    });

    testWidgets('a contact opens, changes status and shows its history', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(find.text('Ravi Kumar'));
      await tester.pumpAndSettle();
      expect(find.text('Delete lead'), findsOneWidget);
      expect(find.text('Contact added'), findsOneWidget);
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Contacted').last);
      await tester.pumpAndSettle();
      final ravi = store.all().firstWhere((l) => l.clientName == 'Ravi Kumar');
      expect(ravi.status, CrmStatus.contacted);
      expect(find.text('Status changed to Contacted'), findsOneWidget);
    });

    testWidgets('a contact can be edited', (tester) async {
      await pump(tester);
      await tester.tap(find.text('Meera Das'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Edit details'));
      await tester.tap(find.text('Edit details'));
      await tester.pumpAndSettle();
      expect(find.text('Edit Contact'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Client name *'),
        'Meera Das Nair',
      );
      await tester.ensureVisible(find.text('Save changes'));
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(find.text('Contact updated.'), findsOneWidget);
      expect(
        store.all().map((l) => l.clientName),
        contains('Meera Das Nair'),
      );
    });

    testWidgets('Delete all contacts empties the CRM on this phone', (
      tester,
    ) async {
      await pump(tester);
      await tester.ensureVisible(
        find.text('Delete all contacts from this phone'),
      );
      await tester.tap(find.text('Delete all contacts from this phone'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(store.all(), isEmpty);
      expect(find.text('Your CRM starts here'), findsOneWidget);
    });
  });
}

class _MemoryBook extends CrmBook {
  _MemoryBook(this.store);
  final CrmStore store;

  @override
  Future<CrmStore> storeFor(int userId) async => store;

  @override
  void close() {}
}

class _Repo implements AuthRepository {
  static const user = AppUser(
    id: 6,
    email: 'agent@example.com',
    firstName: 'Sample',
    lastName: 'Agent',
    role: UserRole.agent,
    plan: SubscriptionPlan.basic,
  );

  @override
  Future<bool> hasStoredSession() async => true;
  @override
  Future<AppUser> fetchProfile() async => user;
  @override
  Future<bool> profileRequired() async => false;
  @override
  Future<AppUser> updateProfile(Map<String, String> fields) async => user;
  @override
  Future<AppUser> signInWithGoogle(String firebaseIdToken) =>
      throw UnimplementedError();
  @override
  Future<void> signOut() async {}
}
