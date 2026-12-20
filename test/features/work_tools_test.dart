import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insureflowai/core/data/paged.dart';
import 'package:insureflowai/core/network/api_exception.dart';
import 'package:insureflowai/core/network/token_store.dart';
import 'package:insureflowai/core/theme/app_theme.dart';
import 'package:insureflowai/features/auth/data/auth_repository.dart';
import 'package:insureflowai/features/insuresnap/data/insuresnap_repository.dart';
import 'package:insureflowai/features/insuresnap/presentation/insuresnap_screen.dart';
import 'package:insureflowai/features/quotes/data/quotes_repository.dart';
import 'package:insureflowai/features/quotes/presentation/my_quotes_screen.dart';
import 'package:provider/provider.dart';

import '../helpers/fake_api_client.dart';

// Response bodies trimmed from the real endpoints (captured from the dev
// backend in a rolled-back transaction).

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
