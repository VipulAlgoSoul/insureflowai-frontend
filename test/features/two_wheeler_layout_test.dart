import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insureflowai/core/theme/app_theme.dart';
import 'package:insureflowai/features/calculator/data/calculator_repository.dart';
import 'package:insureflowai/features/calculator/two_wheeler/presentation/two_wheeler_screen.dart';
import 'package:provider/provider.dart';

import '../helpers/fake_calculator_repository.dart';

/// Every part of the Two Wheeler screen must fit the phone it is on: no
/// overflow stripes, nothing pushed off the side, at any screen size or text
/// size. Flutter fails the test on any overflow, so walking every view at each
/// size is the check.

/// A priced result with large figures, so the longest rupee amounts are drawn.
const _bigPrice = Priced({
  'total_premium': 1234567.0,
  'net_premium': 1046243.22,
  'gst': 188323.78,
  'od_premium': 987654.0,
  'gross_base_od': 1000000.0,
  'basic_od': 1000000.0,
  'od_disc_amt': 9876.0,
  'ncb_amt': 54321.0,
  'tp_total': 58589.22,
  'tp_premium': 55000.0,
  'pa_owner_premium': 3589.22,
  'unnamed_pa_premium': 0.0,
  'addon_total': 0.0,
  'short_period_pct': 100.0,
  'geo_extension': 0.0,
  'warnings': <String>[
    'Roadside Assistance was not priced for this variant; check the cover.',
  ],
  'addon_breakdown': <String, dynamic>{},
});

/// Phones from the smallest in use to a tablet, portrait and landscape
/// (logical pixels).
const _screens = <String, Size>{
  'small phone 320x568': Size(320, 568),
  'compact 360x640': Size(360, 640),
  'iPhone 390x844': Size(390, 844),
  'large 430x932': Size(430, 932),
  'landscape 844x390': Size(844, 390),
  'tablet 800x1280': Size(800, 1280),
};

/// Android's font-size setting, from default to the largest.
const _textScales = [1.0, 1.3, 2.0];

Future<void> _open(
  WidgetTester tester,
  Size size,
  double textScale, {
  bool dark = false,
}) async {
  tester.view.devicePixelRatio = 2.0;
  tester.view.physicalSize = size * 2.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    Provider<CalculatorRepository>.value(
      value: FakeCalculatorRepository(onPrice: (_, __) => _bigPrice),
      child: MaterialApp(
        theme: dark ? AppTheme.dark() : AppTheme.light(),
        builder:
            (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(textScale)),
              child: child!,
            ),
        home: const TwoWheelerScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Scrolls the page from top to bottom so every part of it is laid out and
/// painted, failing on the first overflow.
Future<void> _scrollThrough(WidgetTester tester) async {
  final list = find.byType(Scrollable).first;
  for (var i = 0; i < 60; i++) {
    final position = tester.state<ScrollableState>(list).position;
    if (position.pixels >= position.maxScrollExtent) break;
    await tester.drag(list, const Offset(0, -400));
    await tester.pumpAndSettle();
  }
  expect(tester.takeException(), isNull);
}

Future<void> _scrollToTop(WidgetTester tester) async {
  final list = find.byType(Scrollable).first;
  tester.state<ScrollableState>(list).position.jumpTo(0);
  await tester.pumpAndSettle();
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _walkEverything(WidgetTester tester) async {
  // Advanced shows the extra fields; Bundled Enh. uses all six steps.
  await _tapVisible(tester, find.text('Advanced'));
  await _tapVisible(tester, find.text('Bundled Enh.'));

  // Wizard: every step, then the customer form.
  for (var step = 1; step <= 6; step++) {
    await _scrollThrough(tester);
    await _scrollToTop(tester);
    await _tapVisible(
      tester,
      find.text(step == 6 ? 'Bind Quote' : 'Next').first,
    );
  }
  await _scrollThrough(tester);
  await _tapVisible(tester, find.text('Back to details'));

  // Stacked, with every section opened.
  await _scrollToTop(tester);
  await _tapVisible(tester, find.text('Stacked'));
  for (final title in [
    '2. Vehicle Information',
    '3. Policy Information',
    '4. IDV & Discounts',
    '5. Add-On Covers',
    '6. Liability & PA',
  ]) {
    await _tapVisible(tester, find.text(title));
  }
  await _scrollThrough(tester);

  // List.
  await _scrollToTop(tester);
  await _tapVisible(tester, find.text('List'));
  await _scrollThrough(tester);

  // The Premium Schedule sheet.
  await _tapVisible(tester, find.text('View Breakup'));
  expect(find.text('Premium Schedule'), findsOneWidget);
  final sheet = find.byType(Scrollable).last;
  for (var i = 0; i < 20; i++) {
    await tester.drag(sheet, const Offset(0, -300));
    await tester.pumpAndSettle();
  }
  expect(tester.takeException(), isNull);
}

void main() {
  for (final MapEntry(key: name, value: size) in _screens.entries) {
    for (final scale in _textScales) {
      testWidgets('fits $name at text size ${scale}x', (tester) async {
        await _open(tester, size, scale);
        await _walkEverything(tester);
      });
    }
  }

  testWidgets('fits the smallest phone in dark mode at the largest text', (
    tester,
  ) async {
    await _open(tester, const Size(320, 568), 2.0, dark: true);
    await _walkEverything(tester);
  });
}
