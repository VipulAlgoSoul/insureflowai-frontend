import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../data/calc_product.dart';

/// Shown for a calculator whose screen is not built yet.
class CalculatorPendingScreen extends StatelessWidget {
  const CalculatorPendingScreen({super.key, required this.product});

  final CalcProduct product;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Scaffold(
      backgroundColor: colors.bgMain,
      appBar: AppBar(title: Text(product.label)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            'The ${product.label} calculator is not in the app yet. Use the '
            'website for now.',
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.textMuted, fontSize: 15),
          ),
        ),
      ),
    );
  }
}
