import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insureflowai/core/config/app_config.dart';
import 'package:insureflowai/core/network/api_exception.dart';
import 'package:insureflowai/core/theme/app_theme.dart';
import 'package:insureflowai/features/lashwana_ai/data/lashwana_repository.dart';
import 'package:insureflowai/features/lashwana_ai/domain/lashwana_models.dart';
import 'package:insureflowai/features/lashwana_ai/presentation/lashwana_chat_panel.dart';
import 'package:insureflowai/features/lashwana_ai/presentation/lashwana_controller.dart';
import 'package:provider/provider.dart';

import '../helpers/fake_api_client.dart';

// Shapes as apps/lashwana_ai/services/chat.serialize and tools.py return them.
const _sid = '6f1c2a8e-0000-4000-8000-000000000001';

Map<String, dynamic> _access({bool allowed = true, bool upgrade = false}) => {
  'allowed': allowed,
  'reason': allowed ? 'plan' : 'plan_not_entitled',
  'message':
      allowed
          ? ''
          : 'LashwanaAI is included in the Pro and Pro+ plans. Upgrade to use it.',
  'plan': allowed ? 'pro' : 'basic',
  'upgrade_required': upgrade,
  'configured': true,
};

Map<String, dynamic> _greeting() => {
  'id': 1,
  'role': 'assistant',
  'text': "Hi Lash, I'm LashwanaAI.",
  'cards': <Object>[],
  'suggestions': ['Calculate a Private Car premium'],
  'attachment': null,
  'created_at': '2026-12-04T10:00:00+05:30',
};

Map<String, dynamic> _premiumCard() => {
  'type': 'premium',
  'product': 'Private Car',
  'facts': [
    {'label': 'Cover', 'value': 'Enhancement'},
    {'label': 'IDV', 'value': '₹5,00,000'},
  ],
  'lines': [
    {
      'label': 'Own damage incl. add-ons (after NCB & discount)',
      'amount': 4160.37,
    },
    {'label': 'Third party', 'amount': 3416.0},
    {'label': 'PA owner-driver', 'amount': 325.0},
    {'label': 'LL paid driver', 'amount': 50.0},
  ],
  'addons': [
    {'label': 'Nil Depreciation', 'amount': 1500.0},
  ],
  'addons_included_in': 'od_premium',
  'net_premium': 7951.37,
  'gst': 1431.25,
  'total_premium': 9382.62,
  'actions': ['Save as quote'],
};

FakeApiClient _client({
  Map<String, dynamic>? access,
  List<Map<String, dynamic>> Function(Object? body)? reply,
}) => FakeApiClient({
  'GET ${AppConfig.lashwanaAccess}': (_, __) => access ?? _access(),
  'POST ${AppConfig.lashwanaSessions}':
      (_, __) => {
        'status': 'ok',
        'session': {'id': _sid, 'title': '', 'updated_at': ''},
        'messages': [_greeting()],
      },
  'POST ${AppConfig.lashwanaMessages(_sid)}':
      (_, body) => {
        'status': 'ok',
        'messages':
            reply?.call(body) ??
            [
              {
                'id': 2,
                'role': 'user',
                'text': (body as Map)['text'],
                'cards': <Object>[],
                'suggestions': <Object>[],
                'attachment': null,
                'created_at': '',
              },
              {
                'id': 5,
                'role': 'assistant',
                'text': 'Total premium is **₹9,382.62**.',
                'cards': [_premiumCard()],
                'suggestions': ['Save as quote'],
                'attachment': null,
                'created_at': '',
              },
            ],
      },
  'DELETE ${AppConfig.lashwanaSession(_sid)}': (_, __) => const {},
});

Widget _host(LashwanaController c) => ChangeNotifierProvider.value(
  value: c,
  child: MaterialApp(
    theme: AppTheme.light(),
    home: const Scaffold(body: LashwanaChatPanel()),
  ),
);

void main() {
  group('models', () {
    test('cards parse by type and unknown types are skipped', () {
      final m = LashwanaMessage.fromJson({
        ..._greeting(),
        'cards': [
          _premiumCard(),
          {'type': 'something_new'},
          {
            'type': 'quote_saved',
            'quote_id': 41,
            'quote_number': 'IFA-PC-0041',
            'customer_name': 'Ravi Kumar',
            'mobile': '9876543210',
            'total_premium': 9382.62,
          },
        ],
      });
      expect(m.cards, hasLength(2));
      final premium = m.cards.first as PremiumCard;
      // The card's lines add up to its own net premium (add-ons are inside OD).
      final sum = premium.lines.fold<double>(0, (a, l) => a + l.amount);
      expect(sum, closeTo(premium.netPremium, 0.01));
      expect((m.cards.last as QuoteSavedCard).quoteId, 41);
    });

    test('document card and attachment', () {
      final m = LashwanaMessage.fromJson({
        'id': 3,
        'role': 'user',
        'text': '',
        'attachment': {'name': 'policy.pdf', 'pages': 2, 'read_by': 'pdf_text'},
      });
      expect(m.isUser, isTrue);
      expect(m.attachment!.meta, 'Document · 2 pages');
      final card = LashwanaCard.fromJson({
        'type': 'document',
        'file_name': 'policy.pdf',
        'tags': [
          {'label': 'Renewal due', 'tone': 'warning'},
        ],
        'rows': [
          {'label': 'Reg. no.', 'value': 'MH12AB1234'},
        ],
        'summary': 'A private car policy.',
        'renewal_match': {'client_name': 'Ravi Kumar'},
      });
      expect((card as DocumentCard).renewalClient, 'Ravi Kumar');
    });
  });

  group('controller', () {
    test(
      'open checks access, starts a session; send appends the reply',
      () async {
        final api = _client();
        final c = LashwanaController(
          repository: LashwanaRepository(client: api),
        );
        await c.open(userId: 1);
        expect(c.view, LashwanaView.open);
        expect(c.messages.single.text, startsWith('Hi Lash'));
        expect(c.suggestions, ['Calculate a Private Car premium']);

        await c.send('price my car');
        expect(c.messages.map((m) => m.role), [
          LashwanaRole.assistant,
          LashwanaRole.user,
          LashwanaRole.assistant,
        ]);
        expect(c.messages.last.cards.single, isA<PremiumCard>());
        expect(c.minimisedLine, startsWith('Premium ready'));
        expect(
          api.callsTo('POST', AppConfig.lashwanaMessages(_sid)).single.$4,
          {'text': 'price my car'},
        );
      },
    );

    test('a basic plan gets no session, only the upgrade answer', () async {
      final api = _client(access: _access(allowed: false, upgrade: true));
      final c = LashwanaController(repository: LashwanaRepository(client: api));
      await c.open(userId: 1);
      expect(c.access!.upgradeRequired, isTrue);
      expect(api.callsTo('POST', AppConfig.lashwanaSessions), isEmpty);
    });

    test(
      'a failed send removes the optimistic message and shows the error',
      () async {
        final api = _client(
          reply:
              (_) =>
                  throw const ApiException(
                    message: 'LashwanaAI is busy right now.',
                    kind: ApiErrorKind.server,
                    statusCode: 503,
                  ),
        );
        final c = LashwanaController(
          repository: LashwanaRepository(client: api),
        );
        await c.open(userId: 1);
        await c.send('hello');
        expect(c.messages, hasLength(1));
        expect(c.error, contains('busy'));
        expect(c.isBusy, isFalse);
      },
    );

    test(
      'close deletes the chat on the server; another user starts clean',
      () async {
        final api = _client();
        final c = LashwanaController(
          repository: LashwanaRepository(client: api),
        );
        await c.open(userId: 1);
        c.minimise();
        expect(c.view, LashwanaView.minimised);
        await c.close();
        expect(c.view, LashwanaView.closed);
        expect(
          api.callsTo('DELETE', AppConfig.lashwanaSession(_sid)),
          hasLength(1),
        );

        await c.open(userId: 1);
        await c.send('hi');
        await c.open(userId: 2);
        expect(c.messages.where((m) => m.isUser), isEmpty);
      },
    );
  });

  group('panel', () {
    testWidgets('greeting, upload chips, then a premium card', (tester) async {
      final c = LashwanaController(
        repository: LashwanaRepository(client: _client()),
      );
      await c.open(userId: 1);
      await tester.pumpWidget(_host(c));
      await tester.pumpAndSettle();

      expect(find.text('LashwanaAI'), findsOneWidget);
      expect(find.text('Scan with camera'), findsOneWidget);
      expect(find.text('Upload from files'), findsOneWidget);
      expect(find.text('Calculate a Private Car premium'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'price my car');
      await tester.tap(find.bySemanticsLabel('Send'));
      await tester.pumpAndSettle();

      expect(find.text('Total premium'), findsOneWidget);
      expect(find.text('₹9,382.62'), findsOneWidget);
      expect(find.text('Save as quote'), findsWidgets);
      expect(find.text('Scan with camera'), findsNothing);
    });

    testWidgets('basic plan sees the upgrade panel and no composer', (
      tester,
    ) async {
      final c = LashwanaController(
        repository: LashwanaRepository(
          client: _client(access: _access(allowed: false, upgrade: true)),
        ),
      );
      await c.open(userId: 1);
      await tester.pumpWidget(_host(c));
      await tester.pumpAndSettle();

      expect(find.text('LashwanaAI is a premium feature'), findsOneWidget);
      expect(find.text('See plans'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    });
  });
}
