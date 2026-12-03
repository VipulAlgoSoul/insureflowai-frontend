import 'package:flutter/material.dart';

import '../ashakiran/presentation/ashakiran_screen.dart';
import '../cancer_guard/presentation/cancer_guard_screen.dart';
import '../commercial/presentation/commercial_screen.dart';
import '../data/calc_product.dart';
import '../mediclaim/presentation/mediclaim_screen.dart';
import '../misc/presentation/misc_screen.dart';
import '../nb_floater/presentation/nb_floater_screen.dart';
import '../private_car/presentation/private_car_screen.dart';
import '../sanjeevani/presentation/sanjeevani_screen.dart';
import '../two_wheeler/presentation/two_wheeler_screen.dart';
import '../yuva/presentation/yuva_screen.dart';

/// The screen for each calculator.
Widget calculatorScreenFor(CalcProduct product) => switch (product) {
  CalcProduct.privateCar => const PrivateCarScreen(),
  CalcProduct.twoWheeler => const TwoWheelerScreen(),
  CalcProduct.commercial => const CommercialScreen(),
  CalcProduct.misc => const MiscVehicleScreen(),
  CalcProduct.yuva => const YuvaScreen(),
  CalcProduct.mediclaim => const MediclaimScreen(),
  CalcProduct.nbFloater => const NbFloaterScreen(),
  CalcProduct.ashakiran => const AshakiranScreen(),
  CalcProduct.sanjeevani => const SanjeevaniScreen(),
  CalcProduct.cancerGuard => const CancerGuardScreen(),
};

Future<void> openCalculator(BuildContext context, CalcProduct product) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => calculatorScreenFor(product)),
    );
