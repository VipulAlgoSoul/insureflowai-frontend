import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insureflowai/core/theme/app_theme.dart';
import 'package:insureflowai/features/subscriptions/domain/usage_allowance.dart';
import 'package:insureflowai/features/subscriptions/presentation/allowance_meter.dart';

/// The shape `GET /subscriptions/usage/` sends as `usage.allowance`.
UsageAllowance _allowance({
  String tokenState = 'ok',
  int tokenPercent = 40,
  String documentState = 'ok',
  String quoteState = 'ok',
}) => UsageAllowance.fromJson({
  'month': '2026-12',
  'resets_on': '2027-01-01',
  'items': {
    'ai_input_tokens': {
      'label': 'LashwanaAI input tokens',
      'used': tokenPercent * 900,
      'allowed': 90000,
      'percent': tokenPercent,
      'state': tokenState,
    },
    'ai_output_tokens': {
      'label': 'LashwanaAI output tokens',
      'used': 100,
      'allowed': 90000,
      'percent': 0,
      'state': 'ok',
    },
    'documents': {
      'label': 'LashwanaAI documents',
      'used': documentState == 'exhausted' ? 20 : 3,
      'allowed': 20,
      'percent': documentState == 'exhausted' ? 100 : 15,
      'state': documentState,
    },
    'quotes': {
      'label': 'Quotes',
      'used': 4,
      'allowed': null,
      'percent': null,
      'state': quoteState,
    },
  },
});

void main() {
  group('allowanceStatusLine', () {
    test('says nothing while everything is fine', () {
      expect(allowanceStatusLine(_allowance()), isNull);
    });

    test('states when LashwanaAI is paused, with the reset day', () {
      expect(
        allowanceStatusLine(
          _allowance(tokenState: 'exhausted', tokenPercent: 100),
        ),
        'LashwanaAI is paused until 1 Jan.',
      );
    });

    test('states the share used at the warning level', () {
      expect(
        allowanceStatusLine(_allowance(tokenState: 'warning', tokenPercent: 85)),
        "You have used 85% of this month's LashwanaAI allowance.",
      );
    });

    test('joins several facts and never asks to upgrade', () {
      final line = allowanceStatusLine(
        _allowance(
          tokenState: 'exhausted',
          tokenPercent: 100,
          documentState: 'exhausted',
        ),
      )!;
      expect(line, contains('LashwanaAI is paused until 1 Jan.'));
      expect(line, contains('Document uploads to LashwanaAI are paused'));
      expect(line.toLowerCase(), isNot(contains('upgrade')));
    });
  });

  testWidgets('meters show percent, used up and unlimited', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: AllowanceMeters(
            allowance: _allowance(documentState: 'exhausted'),
          ),
        ),
      ),
    );

    expect(find.text('LashwanaAI'), findsOneWidget);
    expect(find.text('40%'), findsOneWidget);
    expect(find.text('In 36K/90K · Out 100/90K tokens'), findsOneWidget);
    expect(find.text('Used up'), findsOneWidget); // documents
    expect(find.text('Unlimited'), findsOneWidget); // quotes
    expect(find.text('4 used'), findsOneWidget);
  });
}
