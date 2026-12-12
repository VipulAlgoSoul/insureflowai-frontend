import 'package:flutter/material.dart';

import '../../data/calc_product.dart';
import '../../presentation/calculator_pending_screen.dart';

/// PLACEHOLDER: replaced by the real port of the web calculator.
class CommercialScreen extends StatelessWidget {
  const CommercialScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const CalculatorPendingScreen(product: CalcProduct.commercial);
}
