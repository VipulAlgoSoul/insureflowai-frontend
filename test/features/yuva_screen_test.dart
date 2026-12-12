import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insureflowai/core/theme/app_theme.dart';
import 'package:insureflowai/features/calculator/data/calc_product.dart';
import 'package:insureflowai/features/calculator/data/calculator_repository.dart';
import 'package:insureflowai/features/calculator/yuva/presentation/yuva_screen.dart';
import 'package:provider/provider.dart';

/// A trimmed copy of a real `price_yuva_quote` result.
const _result = {
  'total_premium': 9113.0,
  'net_premium': 9113.0,
  'gst': 0.0,
  'term_years': 1,
  'instalments_in_first_year': 1,
  'first_year_instalment_amount': '9113.00',
  'members': [
    {'role': 'proposer', 'label': 'Proposer'},
  ],
  'breakdown': {
    'members': [
      {
        'role': 'proposer',
        'lines': [
          {
            'code': 'basic',
            'label': 'Basic premium',
            'kind': 'basic',
            'amount': 8000,
            'times': 1,
          },
          {
            'code': 'pre_post',
            'label': 'Pre & Post Hospitalisation',
            'kind': 'rider',
            'amount': 1113,
            'times': 1,
          },
        ],
      },
    ],
  },
};

class _FakeRepository implements CalculatorRepository {
  final priced = <Map<String, dynamic>>[];
  final saves = <Map<String, dynamic>>[];

  @override
  Future<PriceOutcome> price(
    CalcProduct product,
    Map<String, dynamic> payload,
  ) async {
    priced.add(payload);
    return const Priced(_result);
  }

  @override
  Future<SavedQuote> save(
    CalcProduct product,
    Map<String, dynamic> payload,
  ) async {
    saves.add(payload);
    return const SavedQuote(
      id: 7,
      totalPremium: 9113,
      addedToCrm: false,
      message: 'Quote saved. Total: ₹9,113',
    );
  }
}

/// Scrolls [finder] to the middle of the screen, clear of the premium bar.
Future<void> _centre(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    // Not built yet: the list builds lazily.
    await tester.scrollUntilVisible(
      finder,
      300,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('prices once the age is in, shows rider prices, saves', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    final repo = _FakeRepository();
    await tester.pumpWidget(
      Provider<CalculatorRepository>.value(
        value: repo,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder:
                (context) => Scaffold(
                  body: Center(
                    child: ElevatedButton(
                      onPressed:
                          () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const YuvaScreen(),
                            ),
                          ),
                      child: const Text('open'),
                    ),
                  ),
                ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    // Nothing is sent while the proposer has no age.
    expect(
      find.text("Enter the proposer's age to see the premium."),
      findsOneWidget,
    );
    expect(repo.priced, isEmpty);

    // The member card is below the policy section: scroll it into view.
    final age = find.descendant(
      of: find.byKey(const ValueKey('m1-age')),
      matching: find.byType(TextField),
    );
    await tester.scrollUntilVisible(
      age,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.enterText(age, '30');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(repo.priced, hasLength(1));
    expect((repo.priced.single['members'] as List).single['age'], 30);
    expect(find.text('₹9,113'), findsOneWidget);
    expect(find.text('One yearly payment of ₹9,113.'), findsOneWidget);

    // Tick a rider: re-priced, and its price shows on the card.
    final prePost = find.text('Pre & Post Hospitalisation');
    await _centre(tester, prePost);
    await tester.tap(prePost);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect((repo.priced.last['members'] as List).single['riders'], [
      'pre_post',
    ]);
    expect(find.text('₹1,113'), findsOneWidget);

    // The ledger.
    await tester.tap(find.text('Breakup'));
    await tester.pumpAndSettle();
    expect(find.text('Basic premium'), findsOneWidget);
    expect(find.text('GST — Exempt'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    // Save: name and mobile first, then a token rides along.
    final save = find.text('Save quote');
    await _centre(tester, save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(
      find.text('Please enter proposer name and mobile number.'),
      findsOneWidget,
    );
    expect(repo.saves, isEmpty);

    final fields = find.byType(TextField);
    final count = tester.widgetList(fields).length;
    await tester.enterText(fields.at(count - 3), 'Asha Menon');
    await tester.enterText(fields.at(count - 2), '9876543210');
    await _centre(tester, save);
    await tester.tap(save);
    // The button stays locked (spinning) after a save, so never settles.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(repo.saves, hasLength(1));
    final sent = repo.saves.single;
    expect(sent['proposer_name'], 'Asha Menon');
    expect(sent['mobile'], '9876543210');
    expect(sent['save_token'], matches(RegExp(r'^[0-9a-f]{32}$')));
    expect(find.text('Quote saved'), findsOneWidget);
    await tester.tap(find.text('Done').last);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(YuvaScreen), findsNothing);
  });
}
