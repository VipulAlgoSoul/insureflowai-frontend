import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insureflowai/core/theme/app_theme.dart';
import 'package:insureflowai/features/calculator/ashakiran/presentation/ashakiran_screen.dart';
import 'package:insureflowai/features/calculator/data/calc_product.dart';
import 'package:insureflowai/features/calculator/data/calculator_repository.dart';
import 'package:provider/provider.dart';

import '../helpers/fake_calculator_repository.dart';

const _noGirl =
    'New India Asha Kiran is only for families with a girl child: add a '
    'Daughter, with gender Female.';

/// A trimmed copy of a real `calculate_asha_kiran_premium` result, with
/// Critical Illness on the proposer when [ci] is true.
Map<String, dynamic> _result({required bool ci}) => {
  'member_count': 2,
  'total_base': 11682.0,
  'gst': 0.0,
  'total_premium': ci ? 11672.0 : 11291.0,
  'primary_member_index': 0,
  'members': [
    {
      'age': 40,
      'rider_options': [
        {
          'code': 'critical_illness',
          'label': 'Critical Illness',
          'kind': 'premium',
          'note': '',
          'amount': 381.0,
        },
      ],
      'riders_removed': [],
    },
    {
      'age': 10,
      'rider_options': [
        {
          'code': 'pre_post',
          'label': 'Pre & Post Hospitalisation',
          'kind': 'premium',
          'note': '',
          'amount': 39.0,
        },
      ],
      'riders_removed': [],
    },
  ],
  'breakup': [
    {
      'code': 'base_0',
      'label': 'Proposer (Self), age 40 · ₹5 Lakh',
      'kind': 'charge',
      'amount': 10901.0,
    },
    {
      'code': 'base_1',
      'label': 'Daughter, age 10 · ₹5 Lakh',
      'kind': 'charge',
      'amount': 781.0,
    },
    {
      'code': 'total_base',
      'label': 'Total base premium',
      'kind': 'subtotal',
      'amount': 11682.0,
    },
    {
      'code': 'girl_child_1',
      'label': 'Girl child discount · Daughter (50%)',
      'kind': 'discount',
      'amount': 391.0,
    },
    if (ci)
      {
        'code': 'member_0_critical_illness',
        'label': 'Critical Illness · Proposer (Self)',
        'kind': 'charge',
        'amount': 381.0,
      },
    {'code': 'gst', 'label': 'GST (nil)', 'kind': 'charge', 'amount': 0.0},
    {
      'code': 'total',
      'label': 'Total premium',
      'kind': 'total',
      'amount': ci ? 11672.0 : 11291.0,
    },
  ],
  'policy_rider_options': [],
  'policy_riders_removed': [],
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
  testWidgets('refused without a girl child, priced, riders, breakup, save', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    final repo = FakeCalculatorRepository(
      onPrice: (product, p) {
        expect(product, CalcProduct.ashakiran);
        final family = p['familyMembers'] as List;
        if (!(family.first as Map).containsKey('age')) {
          return const Refused(_noGirl);
        }
        final riders = p['riders'] as List? ?? const [];
        return Priced(_result(ci: riders.contains('critical_illness')));
      },
      onSave:
          (_, p) => const SavedQuote(
            id: 7,
            totalPremium: 11672,
            addedToCrm: false,
            message: 'Quote saved. Total: ₹11,672.',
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
                              builder: (_) => const AshakiranScreen(),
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
      find.text("Enter the proposer's date of birth or age."),
      findsOneWidget,
    );
    expect(repo.priced, isEmpty);

    // The proposer alone is refused by the server: no girl child yet.
    final proposerAge = _field('m1-age');
    await _centre(tester, proposerAge);
    await tester.enterText(proposerAge, '40');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(repo.priced, hasLength(1));
    expect(repo.priced.single.$2['age'], '40');
    expect(find.text(_noGirl), findsOneWidget);

    // The Daughter's age: priced, with each member's rider menu.
    final daughterAge = _field('m2-age');
    await _centre(tester, daughterAge);
    await tester.enterText(daughterAge, '10');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(repo.priced, hasLength(2));
    expect(repo.priced.last.$2['familyMembers'], [
      {'relationship': 'daughter', 'name': '', 'age': '10', 'gender': 'female'},
    ]);
    expect(find.text('₹11,291'), findsOneWidget);
    expect(find.text('Total premium · 2 members · 1 year'), findsOneWidget);
    expect(find.text('Primary member rate'), findsOneWidget);

    // Tick the proposer's Critical Illness: re-priced with it.
    final ci = find.byKey(const ValueKey('m1-rider-critical_illness'));
    await _centre(tester, ci);
    expect(find.text('₹381'), findsOneWidget);
    await tester.tap(ci);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(repo.priced.last.$2['riders'], ['critical_illness']);
    expect(find.text('₹11,672'), findsOneWidget);

    // The estimate and the full breakup.
    await tester.tap(find.text('Breakup'));
    await tester.pumpAndSettle();
    expect(find.text('Base premium'), findsOneWidget);
    expect(find.text('− ₹391'), findsOneWidget);
    expect(find.text('Critical Illness · Proposer (Self)'), findsOneWidget);
    await tester.tap(find.text('Full breakup'));
    await tester.pumpAndSettle();
    expect(find.text('Total base premium'), findsOneWidget);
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
    final (product, sent) = repo.saved.single;
    expect(product, CalcProduct.ashakiran);
    expect(sent['proposer_name'], 'Asha Menon');
    expect(sent['mobile'], '9876543210');
    expect(sent['email'], '');
    expect(sent['add_to_crm'], false);
    expect(sent['riders'], ['critical_illness']);
    expect(sent['zone'], 'II');
    expect(sent['save_token'], matches(RegExp(r'^[0-9a-f]{32}$')));
    expect(find.text('Quote saved'), findsOneWidget);
    await tester.tap(find.text('Done').last);
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(find.byType(AshakiranScreen), findsNothing);
  });
}
