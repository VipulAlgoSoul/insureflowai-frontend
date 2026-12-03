import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insureflowai/core/theme/app_theme.dart';
import 'package:insureflowai/features/calculator/data/calc_product.dart';
import 'package:insureflowai/features/calculator/data/calculator_repository.dart';
import 'package:insureflowai/features/calculator/mediclaim/presentation/mediclaim_screen.dart';
import 'package:provider/provider.dart';

import '../helpers/fake_calculator_repository.dart';

/// A trimmed copy of a real `calculate_mediclaim_premium` result.
Map<String, dynamic> _result({required bool withRider}) => {
  'total_premium': withRider ? 9505.0 : 8952.0,
  'term_years': 1,
  'member_count': 1,
  'policy_end_date': '2027-12-01',
  'members': [
    {
      'age': 40,
      'rider_options': [
        {
          'code': 'restoration',
          'label': 'Restoration of Sum Insured',
          'kind': 'premium',
          'note': '',
          'amount': 553.0,
        },
      ],
      'riders_removed': [],
    },
  ],
  'breakup': [
    {
      'code': 'member_0',
      'label': 'Proposer, age 40 · ₹5 Lakh (Basic)',
      'kind': 'charge',
      'amount': 8952.0,
    },
    if (withRider)
      {
        'code': 'member_0_restoration',
        'label': 'Restoration of Sum Insured · Proposer',
        'kind': 'charge',
        'amount': 553.0,
      },
    {'code': 'gst', 'label': 'GST (nil)', 'kind': 'charge', 'amount': 0.0},
    {
      'code': 'total',
      'label': 'Total premium',
      'kind': 'total',
      'amount': withRider ? 9505.0 : 8952.0,
    },
  ],
};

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

Future<void> _settle(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  testWidgets('blank refused by the server, age priced, rider, breakup, save', (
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
        return Priced(_result(withRider: (member['riders'] as List?) != null));
      },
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
                              builder: (_) => const MediclaimScreen(),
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
    await _settle(tester);

    // As on the web, the blank form is sent and the server's refusal shown.
    expect(repo.priced, hasLength(1));
    expect(repo.priced.single.$1, CalcProduct.mediclaim);
    expect(find.text("Enter Proposer's date of birth or age."), findsOneWidget);

    final age = find.descendant(
      of: find.byKey(const ValueKey('m1-age')),
      matching: find.byType(TextField),
    );
    await _centre(tester, age);
    await tester.enterText(age, '40');
    await _settle(tester);
    expect(repo.priced, hasLength(2));
    expect(repo.priced.last.$2, {
      'zone': 'zone2',
      'policyStartDate': repo.priced.last.$2['policyStartDate'],
      'policyTerm': '1',
      'members': [
        {
          'relationship': 'proposer',
          'plan': 'basic',
          'sumInsured': '500000',
          'age': '40',
        },
      ],
    });
    expect(find.text('₹8,952'), findsOneWidget);
    expect(find.text('Total premium · 1 member · 1 year'), findsOneWidget);

    // The server offered Restoration: tick it, re-priced.
    final restoration = find.text('Restoration of Sum Insured');
    await _centre(tester, restoration);
    expect(find.text('₹553'), findsOneWidget);
    await tester.tap(restoration);
    await _settle(tester);
    expect((repo.priced.last.$2['members'] as List).first['riders'], [
      'restoration',
    ]);
    expect(find.text('₹9,505'), findsOneWidget);

    // The breakup.
    await tester.tap(find.text('Breakup'));
    await tester.pumpAndSettle();
    expect(find.text('Proposer, age 40 · ₹5 Lakh (Basic)'), findsOneWidget);
    expect(find.text('Restoration of Sum Insured · Proposer'), findsOneWidget);
    expect(find.text('GST (nil)'), findsOneWidget);
    await tester.tapAt(const Offset(20, 40));
    await tester.pumpAndSettle();

    // Save: the priced payload plus the customer and a token.
    final name = find.text('Full name');
    await _centre(tester, name);
    await tester.enterText(
      find.ancestor(of: name, matching: find.byType(TextField)),
      'Asha',
    );
    await tester.enterText(
      find.ancestor(
        of: find.text('10-digit mobile'),
        matching: find.byType(TextField),
      ),
      '9000000000',
    );
    final save = find.text('Save quote');
    await _centre(tester, save);
    await tester.tap(save);
    await _settle(tester);
    expect(repo.saved, hasLength(1));
    final sent = repo.saved.single.$2;
    expect(sent['proposer_name'], 'Asha');
    expect(sent['mobile'], '9000000000');
    expect(sent['add_to_crm'], false);
    expect(sent['save_token'], hasLength(32));
    expect((sent['members'] as List).first['riders'], ['restoration']);
    expect(find.text('Quote saved'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await _settle(tester);
    expect(find.text('open'), findsOneWidget);
  });
}
