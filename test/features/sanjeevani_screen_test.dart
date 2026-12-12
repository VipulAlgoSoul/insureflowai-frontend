import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insureflowai/core/theme/app_theme.dart';
import 'package:insureflowai/features/calculator/data/calc_product.dart';
import 'package:insureflowai/features/calculator/data/calculator_repository.dart';
import 'package:insureflowai/features/calculator/sanjeevani/presentation/sanjeevani_screen.dart';
import 'package:provider/provider.dart';

import '../helpers/fake_calculator_repository.dart';

/// A trimmed copy of a real `calculate_sanjeevani_premium` result.
Map<String, dynamic> _result({required bool rider}) => {
  'total_premium': rider ? 8466.0 : 8085.0,
  'gst': 0.0,
  'members_premium': 8085.0,
  'mode_label': 'Individual',
  'payment_term_label': 'Annual',
  'instalments_per_year': 1,
  'premium_period': 'per year',
  'instalment_label': rider ? '₹8,466 per year' : '₹8,085 per year',
  'yearly_total': rider ? 8466.0 : 8085.0,
  'member_count': 1,
  'riders_available': true,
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
      'riders_removed': <Map<String, dynamic>>[],
    },
  ],
  'breakup': [
    {
      'code': 'base_0',
      'label': 'Proposer, age 40 · ₹5 Lakh',
      'kind': 'charge',
      'amount': 7700.0,
    },
    {
      'code': 'loading_0',
      'label': 'Loading 5% · Proposer',
      'kind': 'charge',
      'amount': 385.0,
    },
    {
      'code': 'members_premium',
      'label': "Members' premium",
      'kind': 'subtotal',
      'amount': 8085.0,
    },
    if (rider)
      {
        'code': 'member_0_critical_illness',
        'label': 'Critical Illness · Proposer',
        'kind': 'charge',
        'amount': 381.0,
      },
    {'code': 'gst', 'label': 'GST (nil)', 'kind': 'charge', 'amount': 0.0},
    {
      'code': 'total',
      'label': 'Total premium per year',
      'kind': 'total',
      'amount': rider ? 8466.0 : 8085.0,
    },
  ],
  'notes': [
    {'code': 'copay', 'title': 'Co-pay', 'text': '5% co-pay on each claim.'},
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
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets('refused until the age is in, priced, rider, breakup, save', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    final repo = FakeCalculatorRepository(
      onPrice: (product, payload) {
        final member = (payload['members'] as List).first as Map;
        if (member['age'] == null && member['dob'] == null) {
          return const Refused("Enter Proposer's date of birth or age.");
        }
        return Priced(_result(rider: member['riders'] != null));
      },
      onSave:
          (product, payload) => const SavedQuote(
            id: 9,
            totalPremium: 8466,
            addedToCrm: false,
            message: 'Quote saved. Total: ₹8,466 per year.',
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
                              builder: (_) => const SanjeevaniScreen(),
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

    // As the page does on load: priced once, and the server's refusal shown.
    await tester.pump(const Duration(milliseconds: 500));
    expect(repo.priced, hasLength(1));
    expect(repo.priced.single.$1, CalcProduct.sanjeevani);
    expect(find.text("Enter Proposer's date of birth or age."), findsOneWidget);

    // The age.
    final age = find.descendant(
      of: find.byKey(const ValueKey('m1-age')),
      matching: find.byType(TextField),
    );
    await _centre(tester, age);
    await tester.enterText(age, '40');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(repo.priced, hasLength(2));
    expect((repo.priced.last.$2['members'] as List).single['age'], '40');
    expect(find.text('₹8,085 per year'), findsOneWidget);

    // The server's rider options appear on the card; tick one.
    final ci = find.text('Critical Illness');
    await _centre(tester, ci);
    expect(find.text('₹381'), findsOneWidget);
    await tester.tap(ci);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect((repo.priced.last.$2['members'] as List).single['riders'], [
      'critical_illness',
    ]);
    expect(find.text('₹8,466 per year'), findsOneWidget);

    // The estimate and full breakup.
    await tester.tap(find.text('Breakup'));
    await tester.pumpAndSettle();
    expect(find.text('Full breakup'), findsOneWidget);
    expect(
      find.text('Total premium · Individual · Annual · 1 member'),
      findsOneWidget,
    );
    expect(find.text('Critical Illness · Proposer'), findsNWidgets(2));
    expect(find.text('₹8,466 per year'), findsNWidgets(3));
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    // Save: name and mobile first, then the priced payload with a token.
    final save = find.text('Save quote');
    await _centre(tester, save);
    await tester.tap(save);
    await tester.pump();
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
    final sent = repo.saved.single.$2;
    expect(sent['proposer_name'], 'Asha Menon');
    expect(sent['mobile'], '9876543210');
    expect(sent['add_to_crm'], false);
    expect(sent['mode'], 'individual');
    expect((sent['members'] as List).single['riders'], ['critical_illness']);
    expect(sent['save_token'], matches(RegExp(r'^[0-9a-f]{32}$')));
    expect(find.text('Quote saved'), findsOneWidget);
    expect(
      find.text('Quote #9\nQuote saved. Total: ₹8,466 per year.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Done'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(SanjeevaniScreen), findsNothing);
  });
}
