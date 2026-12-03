import 'package:insureflowai/features/calculator/data/calc_product.dart';
import 'package:insureflowai/features/calculator/data/calculator_repository.dart';

/// A [CalculatorRepository] for widget tests: records every request and
/// answers with [onPrice] / [onSave] (by default a fixed price and quote #1).
class FakeCalculatorRepository implements CalculatorRepository {
  FakeCalculatorRepository({this.onPrice, this.onSave});

  final PriceOutcome Function(
    CalcProduct product,
    Map<String, dynamic> payload,
  )?
  onPrice;
  final SavedQuote Function(CalcProduct product, Map<String, dynamic> payload)?
  onSave;

  final priced = <(CalcProduct, Map<String, dynamic>)>[];
  final saved = <(CalcProduct, Map<String, dynamic>)>[];

  @override
  Future<PriceOutcome> price(
    CalcProduct product,
    Map<String, dynamic> payload,
  ) async {
    priced.add((product, payload));
    return onPrice?.call(product, payload) ??
        const Priced({'total_premium': 1000.0});
  }

  @override
  Future<SavedQuote> save(
    CalcProduct product,
    Map<String, dynamic> payload,
  ) async {
    saved.add((product, payload));
    return onSave?.call(product, payload) ??
        const SavedQuote(
          id: 1,
          totalPremium: 1000,
          addedToCrm: false,
          message: 'Quote saved.',
        );
  }
}
