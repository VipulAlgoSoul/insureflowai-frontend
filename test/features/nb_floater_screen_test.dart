import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insureflowai/core/theme/app_theme.dart';
import 'package:insureflowai/features/calculator/data/calc_product.dart';
import 'package:insureflowai/features/calculator/data/calculator_repository.dart';
import 'package:insureflowai/features/calculator/nb_floater/domain/nb_floater_form.dart';
import 'package:insureflowai/features/calculator/nb_floater/presentation/nb_floater_screen.dart';
import 'package:provider/provider.dart';

import '../helpers/fake_calculator_repository.dart';

/// A trimmed copy of a real `calculate_nb_floater_premium` result.
Map<String, dynamic> _result({bool prePost = false}) => {
  'member_count': 2,
  'term_years': 1,
  'term_base_premium': 20000.0,
  'family_discount_pct': 5.0,
  'family_discount_amount': 1000.0,
  'long_term_discount_pct': 0.0,
  'long_term_discount_amount': 0.0,
  'cataract_cover': false,
  'cataract_term_total': 0.0,
  'gst': 0.0,
  'total_premium': prePost ? 20137.0 : 19000.0,
  'members': [
    {
      'age': 40,
      'rider_options': [
        {
          'code': 'pre_post',
          'label': 'Pre & Post Hospitalisation',
          'kind': 'premium',
          'note': '',
          'amount': 1137.0,
        },
      ],
      'riders_removed': [],
    },
    {'age': 38, 'rider_options': [], 'riders_removed': []},
  ],
  'policy_rider_options': [
    {
      'code': 'restoration',
      'label': 'Restoration of Sum Insured',
      'kind': 'premium',
      'note': '',
      'amount': 600.0,
    },
  ],
  'policy_riders_removed': [],
  'breakup': [
    {
      'code': 'base_0',
      'label': 'Proposer (Self), age 40: base premium',
      'kind': 'charge',
      'amount': 10000.0,
    },
    {
      'code': 'base_1',
      'label': 'Spouse, age 38: base premium',
      'kind': 'charge',
      'amount': 10000.0,
    },
    {
      'code': 'family_discount',
      'label': 'Family discount (2 members, 5%)',
      'kind': 'discount',
      'amount': 1000.0,
    },
    if (prePost)
      {
        'code': 'member_0_pre_post',
        'label': 'Pre & Post Hospitalisation · Proposer (Self)',
        'kind': 'charge',
        'amount': 1137.0,
      },
    {'code': 'gst', 'label': 'GST (nil)', 'kind': 'charge', 'amount': 0.0},
    {
      'code': 'total',
      'label': 'Total premium',
      'kind': 'total',
      'amount': prePost ? 20137.0 : 19000.0,
    },
  ],
};

/// Scrolls [finder] to the middle of the screen, clear of the premium bar.
Future<void> _centre(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      300,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pumpAndSettle();
}

Finder _field(String key) => find.descendant(
  of: find.byKey(ValueKey(key)),
  matching: find.byType(TextField),
);

void main() {
  testWidgets('prices two members, ticks a rider, shows the breakup, saves', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    final repo = FakeCalculatorRepository(
      onPrice: (product, payload) {
        final riders = payload['riders'] as List?;
        return Priced(_result(prePost: riders?.contains('pre_post') ?? false));
      },
      onSave:
          (product, payload) => const SavedQuote(
            id: 9,
            totalPremium: 20137,
            addedToCrm: false,
            message: 'Quote saved.',
          ),
    );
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
                              builder: (_) => const NbFloaterScreen(),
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

    // Nothing is sent with fewer than two members filled in.
    expect(find.text(NbFloaterConfig.minMembersMessage), findsOneWidget);
    expect(repo.priced, isEmpty);

    await _centre(tester, _field('m1-age'));
    await tester.enterText(_field('m1-age'), '40');
    await tester.pump(const Duration(milliseconds: 500));
    expect(repo.priced, isEmpty);
    await _centre(tester, _field('m2-age'));
    await tester.enterText(_field('m2-age'), '38');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(repo.priced, hasLength(1));
    final (product, sent) = repo.priced.single;
    expect(product, CalcProduct.nbFloater);
    expect(sent['age'], '40');
    expect(sent['familyMembers'], [
      {'relationship': 'spouse', 'name': '', 'age': '38'},
    ]);
    expect(find.text('₹19,000'), findsOneWidget);
    expect(find.text('Total premium · 2 members · 1 year'), findsOneWidget);

    // The server's rider menu appears on the proposer's card; tick it.
    final prePost = find.text('Pre & Post Hospitalisation');
    await _centre(tester, prePost);
    expect(find.text('₹1,137'), findsOneWidget);
    await tester.tap(prePost);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(repo.priced.last.$2['riders'], ['pre_post']);
    expect(find.text('₹20,137'), findsOneWidget);
    // The policy rider box is filled from the same answer.
    await _centre(tester, find.text('Restoration of Sum Insured'));
    expect(find.text('Restoration of Sum Insured'), findsOneWidget);

    // The estimate sheet: the lines and the year-by-year breakup.
    await tester.tap(find.text('Breakup'));
    await tester.pumpAndSettle();
    expect(find.text('Base premium'), findsOneWidget);
    expect(
      find.text('Pre & Post Hospitalisation · Proposer (Self)'),
      findsNWidgets(2),
    );
    expect(find.text('Year-by-year breakup'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    // Save: name and mobile first, then the priced payload with a token.
    final save = find.text('Save quote');
    await _centre(tester, save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(
      find.text('Please enter proposer name and mobile number.'),
      findsOneWidget,
    );
    expect(repo.saved, isEmpty);

    final fields = find.byType(TextField);
    final count = tester.widgetList(fields).length;
    await tester.enterText(fields.at(count - 3), 'Asha Menon');
    await tester.enterText(fields.at(count - 2), '9876543210');
    await _centre(tester, save);
    await tester.tap(save);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(repo.saved, hasLength(1));
    final saved = repo.saved.single.$2;
    expect(saved['proposer_name'], 'Asha Menon');
    expect(saved['mobile'], '9876543210');
    expect(saved['add_to_crm'], false);
    expect(saved['riders'], ['pre_post']);
    expect(saved['sumInsured'], '500000');
    expect(saved['save_token'], matches(RegExp(r'^[0-9a-f]{32}$')));
    expect(find.text('Quote saved'), findsOneWidget);
    await tester.tap(find.text('Done').last);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(NbFloaterScreen), findsNothing);
  });
}
