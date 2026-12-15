import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insureflowai/core/config/app_config.dart';
import 'package:insureflowai/core/network/api_exception.dart';
import 'package:insureflowai/core/ocr/device_document_reader.dart';
import 'package:insureflowai/core/ocr/document_picker.dart';
import 'package:insureflowai/core/theme/app_theme.dart';
import 'package:insureflowai/features/lashwana_ai/data/lashwana_repository.dart';
import 'package:insureflowai/features/lashwana_ai/domain/lashwana_models.dart';
import 'package:insureflowai/features/lashwana_ai/domain/lashwana_strings.dart';
import 'package:insureflowai/features/lashwana_ai/presentation/lashwana_chat_panel.dart';
import 'package:insureflowai/features/lashwana_ai/presentation/lashwana_controller.dart';
import 'package:insureflowai/features/lashwana_ai/presentation/widgets/lashwana_brand.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_api_client.dart';

// Shapes as apps/lashwana_ai/api/views.py and services/chat.display return
// them. The server keeps no chat: each reply carries the next token.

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
  'role': 'assistant',
  'text': "Hi Lash, I'm LashwanaAI.",
  'cards': <Object>[],
  'suggestions': ['Calculate premium'],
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
  List<Map<String, dynamic>> Function(Object? body)? document,
}) {
  var turn = 0;
  return FakeApiClient({
    'GET ${AppConfig.lashwanaAccess}': (_, __) => access ?? _access(),
    'POST ${AppConfig.lashwanaStart}':
        (_, __) => {
          'status': 'ok',
          'conversation': 'tok-${turn++}',
          'messages': [_greeting()],
        },
    'POST ${AppConfig.lashwanaMessages}':
        (_, body) => {
          'status': 'ok',
          'messages':
              reply?.call(body) ??
              [
                {
                  'role': 'user',
                  'text': (body as Map)['text'],
                  'cards': <Object>[],
                  'suggestions': <Object>[],
                  'attachment': null,
                  'created_at': '',
                },
                {
                  'role': 'assistant',
                  'text': 'Total premium is **₹9,382.62**.',
                  'cards': [_premiumCard()],
                  'suggestions': ['Save as quote'],
                  'attachment': null,
                  'created_at': '',
                },
              ],
          'conversation': 'tok-${turn++}',
        },
    'POST ${AppConfig.lashwanaDocuments}':
        (_, body) => {
          'status': 'ok',
          'messages':
              document?.call(body) ??
              [
                {
                  'role': 'user',
                  'text': '',
                  'attachment': {
                    'name': (body as Map)['file_name'],
                    'pages': body['page_count'],
                    'read_by': body['source'],
                  },
                },
                {
                  'role': 'assistant',
                  'text':
                      "I've read it. This looks like a **policy schedule**.",
                  'cards': [
                    {
                      'type': 'document',
                      'file_name': body['file_name'],
                      'tags': [
                        {'label': 'Renewal due', 'tone': 'warning'},
                      ],
                      'rows': <Object>[],
                      'summary': '',
                    },
                  ],
                  'suggestions': ['Renew this policy'],
                },
              ],
          'conversation': 'tok-${turn++}',
        },
  });
}

const _policy = PickedDocument(
  name: 'policy.pdf',
  path: '/x/policy.pdf',
  size: 2048,
);

/// Reads nothing: answers with [results] in turn (a reading, or an exception
/// to throw), recording the password it was given each time.
class _FakeReader implements DocumentReader {
  _FakeReader(this.results);
  final List<Object> results;
  final passwords = <String?>[];

  @override
  Future<DeviceReading> read(
    PickedDocument doc, {
    String? password,
    int maxPages = 10,
    bool imagesIfUnread = false,
  }) async {
    passwords.add(password);
    final next = results.removeAt(0);
    if (next is Exception) throw next;
    return next as DeviceReading;
  }
}

class _FakePicker extends DocumentPicker {
  _FakePicker(this.doc);
  final PickedDocument? doc;

  @override
  Future<PickedDocument?> file() async => doc;

  @override
  Future<PickedDocument?> camera() async => doc;
}

DeviceReading _reading({String text = '', List<Uint8List> images = const []}) =>
    DeviceReading(
      text: text,
      source: images.isEmpty ? 'ocr' : 'vision',
      pageCount: 2,
      pagesRead: 2,
      pageImages: images,
    );

final _policyText = 'POLICY SCHEDULE MH12AB1234 ' * 5;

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
      final saved = m.cards.last as QuoteSavedCard;
      expect(saved.quoteId, 41);
      // An older (Private Car) card has no kind: it is a car quote.
      expect(saved.kind, 'car');
      expect(saved.product, 'Private Car');
    });

    test('health premium and saved cards carry their product', () {
      final premium =
          LashwanaCard.fromJson({
                'type': 'premium',
                'product': 'Arogya Sanjeevani',
                'group': 'health',
                'facts': [
                  {'label': 'Sum insured', 'value': '₹5,00,000'},
                ],
                'lines': [
                  {'label': 'Proposer', 'amount': 9000},
                  {'label': 'Spouse', 'amount': 8000},
                  {'label': 'Less: Floater discount', 'amount': -850},
                ],
                'addons': [],
                'net_premium': 16150,
                'gst': 0,
                'total_premium': 16150,
              })
              as PremiumCard;
      expect(premium.group, 'health');
      final sum = premium.lines.fold<double>(0, (a, l) => a + l.amount);
      expect(sum, closeTo(premium.netPremium, 0.01));

      final saved =
          LashwanaCard.fromJson({
                'type': 'quote_saved',
                'quote_id': 7,
                'quote_number': '#7',
                'customer_name': 'Ravi Kumar',
                'mobile': '9876543210',
                'total_premium': 16150,
                'product': 'Arogya Sanjeevani',
                'quote_kind': 'product',
                'icon_kind': 'health',
              })
              as QuoteSavedCard;
      expect(saved.kind, 'product');
      expect(saved.iconKind, 'health');
    });

    test('document card and attachment', () {
      final m = LashwanaMessage.fromJson({
        'role': 'user',
        'text': '',
        'attachment': {'name': 'policy.pdf', 'pages': 2, 'read_by': 'pdf_text'},
      });
      expect(m.isUser, isTrue);
      expect(m.attachment!.meta(), 'Document · 2 pages · read on this phone');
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
        'match_keys': {
          'policy_number': '76240131250100000001',
          'registration_number': 'MH12AB1234',
        },
      });
      card as DocumentCard;
      expect(card.policyNumber, '76240131250100000001');
      expect(card.registrationNumber, 'MH12AB1234');
      // A renewals list card is no longer sent; an old one is skipped.
      expect(LashwanaCard.fromJson({'type': 'renewals', 'items': []}), isNull);
    });
  });

  group('controller', () {
    test(
      'open checks access and starts; send carries the conversation token',
      () async {
        final api = _client();
        final c = LashwanaController(
          language: LashwanaLanguage.en,
          repository: LashwanaRepository(client: api),
        );
        await c.open(userId: 1);
        expect(c.view, LashwanaView.open);
        expect(c.messages.single.text, startsWith('Hi Lash'));
        expect(c.suggestions, ['Calculate premium']);

        await c.send('price my car');
        await c.send('thanks');
        expect(c.messages.map((m) => m.role), [
          LashwanaRole.assistant,
          LashwanaRole.user,
          LashwanaRole.assistant,
          LashwanaRole.user,
          LashwanaRole.assistant,
        ]);
        expect(c.messages.last.cards.single, isA<PremiumCard>());
        expect(c.minimisedLine, startsWith('Premium ready'));
        final sent = api.callsTo('POST', AppConfig.lashwanaMessages);
        // Each turn sends back the token the previous reply gave.
        expect(sent[0].$4, {'conversation': 'tok-0', 'language': 'en', 'text': 'price my car'});
        expect(sent[1].$4, {'conversation': 'tok-1', 'language': 'en', 'text': 'thanks'});
        // Local ids, all distinct.
        expect(c.messages.map((m) => m.id).toSet(), hasLength(5));
      },
    );

    test('a basic plan gets no chat, only the upgrade answer', () async {
      final api = _client(access: _access(allowed: false, upgrade: true));
      final c = LashwanaController(language: LashwanaLanguage.en, repository: LashwanaRepository(client: api));
      await c.open(userId: 1);
      expect(c.access!.upgradeRequired, isTrue);
      expect(api.callsTo('POST', AppConfig.lashwanaStart), isEmpty);
    });

    test(
      'a failed send removes the optimistic message and keeps the token',
      () async {
        var fail = true;
        final api = _client(
          reply: (body) {
            if (fail) {
              throw const ApiException(
                message: 'LashwanaAI is busy right now.',
                kind: ApiErrorKind.server,
                statusCode: 503,
              );
            }
            return const [];
          },
        );
        final c = LashwanaController(
          language: LashwanaLanguage.en,
          repository: LashwanaRepository(client: api),
        );
        await c.open(userId: 1);
        await c.send('hello');
        expect(c.messages, hasLength(1));
        expect(c.error, contains('busy'));
        expect(c.isBusy, isFalse);
        fail = false;
        await c.send('hello');
        expect(
          (api.callsTo('POST', AppConfig.lashwanaMessages).last.$4
              as Map)['conversation'],
          'tok-0',
        );
      },
    );

    test('an expired conversation (409) starts a fresh one', () async {
      final api = _client(
        reply:
            (_) =>
                throw const ApiException(
                  message: 'This chat has expired. Start a new one.',
                  kind: ApiErrorKind.unknown,
                  statusCode: 409,
                ),
      );
      final c = LashwanaController(language: LashwanaLanguage.en, repository: LashwanaRepository(client: api));
      await c.open(userId: 1);
      await c.send('hello');
      expect(api.callsTo('POST', AppConfig.lashwanaStart), hasLength(2));
      expect(c.messages.single.text, startsWith('Hi Lash'));
      expect(c.error, contains('expired'));
    });

    test('close only forgets: nothing to delete on the server', () async {
      final api = _client();
      final c = LashwanaController(language: LashwanaLanguage.en, repository: LashwanaRepository(client: api));
      await c.open(userId: 1);
      await c.send('hi');
      c.minimise();
      expect(c.view, LashwanaView.minimised);
      await c.close();
      expect(c.view, LashwanaView.closed);
      expect(c.messages, isEmpty);
      expect(api.calls.where((call) => call.$1 == 'DELETE'), isEmpty);

      await c.open(userId: 1);
      expect(api.callsTo('POST', AppConfig.lashwanaStart), hasLength(2));
      await c.send('hi');
      await c.open(userId: 2);
      expect(c.messages.where((m) => m.isUser), isEmpty);
    });
  });

  group('documents', () {
    test('read on the phone: only the text is sent, never the file', () async {
      final api = _client();
      final reader = _FakeReader([_reading(text: _policyText)]);
      final c = LashwanaController(
        language: LashwanaLanguage.en,
        repository: LashwanaRepository(client: api),
        reader: reader,
        picker: _FakePicker(_policy),
      );
      await c.open(userId: 1);
      await c.pickFile();

      final body =
          api.callsTo('POST', AppConfig.lashwanaDocuments).single.$4 as Map;
      expect(body['conversation'], 'tok-0');
      expect(body['file_name'], 'policy.pdf');
      expect(body['text'], _policyText);
      expect(body['source'], 'ocr');
      expect(body.containsKey('file'), isFalse);
      expect(body.containsKey('images'), isFalse);
      expect(
        c.messages[1].attachment!.meta(),
        'Document · 2 pages · read on this phone',
      );
      expect(c.messages.last.cards.single, isA<DocumentCard>());
    });

    test('personal details are taken out on the phone before sending', () async {
      final api = _client();
      const read =
          'POLICY SCHEDULE  Private Car  Registration No: MH12AB1234\n'
          'Insured Name: PRIYA DESHMUKH\nMobile: 9822012345\n'
          'Email: priya@example.com\nPolicy expiry 31/12/2026\n'
          'Vehicle of Anil Rao';
      final c = LashwanaController(
        language: LashwanaLanguage.en,
        repository: LashwanaRepository(client: api),
        reader: _FakeReader([_reading(text: read)]),
        picker: _FakePicker(_policy),
        clientNames: (userId) async => userId == 1 ? ['Anil Rao'] : const [],
      );
      await c.open(userId: 1);
      await c.pickFile();

      final body =
          api.callsTo('POST', AppConfig.lashwanaDocuments).single.$4 as Map;
      final sent = body['text'] as String;
      for (final gone in [
        'PRIYA',
        '9822012345',
        'priya@example.com',
        'Anil Rao',
      ]) {
        expect(sent, isNot(contains(gone)), reason: gone);
      }
      expect(sent, contains('MH12AB1234'));
      expect(sent, contains('Insured Name: [NAME]'));
      expect(
        c.messages[1].attachment!.meta(),
        'Document · 2 pages · read on this phone · personal details removed',
      );
      expect(c.messages[1].attachment!.removed, '2 names, 1 phone number, 1 email');
    });

    test('unreadable text: small page images are sent instead', () async {
      final api = _client();
      final c = LashwanaController(
        language: LashwanaLanguage.en,
        repository: LashwanaRepository(client: api),
        reader: _FakeReader([
          _reading(
            images: [
              Uint8List.fromList([1, 2, 3]),
            ],
          ),
        ]),
        picker: _FakePicker(_policy),
      );
      await c.open(userId: 1);
      await c.scanWithCamera();
      final body =
          api.callsTo('POST', AppConfig.lashwanaDocuments).single.$4 as Map;
      expect(body['images'], ['AQID']);
      expect(body['source'], 'vision');
    });

    test('nothing readable: an error and no call', () async {
      final api = _client();
      final c = LashwanaController(
        language: LashwanaLanguage.en,
        repository: LashwanaRepository(client: api),
        reader: _FakeReader([_reading(text: 'blur')]),
        picker: _FakePicker(_policy),
      );
      await c.open(userId: 1);
      await c.pickFile();
      expect(api.callsTo('POST', AppConfig.lashwanaDocuments), isEmpty);
      expect(c.error, contains('Not enough text'));
      expect(c.messages, hasLength(1));
    });

    test('a locked PDF asks for its password and reads again', () async {
      final api = _client();
      final reader = _FakeReader([
        const DocumentPasswordRequired(wrongPassword: false),
        _reading(text: _policyText),
      ]);
      final c = LashwanaController(
        language: LashwanaLanguage.en,
        repository: LashwanaRepository(client: api),
        reader: reader,
        picker: _FakePicker(_policy),
      );
      await c.open(userId: 1);
      await c.pickFile();
      expect(c.passwordRequest!.document.name, 'policy.pdf');
      expect(c.messages, hasLength(1));
      expect(api.callsTo('POST', AppConfig.lashwanaDocuments), isEmpty);

      await c.submitPassword('OCRT1991');
      expect(reader.passwords, [null, 'OCRT1991']);
      expect(c.passwordRequest, isNull);
      expect(api.callsTo('POST', AppConfig.lashwanaDocuments), hasLength(1));
    });

    test('over 10 MB is refused before reading', () async {
      final reader = _FakeReader([]);
      final c = LashwanaController(
        language: LashwanaLanguage.en,
        repository: LashwanaRepository(client: _client()),
        reader: reader,
        picker: _FakePicker(
          const PickedDocument(name: 'big.pdf', path: '/x', size: 11 << 20),
        ),
      );
      await c.open(userId: 1);
      await c.pickFile();
      expect(reader.passwords, isEmpty);
      expect(c.error, contains('10 MB'));
    });
  });

  group('panel', () {
    testWidgets('greeting, upload chips, then a premium card', (tester) async {
      final c = LashwanaController(
        language: LashwanaLanguage.en,
        repository: LashwanaRepository(client: _client()),
      );
      await c.open(userId: 1);
      await tester.pumpWidget(_host(c));
      await tester.pumpAndSettle();

      expect(find.text('LashwanaAI'), findsOneWidget);
      expect(find.text('Scan with camera'), findsOneWidget);
      expect(find.text('Upload a file'), findsOneWidget);
      expect(find.text('Calculate premium'), findsOneWidget);
      expect(find.text('TRY ASKING'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'price my car');
      await tester.tap(find.bySemanticsLabel('Send'));
      await tester.pumpAndSettle();

      expect(find.text('Total premium'), findsOneWidget);
      expect(find.text('₹9,382.62'), findsOneWidget);
      expect(find.text('Save as quote'), findsWidgets);
      expect(find.text('Scan with camera'), findsNothing);
    });

    testWidgets('the help button explains the chat and asks an example', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(430, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final api = _client();
      final c = LashwanaController(language: LashwanaLanguage.en, repository: LashwanaRepository(client: api));
      await c.open(userId: 1);
      await tester.pumpWidget(_host(c));
      await tester.pumpAndSettle();

      await tester.tap(find.bySemanticsLabel('How to use LashwanaAI'));
      await tester.pumpAndSettle();
      expect(find.text('How to use LashwanaAI'), findsOneWidget);
      expect(find.text('Calculate a premium'), findsOneWidget);
      final privacy = find.textContaining('taken out before anything is sent');
      await tester.scrollUntilVisible(
        privacy,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(privacy, findsOneWidget);

      final example = find.text('“What does Zero Dep cover?”');
      await tester.ensureVisible(example);
      await tester.pumpAndSettle();
      await tester.tap(example);
      await tester.pumpAndSettle();
      expect(find.text('How to use LashwanaAI'), findsNothing);
      final sent = api.callsTo('POST', AppConfig.lashwanaMessages).single.$4 as Map;
      expect(sent['text'], 'What does Zero Dep cover?');
    });

    testWidgets('a quote form fills in, then sends its values', (tester) async {
      final form = {
        'type': 'quote_form',
        'product': 'private_car',
        'title': 'Private Car premium',
        'submit_label': 'Calculate premium',
        'error': '',
        'values': {'cc': '1000', 'fuel_type': 'petrol'},
        'fields': [
          {
            'key': 'vehicle_status',
            'label': 'Car',
            'type': 'choice',
            'required': true,
            'options': [
              {'value': 'existing', 'label': 'Existing car'},
              {'value': 'brand_new', 'label': 'Brand new'},
            ],
          },
          {
            'key': 'cover_type',
            'label': 'Cover',
            'type': 'choice',
            'required': true,
            'options': [
              {
                'value': 'package',
                'label': 'Package · TP + OD',
                'when': {
                  'vehicle_status': ['existing'],
                },
              },
              {
                'value': 'bundled_plain',
                'label': 'Bundled Package',
                'when': {
                  'vehicle_status': ['brand_new'],
                },
              },
            ],
          },
          {
            'key': 'fuel_type',
            'label': 'Fuel',
            'type': 'choice',
            'required': true,
            'options': [
              {'value': 'petrol', 'label': 'Petrol'},
              {'value': 'diesel', 'label': 'Diesel'},
            ],
          },
          {
            'key': 'cc',
            'label': 'Engine',
            'type': 'number',
            'unit': 'cc',
            'required': true,
          },
          {
            'key': 'idv',
            'label': 'IDV',
            'type': 'money',
            'required': true,
            'show_if': {
              'cover_type': ['package'],
            },
          },
        ],
      };
      final api = _client(
        reply: (body) {
          final b = body as Map;
          if (b['form'] != null) {
            return [
              {
                'role': 'user',
                'text': 'Private Car: Existing car · Package',
                'cards': <Object>[],
              },
              {
                'role': 'assistant',
                'text': 'Total premium is **₹9,382.62**.',
                'cards': [_premiumCard()],
              },
            ];
          }
          return [
            {'role': 'user', 'text': b['text'], 'cards': <Object>[]},
            {
              'role': 'assistant',
              'text': 'Fill in the rest and tap Calculate premium.',
              'cards': [form],
            },
          ];
        },
      );
      final c = LashwanaController(language: LashwanaLanguage.en, repository: LashwanaRepository(client: api));
      await c.open(userId: 1);
      await tester.pumpWidget(_host(c));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '5 lakh 1000cc car');
      await tester.tap(find.bySemanticsLabel('Send'));
      await tester.pumpAndSettle();

      // Cover waits for the car; IDV waits for the cover.
      expect(find.text('Private Car premium'), findsOneWidget);
      expect(find.text('Package · TP + OD'), findsNothing);
      expect(find.text('IDV'), findsNothing);
      expect(find.textContaining('Still needed: Car'), findsOneWidget);
      final submit = find.byKey(const ValueKey('lashwana-form-submit'));
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);

      await tester.tap(find.text('Existing car'));
      await tester.pumpAndSettle();
      expect(find.text('Bundled Package'), findsNothing);
      await tester.tap(find.text('Package · TP + OD'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('lashwana-form-idv')),
        '500000',
      );
      await tester.pumpAndSettle();
      expect(find.text('₹5,00,000'), findsOneWidget);

      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();

      final sent =
          api.callsTo('POST', AppConfig.lashwanaMessages).last.$4 as Map;
      expect(sent['form'], {
        'product': 'private_car',
        'values': {
          'vehicle_status': 'existing',
          'cover_type': 'package',
          'fuel_type': 'petrol',
          'cc': '1000',
          'idv': '500000',
        },
      });
      expect(find.text('Sent', skipOffstage: false), findsOneWidget);
      expect(find.text('₹9,382.62'), findsOneWidget);
    });

    testWidgets('a form closes, reopens as left, or hands over to chat', (
      tester,
    ) async {
      final form = {
        'type': 'quote_form',
        'product': 'cancer_guard',
        'title': 'Cancer Guard premium',
        'error': '',
        'values': {'gender': 'female'},
        'fields': [
          {
            'key': 'gender',
            'label': 'Gender',
            'type': 'choice',
            'required': true,
            'options': [
              {'value': 'male', 'label': 'Male'},
              {'value': 'female', 'label': 'Female'},
            ],
          },
        ],
      };
      final api = _client(
        reply:
            (body) => [
              {
                'role': 'user',
                'text': (body as Map)['text'],
                'cards': <Object>[],
              },
              {
                'role': 'assistant',
                'text':
                    '${body['text']}'.startsWith("I'd rather")
                        ? 'Sure. What is their date of birth?'
                        : 'Fill this in.',
                'cards': [
                  if (!'${body['text']}'.startsWith("I'd rather")) form,
                ],
              },
            ],
      );
      final c = LashwanaController(language: LashwanaLanguage.en, repository: LashwanaRepository(client: api));
      await c.open(userId: 1);
      await tester.pumpWidget(_host(c));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'cancer guard');
      await tester.tap(find.bySemanticsLabel('Send'));
      await tester.pumpAndSettle();

      final submit = find.byKey(const ValueKey('lashwana-form-submit'));
      expect(submit, findsOneWidget);

      // Close folds it to one line; reopening shows it as it was left.
      await tester.tap(find.byKey(const ValueKey('lashwana-form-close')));
      await tester.pumpAndSettle();
      expect(submit, findsNothing);
      expect(find.text('Cancer Guard premium · Closed'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('lashwana-form-reopen')));
      await tester.pumpAndSettle();
      expect(submit, findsOneWidget);
      final female = find.ancestor(
        of: find.text('Female'),
        matching: find.byType(Material),
      );
      expect(tester.widget<Material>(female.first).color, LashwanaBrand.indigo);

      // "I'd rather chat" sends a message and folds the form away.
      await tester.tap(find.byKey(const ValueKey('lashwana-form-chat')));
      await tester.pumpAndSettle();
      final sent =
          api.callsTo('POST', AppConfig.lashwanaMessages).last.$4 as Map;
      expect(
        sent['text'],
        "I'd rather chat about this. "
        'Ask me the Cancer Guard questions one at a time.',
      );
      expect(sent['form'], isNull);
      expect(submit, findsNothing);
      expect(
        find.text('Cancer Guard premium · Answering in chat instead'),
        findsOneWidget,
      );
      expect(find.text('Sure. What is their date of birth?'), findsOneWidget);
    });

    testWidgets('a health form adds members and sends them as rows', (
      tester,
    ) async {
      final form = {
        'type': 'quote_form',
        'product': 'yuva_bharat',
        'title': 'Yuva Bharat premium',
        'error': '',
        'values': {
          'coverType': 'individual',
          'members': [
            {'role': 'proposer', 'age': '32'},
          ],
        },
        'fields': [
          {
            'key': 'coverType',
            'label': 'Cover',
            'type': 'choice',
            'required': true,
            'options': [
              {'value': 'floater', 'label': 'Floater'},
              {'value': 'individual', 'label': 'Individual'},
            ],
          },
          {
            'key': 'members',
            'label': 'Who is covered',
            'type': 'group',
            'item_label': 'Member',
            'add_label': 'Add member',
            'min': 1,
            'max': 6,
            'fields': [
              {
                'key': 'role',
                'label': 'Relationship',
                'type': 'choice',
                'required': true,
                'options': [
                  {'value': 'proposer', 'label': 'Proposer'},
                  {'value': 'child', 'label': 'Child'},
                ],
              },
              {
                'key': 'age',
                'label': 'Age',
                'type': 'number',
                'unit': 'years',
                'required': true,
              },
              {
                'key': 'sumInsured',
                'label': 'Sum insured',
                'type': 'choice',
                'required': true,
                'show_if': {
                  'coverType': ['individual'],
                },
                'options': [
                  {'value': '500000', 'label': '₹5 Lakh'},
                ],
              },
              {
                'key': 'heightCm',
                'label': 'Height',
                'type': 'number',
                'unit': 'cm',
                'required': true,
                'show_if': {
                  'role': ['proposer'],
                },
              },
            ],
          },
        ],
      };
      final api = _client(
        reply: (body) {
          final b = body as Map;
          return [
            {'role': 'user', 'text': b['text'] ?? 'Yuva', 'cards': <Object>[]},
            {
              'role': 'assistant',
              'text': b['form'] == null ? 'Fill this in.' : 'Priced.',
              'cards': [if (b['form'] == null) form],
            },
          ];
        },
      );
      final c = LashwanaController(language: LashwanaLanguage.en, repository: LashwanaRepository(client: api));
      await c.open(userId: 1);
      await tester.pumpWidget(_host(c));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'yuva premium');
      await tester.tap(find.bySemanticsLabel('Send'));
      await tester.pumpAndSettle();

      expect(find.text('Member 1'), findsOneWidget);
      expect(find.textContaining('Member 1: Sum insured'), findsOneWidget);

      Future<void> tapIn(String text) async {
        final target = find.text(text, skipOffstage: false).last;
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      Finder slot(String suffix) => find.byWidgetPredicate(
        (w) =>
            w is TextField &&
            w.key is ValueKey &&
            '${(w.key as ValueKey).value}'.endsWith(suffix),
        skipOffstage: false,
      );

      await tapIn('₹5 Lakh');
      await tester.ensureVisible(slot('.heightCm'));
      await tester.enterText(slot('.heightCm'), '170');
      await tester.pumpAndSettle();

      await tapIn('Add member');
      await tester.pumpAndSettle();
      expect(find.text('Member 2', skipOffstage: false), findsOneWidget);
      await tapIn('Child');
      // A child gets no adult questions.
      expect(find.text('Height', skipOffstage: false), findsOneWidget);
      await tester.ensureVisible(slot('.age').last);
      await tester.enterText(slot('.age').last, '4');
      await tester.pumpAndSettle();
      await tapIn('₹5 Lakh');

      final submit = find.byKey(const ValueKey('lashwana-form-submit'));
      await tester.ensureVisible(submit);
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(submit).onPressed, isNotNull);
      await tester.tap(submit);
      await tester.pumpAndSettle();

      final sent =
          api.callsTo('POST', AppConfig.lashwanaMessages).last.$4 as Map;
      expect(sent['form'], {
        'product': 'yuva_bharat',
        'values': {
          'coverType': 'individual',
          'members': [
            {
              'role': 'proposer',
              'age': '32',
              'sumInsured': '500000',
              'heightCm': '170',
            },
            {'role': 'child', 'age': '4', 'sumInsured': '500000'},
          ],
        },
      });
    });

    testWidgets('basic plan sees the upgrade panel and no composer', (
      tester,
    ) async {
      final c = LashwanaController(
        language: LashwanaLanguage.en,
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

  group('language', () {
    LashwanaController controller(FakeApiClient api) =>
        LashwanaController(repository: LashwanaRepository(client: api));
    String sentTo(FakeApiClient api, String path) =>
        (api.callsTo('POST', path).last.$4 as Map)['language'] as String;

    test('Malayalam unless chosen otherwise, and sent with each call', () async {
      SharedPreferences.setMockInitialValues({});
      final api = _client();
      final c = controller(api);
      await c.open(userId: 1);
      expect(c.language, LashwanaLanguage.ml);
      expect(sentTo(api, AppConfig.lashwanaStart), 'ml');
      await c.send('ഹലോ');
      expect(sentTo(api, AppConfig.lashwanaMessages), 'ml');
    });

    test('a new chat starts again in the chosen language; it is kept', () async {
      SharedPreferences.setMockInitialValues({});
      final api = _client();
      final c = controller(api);
      await c.open(userId: 1);
      await c.setLanguage(LashwanaLanguage.en);
      expect(api.callsTo('POST', AppConfig.lashwanaStart), hasLength(2));
      expect(sentTo(api, AppConfig.lashwanaStart), 'en');
      expect(c.messages, hasLength(1));

      final next = controller(_client());
      await next.open(userId: 1);
      expect(next.language, LashwanaLanguage.en);
    });

    test('switching mid-chat keeps the messages', () async {
      SharedPreferences.setMockInitialValues({});
      final api = _client();
      final c = controller(api);
      await c.open(userId: 1);
      await c.send('hi');
      final before = c.messages.length;
      await c.setLanguage(LashwanaLanguage.en);
      expect(c.messages, hasLength(before));
      expect(api.callsTo('POST', AppConfig.lashwanaStart), hasLength(1));
      await c.send('hi');
      expect(sentTo(api, AppConfig.lashwanaMessages), 'en');
    });

    test('errors made on the phone are in Malayalam', () async {
      final c = LashwanaController(
        language: LashwanaLanguage.ml,
        repository: LashwanaRepository(client: _client()),
        reader: _FakeReader([_reading(text: 'blur')]),
        picker: _FakePicker(_policy),
      );
      await c.open(userId: 1);
      await c.pickFile();
      expect(c.error, startsWith('ഈ രേഖയിൽ'));
    });

    for (final width in [320.0, 430.0]) {
      testWidgets('the switch changes the chat and its help at $width', (
        tester,
      ) async {
        SharedPreferences.setMockInitialValues({});
        tester.view.physicalSize = Size(width, 1600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final c = controller(_client());
        await c.open(userId: 1);
        await tester.pumpWidget(_host(c));
        await tester.pumpAndSettle();
        expect(find.text('ക്യാമറയിൽ സ്കാൻ ചെയ്യുക'), findsOneWidget);
        expect(find.text('Scan with camera'), findsNothing);

        await tester.tap(find.byIcon(Icons.help_outline));
        await tester.pumpAndSettle();
        expect(find.text('LashwanaAI എങ്ങനെ ഉപയോഗിക്കാം'), findsOneWidget);
        expect(find.text('പ്രീമിയം കണക്കാക്കാൻ'), findsOneWidget);
        await tester.tap(find.text('“പ്രീമിയം കണക്കാക്കുക”'));
        await tester.pumpAndSettle();
        expect(find.text('ആകെ പ്രീമിയം'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('lashwana-language')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('lashwana-language-en')));
        await tester.pumpAndSettle();
        expect(find.text('Total premium'), findsOneWidget);

        // A short pull springs back; a long one minimises, keeping the chat.
        final title = find.text('LashwanaAI');
        final top = tester.getTopLeft(title).dy;
        await tester.timedDrag(
          title,
          const Offset(0, 60),
          const Duration(seconds: 1),
        );
        await tester.pumpAndSettle();
        expect(c.view, LashwanaView.open);
        expect(tester.getTopLeft(title).dy, top);
        await tester.drag(title, const Offset(0, 250));
        await tester.pumpAndSettle();
        expect(c.view, LashwanaView.minimised);
        expect(c.hasConversation, isTrue);
      });
    }
  });
}
