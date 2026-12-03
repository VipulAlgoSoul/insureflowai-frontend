import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insureflowai/core/theme/app_theme.dart';
import 'package:insureflowai/features/calculator/cancer_guard/presentation/cancer_guard_screen.dart';
import 'package:insureflowai/features/calculator/data/calc_product.dart';
import 'package:insureflowai/features/calculator/data/calculator_repository.dart';
import 'package:provider/provider.dart';

import '../helpers/fake_calculator_repository.dart';

/// A real `calculate_cancer_guard_premium` answer (male, 36, ₹5 Lakh),
/// trimmed, with the riders the request asked for.
PriceOutcome _answer(CalcProduct product, Map<String, dynamic> payload) {
  final riders = (payload['riders'] as List).cast<String>();
  const options = {
    'consumables': ('Non-Medical Expenses', 1500.0),
    'modern_treatment': ('NIA Modern Treatment', 144.0),
  };
  final riderTotal = riders.fold<double>(0, (s, r) => s + options[r]!.$2);
  final total = 961.0 + riderTotal;
  return Priced({
    'total_premium': total,
    'riders': [
      for (final r in riders)
        {'code': r, 'label': options[r]!.$1, 'amount': options[r]!.$2},
    ],
    'riders_removed': const [],
    'rider_options': [
      for (final e in options.entries)
        {'code': e.key, 'label': e.value.$1, 'note': '', 'amount': e.value.$2},
    ],
    'breakup': [
      {
        'code': 'base',
        'label': 'Base premium (Male, age 36, ₹5 Lakh)',
        'kind': 'charge',
        'amount': 961.0,
      },
      for (final r in riders)
        {
          'code': r,
          'label': options[r]!.$1,
          'kind': 'charge',
          'amount': options[r]!.$2,
        },
      {'code': 'gst', 'label': 'GST (nil)', 'kind': 'charge', 'amount': 0.0},
      {
        'code': 'total',
        'label': 'Total premium',
        'kind': 'total',
        'amount': total,
      },
    ],
  });
}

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

void main() {
  testWidgets('date of birth -> priced -> rider -> breakup -> save', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    final repo = FakeCalculatorRepository(onPrice: _answer);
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
                              builder: (_) => const CancerGuardScreen(),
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

    // Nothing is sent without a date of birth.
    expect(find.text("Enter the proposer's date of birth."), findsOneWidget);
    expect(repo.priced, isEmpty);

    // Date of birth through the picker's typed-input mode.
    await tester.tap(find.byKey(const ValueKey('cg-dob')));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '05/10/1990');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    expect(find.textContaining('on the policy start date'), findsOneWidget);
    expect(repo.priced, hasLength(1));
    final sent = repo.priced.single.$2;
    expect(sent['dob'], '1990-05-10');
    expect(sent['gender'], 'male');
    expect(sent['category'], 'non_tobacco');
    expect(sent['sumInsured'], '500000');
    expect(sent['isRenewal'], false);
    expect(sent['riders'], isEmpty);
    expect(find.text('₹961'), findsOneWidget);

    // Riders appear once priced; ticking one re-prices with it.
    final rider = find.text('NIA Modern Treatment');
    await _centre(tester, rider);
    expect(find.text('₹144'), findsOneWidget);
    await tester.tap(rider);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
    expect(repo.priced.last.$2['riders'], ['modern_treatment']);
    expect(find.text('₹1,105'), findsOneWidget);

    // The breakup.
    await tester.tap(find.text('Breakup'));
    await tester.pumpAndSettle();
    expect(find.text('Base premium (Male, age 36, ₹5 Lakh)'), findsOneWidget);
    expect(find.text('GST (nil)'), findsOneWidget);
    expect(find.text('Total premium'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    // Save: name and mobile first.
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
    expect(saved['dob'], '1990-05-10');
    expect(saved['riders'], ['modern_treatment']);
    expect(saved['proposer_name'], 'Asha Menon');
    expect(saved['mobile'], '9876543210');
    expect(saved['email'], '');
    expect(saved['add_to_crm'], false);
    expect(saved['save_token'], matches(RegExp(r'^[0-9a-f]{32}$')));
    expect(find.text('Quote saved'), findsOneWidget);
    await tester.tap(find.text('Done').last);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(CancerGuardScreen), findsNothing);
  });
}
