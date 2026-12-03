import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insureflowai/core/network/api_exception.dart';
import 'package:insureflowai/core/theme/app_theme.dart';
import 'package:insureflowai/features/calculator/data/calc_product.dart';
import 'package:insureflowai/features/calculator/data/calculator_repository.dart';
import 'package:insureflowai/features/calculator/private_car/presentation/private_car_screen.dart';
import 'package:provider/provider.dart';

/// Answers like the engine: refuses without an engine size, otherwise prices.
class _FakeRepository implements CalculatorRepository {
  final requests = <Map<String, dynamic>>[];
  Map<String, dynamic>? saved;

  @override
  Future<PriceOutcome> price(
    CalcProduct product,
    Map<String, dynamic> payload,
  ) async {
    requests.add(payload);
    if ('${payload['cc']}'.isEmpty) {
      return const Refused('Engine CC / kW is required.');
    }
    return const Priced({
      'total_premium': 18173.33,
      'net_premium': 15401.13,
      'gst': 2772.2,
      'od_premium': 9000.0,
      'gross_base_od': 10000.0,
      'basic_od': 10000.0,
      'od_disc_amt': 500.0,
      'ncb_amt': 500.0,
      'antitheft_disc': 0.0,
      'voluntary_deductible_disc': 0.0,
      'tp_total': 6401.13,
      'tp_premium': 3416.0,
      'cpa_premium': 2985.13,
      'll_premium': 0.0,
      'addon_total': 0.0,
      'short_period_pct': 100.0,
      'idv': 950000.0,
      'vehicle_age_months': 0,
      'warnings': <String>[],
      'addon_breakdown': <String, dynamic>{},
      'addon_availability': {
        'nil_dep': {'available': true, 'discount_pct': 35.0},
      },
    });
  }

  @override
  Future<SavedQuote> save(
    CalcProduct product,
    Map<String, dynamic> payload,
  ) async {
    saved = payload;
    return const SavedQuote(
      id: 42,
      totalPremium: 18173.33,
      addedToCrm: false,
      message: 'Quote saved successfully',
    );
  }
}

void main() {
  testWidgets('walks the bundled wizard to a saved quote', (tester) async {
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
                              builder: (_) => const PrivateCarScreen(),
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

    // Step 1: cover cards.
    expect(find.text('Bundled Enhancement'), findsOneWidget);
    expect(find.text('Private Car Calculator'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    // Step 2 refuses without an engine size, as the web does.
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Enter Engine CC / kW of at least 1.'), findsWidgets);
    await tester.tap(find.text('1197 cc'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('₹18,173.33'), findsOneWidget); // priced, Indian grouping
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    // Step 3: dates are pre-filled for a new car.
    expect(find.text('Policy Information'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    // Step 4 needs the ex-showroom price for a bundled cover.
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(
      find.text('Enter the ex-showroom price greater than zero.'),
      findsWidgets,
    );
    await tester.enterText(find.byType(TextField).first, '1000000');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    // Step 5: add-ons; the engine's availability shows Nil Dep.
    expect(find.text('Nil Depreciation'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    // Step 6 is last: the button reads "Review premium".
    expect(find.text('Liability & PA'), findsWidgets);
    await tester.tap(find.text('Review premium'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    expect(find.text('Premium summary'), findsOneWidget);
    await tester.ensureVisible(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).at(0), 'Asha Menon');
    await tester.enterText(find.byType(TextField).at(1), '9876543210');
    await tester.ensureVisible(find.text('Save quote'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save quote'));
    // The button stays locked (spinning) after a save so it cannot be sent
    // twice, so the tree never settles; pump frames instead.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Quote saved'), findsOneWidget);
    expect(find.textContaining('Quote #42'), findsOneWidget);
    expect(repo.saved!['proposer_name'], 'Asha Menon');
    expect(repo.saved!['ex_showroom_price'], '1000000');
    expect(repo.saved!['cover_type'], 'bundled_enh');
    expect(repo.saved!['cpa_duration'], '3yr');
    // The idv is never sent for a bundled cover; the engine works it out.
    expect(repo.saved!.containsKey('idv'), isFalse);
  });

  test('a calculator 400 surfaces its message, not "error"', () {
    final e = ApiException.fromDio(
      DioException(
        requestOptions: RequestOptions(path: '/calculator/private-car/'),
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: RequestOptions(path: '/calculator/private-car/'),
          statusCode: 400,
          data: {'status': 'error', 'message': 'Engine CC / kW is required.'},
        ),
      ),
    );
    expect(e.message, 'Engine CC / kW is required.');
    expect(e.kind, ApiErrorKind.validation);
  });
}
