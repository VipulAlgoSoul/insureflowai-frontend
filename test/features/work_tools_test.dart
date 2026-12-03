import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insureflowai/core/data/paged.dart';
import 'package:insureflowai/core/network/api_exception.dart';
import 'package:insureflowai/core/network/token_store.dart';
import 'package:insureflowai/core/theme/app_theme.dart';
import 'package:insureflowai/features/auth/data/auth_repository.dart';
import 'package:insureflowai/features/crm/data/crm_repository.dart';
import 'package:insureflowai/features/crm/presentation/crm_screen.dart';
import 'package:insureflowai/features/insuresnap/data/insuresnap_repository.dart';
import 'package:insureflowai/features/insuresnap/presentation/insuresnap_screen.dart';
import 'package:insureflowai/features/quotes/data/quotes_repository.dart';
import 'package:insureflowai/features/quotes/presentation/my_quotes_screen.dart';
import 'package:insureflowai/features/renewals/data/renewals_repository.dart';
import 'package:insureflowai/features/renewals/presentation/renewals_screen.dart';
import 'package:provider/provider.dart';

import '../helpers/fake_api_client.dart';

// Response bodies trimmed from the real endpoints (captured from the dev
// backend in a rolled-back transaction).

Map<String, dynamic> _lead({int id = 2, String status = 'new'}) => {
  'id': id,
  'client_name': 'Ravi Kumar',
  'phone': '9876543210',
  'email': null,
  'address': '',
  'product_type': 'motor',
  'product_label': 'Motor Insurance',
  'policy_ref': '',
  'vehicle_reg': 'KL07AB1234',
  'premium': '12000.00',
  'expiry_date': '2026-12-06',
  'status': status,
  'status_label': status == 'new' ? 'New' : 'Contacted',
  'notes': '',
  'initials': 'RK',
  'days_to_expiry': 3,
  'expiry_urgency': 'critical',
  'whatsapp_link': 'https://wa.me/919876543210?text=Hi',
  'call_link': 'tel:9876543210',
  'created_at': '2026-12-03T11:05:42+05:30',
  'updated_at': '2026-12-03T11:05:42+05:30',
};

const _choices = [
  {'value': 'new', 'label': 'New'},
  {'value': 'contacted', 'label': 'Contacted'},
];

Map<String, dynamic> _crmSummary() => {
  'kpis': {
    'total': 7,
    'new': 3,
    'contacted': 2,
    'quote_sent': 1,
    'renewal_due': 1,
  },
  'pipeline': [],
  'alerts': {'critical': 4, 'high': 0, 'medium': 0},
  'follow_ups': [_lead()],
  'status_choices': _choices,
  'product_choices': [
    {'value': 'motor', 'label': 'Motor Insurance'},
  ],
};

Map<String, dynamic> _quoteRow() => {
  'pk': 9,
  'kind': 'product',
  'name': 'Asha Nair',
  'mobile': '9876543210',
  'product': 'Mediclaim',
  'premium': '12000.00',
  'premium_period': '',
  'status': 'saved',
  'created_at': '2026-12-03T05:35:38+00:00',
  'initials': 'AN',
  'icon_kind': 'health',
  'agent_name': 'Test Agent',
};

Map<String, dynamic> _renewal({String status = 'pending'}) => {
  'id': 1,
  'client_name': 'Meena',
  'client_name_display': 'Meena',
  'policy_number': 'P-1',
  'expiry_date': '2026-12-08',
  'contact_number': '9876543210',
  'product_name': '',
  'registration_no': '',
  'status': status,
  'status_label': status == 'pending' ? 'Pending' : 'Contacted',
  'urgency': 'critical',
  'days_to_expiry': 5,
  'whatsapp_link': 'https://wa.me/919876543210?text=Hi',
  'call_link': 'tel:+919876543210',
  'sum_insured_display': '5,00,000',
  'net_premium_display': '0.00',
};

Map<String, dynamic> _renewalPage(Map<String, dynamic>? q) => {
  'kpis': {'total': 1, 'critical': 1, 'nearing': 0, 'sent': 0},
  'months': [
    {'value': '2026-12', 'label': "Dec '26"},
    {'value': '2027-01', 'label': "Jan '27"},
  ],
  'month': q?['month'] ?? '2026-12',
  'view': q?['view'] ?? '',
  'source_label': '',
  'empty_message': 'No renewal register available for this month',
  'status_choices': [
    {'value': 'pending', 'label': 'Pending'},
    {'value': 'contacted', 'label': 'Contacted'},
  ],
  'count': q?['month'] == '2027-01' ? 0 : 1,
  'page': 1,
  'num_pages': 1,
  'has_next': false,
  'results': q?['month'] == '2027-01' ? [] : [_renewal()],
};

Map<String, dynamic> _inspection() => {
  'id': 1,
  'registration_number': 'KL07AB1234',
  'customer_name': 'Jane',
  'customer_mobile': '9876543210',
  'customer_email': '',
  'vehicle_type': 'PC',
  'vehicle_type_label': 'Private Car',
  'status': 'requested',
  'status_label': 'Requested',
  'created_at': '2026-12-03T05:35:38+00:00',
  'token_expires': '2026-12-03T10:35:38+00:00',
  'link_expired': false,
  'photos_cleared': false,
  'created_by': 'Test Agent',
  'live': {'photo_count': 0},
};

Widget _host(Widget screen, List<Provider<Object>> providers) => MultiProvider(
  providers: providers,
  child: MaterialApp(theme: AppTheme.light(), home: screen),
);

class _MemoryTokens implements TokenStore {
  String? access = 'a';
  String? refresh = 'r';

  @override
  Future<void> clear() async => access = refresh = null;
  @override
  Future<bool> hasSession() async => refresh != null;
  @override
  Future<String?> readAccessToken() async => access;
  @override
  Future<String?> readRefreshToken() async => refresh;
  @override
  Future<void> save({required String access, required String refresh}) async {
    this.access = access;
    this.refresh = refresh;
  }

  @override
  Future<void> saveAccessToken(String access) async => this.access = access;
}

void main() {
  group('PageResult', () {
    test('reads the DRF shape and the web-page shape', () {
      final drf = PageResult.fromJson({
        'count': 30,
        'next': 'http://x/?page=2',
        'results': [
          {'id': 1},
        ],
      }, (j) => j['id'] as int);
      expect((drf.count, drf.hasNext), (30, true));
      expect(drf.items, [1]);

      final web = PageResult.fromJson({
        'count': 1,
        'has_next': false,
        'kpis': {'total': 1},
        'results': [
          {'id': 5},
        ],
      }, (j) => j['id'] as int);
      expect(web.hasNext, isFalse);
      expect(web.items, [5]);
      expect(web.extra['kpis'], {'total': 1});
    });
  });

  group('sign out', () {
    test('retires the refresh token on the server, then clears', () async {
      final api = FakeApiClient({'POST /auth/logout/': (_, __) => {}});
      final tokens = _MemoryTokens();
      await AuthRepository(client: api, tokenStore: tokens).signOut();
      expect(api.callsTo('POST', '/auth/logout/').single.$4, {'refresh': 'r'});
      expect(tokens.refresh, isNull);
    });

    test('still clears when the server cannot be reached', () async {
      final api = FakeApiClient({
        'POST /auth/logout/':
            (_, __) =>
                throw const ApiException(
                  message: 'offline',
                  kind: ApiErrorKind.network,
                ),
      });
      final tokens = _MemoryTokens();
      await AuthRepository(client: api, tokenStore: tokens).signOut();
      expect(tokens.refresh, isNull);
    });
  });

  group('CRM', () {
    late FakeApiClient api;

    setUp(() {
      api = FakeApiClient({
        'GET /crm/': (_, __) => _crmSummary(),
        'GET /crm/leads/':
            (q, _) => {
              'count': q?['q'] == 'nobody' ? 0 : 1,
              'next': null,
              'results': q?['q'] == 'nobody' ? [] : [_lead()],
            },
        'POST /crm/leads/':
            (_, body) => {
              ..._lead(id: 3),
              'client_name': (body as Map)['client_name'],
            },
        'GET /crm/leads/2/': (_, __) => {..._lead(), 'activities': []},
        'POST /crm/leads/2/status/': (_, __) => {},
      });
    });

    Widget screen() => _host(const CrmScreen(), [
      Provider<CrmRepository>.value(value: CrmRepository(client: api)),
    ]);

    testWidgets('shows the figures, the renewals strip and the ledger', (
      tester,
    ) async {
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();
      expect(find.text('Total Contacts'), findsOneWidget);
      expect(find.text('7'), findsOneWidget);
      expect(find.textContaining('4 renewals'), findsOneWidget);
      expect(find.text('Ravi Kumar'), findsOneWidget);
      expect(find.text('3 days left'), findsOneWidget);
      expect(find.text('1 shown'), findsOneWidget);
    });

    testWidgets('search reaches the server and an empty result says so', (
      tester,
    ) async {
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'nobody');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(api.callsTo('GET', '/crm/leads/').last.$3?['q'], 'nobody');
      expect(find.text('No matching leads'), findsOneWidget);
    });

    testWidgets('Add New Contact posts the form', (tester) async {
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add New\nContact'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Save contact'));
      await tester.tap(find.text('Save contact'));
      await tester.pump();
      expect(find.text('Client name is required.'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Client name *'),
        'Meera Das',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Phone *'),
        '9123456789',
      );
      await tester.ensureVisible(find.text('Save contact'));
      await tester.tap(find.text('Save contact'));
      await tester.pumpAndSettle();
      final body = api.callsTo('POST', '/crm/leads/').single.$4 as Map;
      expect(body['client_name'], 'Meera Das');
      expect(body['phone'], '9123456789');
      expect(body['product_type'], 'motor');
      expect(find.text('Lead "Meera Das" added.'), findsOneWidget);
    });

    testWidgets('a lead opens with its status control', (tester) async {
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ravi Kumar'));
      await tester.pumpAndSettle();
      expect(find.text('Delete lead'), findsOneWidget);
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Contacted').last);
      await tester.pumpAndSettle();
      expect(api.callsTo('POST', '/crm/leads/2/status/').single.$4, {
        'status': 'contacted',
      });
    });
  });

  group('My Quotes', () {
    late FakeApiClient api;

    setUp(() {
      api = FakeApiClient({
        'GET /quotes/':
            (_, __) => {
              'metrics': {
                'total': 1,
                'saved': 1,
                'sent': 0,
                'converted': 0,
                'lost': 0,
              },
              'pipeline': [
                {'label': 'Saved', 'count': 1, 'color': '#f59e0b', 'pct': 100},
              ],
              'activity': [],
              'status_choices': [
                {'value': 'saved', 'label': 'Saved'},
                {'value': 'sent', 'label': 'Sent'},
              ],
              'product_choices': [
                {'value': 'health', 'label': 'Health'},
              ],
            },
        'GET /quotes/list/':
            (_, __) => {
              'count': 1,
              'page': 1,
              'num_pages': 1,
              'has_next': false,
              'results': [_quoteRow()],
            },
        'GET /quotes/product/9/':
            (_, __) => {
              'pk': 9,
              'kind': 'product',
              'name': 'Asha Nair',
              'mobile': '9876543210',
              'product': 'Mediclaim',
              'status': 'saved',
              'total_premium': '12000.00',
              'created_at': '2026-12-03T05:35:38+00:00',
              'can_edit': true,
              'can_save_to_crm': false,
              'detail': {
                'risk_details': [
                  {'label': 'Age', 'value': '34'},
                ],
                'premium_summary': [
                  {'label': 'Net', 'value': '10000'},
                ],
                'addons': [],
              },
            },
        'POST /quotes/product/9/status/': (_, __) => {'status': 'sent'},
      });
    });

    testWidgets('lists quotes and changes a status from the detail', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(const MyQuotesScreen(), [
          Provider<QuotesRepository>.value(
            value: QuotesRepository(client: api),
          ),
        ]),
      );
      await tester.pumpAndSettle();
      expect(find.text('Total Quotations'), findsOneWidget);
      expect(find.text('Asha Nair'), findsOneWidget);
      expect(find.text('₹12,000'), findsOneWidget);
      expect(find.text('Quotation Pipeline'), findsOneWidget);

      await tester.tap(find.text('Asha Nair'));
      await tester.pumpAndSettle();
      expect(find.text('Risk details'), findsOneWidget);
      expect(find.text('34'), findsOneWidget);
      await tester.tap(find.text('Sent'));
      await tester.pumpAndSettle();
      expect(api.callsTo('POST', '/quotes/product/9/status/').single.$4, {
        'status': 'sent',
      });
      expect(find.text('Marked as Sent.'), findsOneWidget);
    });
  });

  group('Renewals', () {
    testWidgets('shows the month register and switches month', (tester) async {
      final api = FakeApiClient({
        'GET /renewals/': (q, _) => _renewalPage(q),
        'POST /renewals/1/status/':
            (_, __) => {
              'id': 1,
              'status': 'contacted',
              'status_label': 'Contacted',
            },
      });
      await tester.pumpWidget(
        _host(const RenewalsScreen(), [
          Provider<RenewalsRepository>.value(
            value: RenewalsRepository(client: api),
          ),
        ]),
      );
      await tester.pumpAndSettle();
      expect(find.text('Meena'), findsOneWidget);
      expect(find.text('5 days left'), findsOneWidget);
      expect(find.text("Dec '26 register · includes expired"), findsOneWidget);

      await tester.tap(find.text('Meena'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Contacted').last);
      await tester.pumpAndSettle();
      expect(api.callsTo('POST', '/renewals/1/status/').single.$4, {
        'status': 'contacted',
      });
      Navigator.of(tester.element(find.text('Status'))).pop();
      await tester.pumpAndSettle();

      await tester.tap(find.text("Jan '27"));
      await tester.pumpAndSettle();
      expect(api.callsTo('GET', '/renewals/').last.$3?['month'], '2027-01');
      expect(
        find.text('No renewal register available for this month'),
        findsOneWidget,
      );

      await tester.tap(find.text('Expired'));
      await tester.pumpAndSettle();
      expect(api.callsTo('GET', '/renewals/').last.$3?['view'], 'expired');
    });

    testWidgets('staff see the server refusal', (tester) async {
      final api = FakeApiClient({
        'GET /renewals/':
            (_, __) =>
                throw const ApiException(
                  message: 'Renewals in the app are for agents.',
                  kind: ApiErrorKind.forbidden,
                ),
      });
      await tester.pumpWidget(
        _host(const RenewalsScreen(), [
          Provider<RenewalsRepository>.value(
            value: RenewalsRepository(client: api),
          ),
        ]),
      );
      await tester.pumpAndSettle();
      expect(find.text('Renewals in the app are for agents.'), findsOneWidget);
    });
  });

  group('InsureSnap', () {
    testWidgets('lists inspections and creates one', (tester) async {
      final api = FakeApiClient({
        'GET /insuresnap/':
            (_, __) => {
              'kpis': {
                'total': 1,
                'pending_review': 0,
                'links_sent': 0,
                'photos_received': 0,
                'approved': 0,
                'rejected': 0,
              },
              'can_create': true,
              'link_creation_closed': false,
              'link_cutoff_message': 'Links can be created until 5:50 pm.',
              'vehicle_type_choices': [
                {'value': 'PC', 'label': 'Private Car'},
              ],
              'status_choices': [
                {'value': 'requested', 'label': 'Requested'},
              ],
              'count': 1,
              'page': 1,
              'num_pages': 1,
              'has_next': false,
              'results': [_inspection()],
            },
        'POST /insuresnap/': (_, __) => _inspection(),
        'GET /insuresnap/1/':
            (_, __) => {
              ..._inspection(),
              'upload_url': 'http://x/insuresnap/upload/abc/',
              'send_blocked_reason': null,
              'regenerate_blocked_reason': null,
              'can_cancel': true,
              'photos': [],
            },
      });
      await tester.pumpWidget(
        _host(const InsuresnapScreen(), [
          Provider<InsuresnapRepository>.value(
            value: InsuresnapRepository(client: api),
          ),
        ]),
      );
      await tester.pumpAndSettle();
      expect(find.text('Vehicle inspections'), findsOneWidget);
      expect(find.text('KL07AB1234'), findsOneWidget);

      await tester.tap(find.text('New inspection'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Customer name *'),
        'Jane',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Mobile *'),
        '9876543210',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Vehicle number *'),
        'kl07ab1234',
      );
      final typeField = find.byType(DropdownButtonFormField<String>);
      await tester.ensureVisible(typeField);
      await tester.pumpAndSettle();
      await tester.tap(typeField);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Private Car').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Create inspection'));
      await tester.tap(find.text('Create inspection'));
      await tester.pumpAndSettle();

      final body = api.callsTo('POST', '/insuresnap/').single.$4 as Map;
      expect(body['registration_number'], 'KL07AB1234');
      expect(body['vehicle_type'], 'PC');
      // Lands on the new inspection's detail.
      expect(find.text('Send link on WhatsApp'), findsOneWidget);
      expect(find.text('Cancel inspection'), findsOneWidget);
    });
  });
}
