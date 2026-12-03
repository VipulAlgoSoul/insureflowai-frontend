import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:insureflowai/features/calculator/private_car/domain/private_car_form.dart';
import 'package:insureflowai/features/calculator/private_car/domain/private_car_rules.dart';

/// The Private Car form is a port of the web page's state handling; these
/// pin the behaviours that decide what the engine is sent.
void main() {
  // A fixed "today" so date rules are deterministic.
  PrivateCarForm newForm() =>
      PrivateCarForm(clock: () => DateTime(2026, 12, 2));

  group('initial state matches the web page after load', () {
    test('bundled enhancement, purchase defaults to start, CPA 3 years', () {
      final f = newForm();
      expect(f.cover, CoverType.bundledEnh);
      expect(f.startDate, '2026-12-02');
      expect(f.purchDate, '2026-12-02');
      expect(f.purchDateAutoFilled, isTrue);
      expect(f.cpaDuration, '3 Years');
      expect(f.vehicleAgeMonths, 0);
    });

    test('basic payload sends the Advanced defaults and no idv', () {
      final p = newForm().buildPayload();
      expect(p.containsKey('idv'), isFalse);
      expect(p['ex_showroom_price'], '');
      expect(p['cover_type'], 'bundled_enh');
      expect(p['cpaDuration'], '3 Years');
      expect(p['cpa_duration'], '3yr');
      expect(p['geo_extension'], 'No');
      expect(p['electrical_si'], '0');
      expect(p['antiTheft'], 'Yes');
      expect(p['llPaidDriver'], 'Yes');
      expect(p['vehicle_type'], 'private_car');
      expect(p.containsKey('vehicle_age_months_override'), isFalse);
      expect(p['addons'], isEmpty);
    });
  });

  group('cover selection', () {
    test(
      'package clears the auto purchase date and the bundled IDV fields',
      () {
        final f = newForm()..exShowroomPrice = '800000';
        f.selectCover(CoverType.package);
        expect(f.purchDate, '');
        expect(f.exShowroomPrice, '');
        expect(f.cpaDuration, '1 Year');
        final p = f.buildPayload();
        expect(p['idv'], '0');
        expect(p.containsKey('ex_showroom_price'), isFalse);
      },
    );

    test('an old vehicle is moved off Enhancement onto Package', () {
      final f = newForm()..selectCover(CoverType.enhancement);
      final change = f.setDate('purchDate', '2016-01-10'); // ~10 years
      expect(f.cover, CoverType.package);
      expect(
        change!.message,
        contains("isn't available for a vehicle 8 years"),
      );
    });

    test('standalone proposes a start date and an end date', () {
      final f = newForm()..selectCover(CoverType.standaloneOd);
      expect(f.startDate, '');
      f.setDate('purchDate', '2025-03-15');
      // Eligible 12 months after purchase -> 2026-03-15, but never before
      // today.
      expect(f.startDate, '2026-12-02');
      expect(f.policyEnd, '2027-12-01');
      expect(f.standaloneIssue(), isNull);
    });

    test('steps follow the cover', () {
      final f = newForm();
      expect(f.activeSteps, [1, 2, 3, 4, 5, 6]);
      f.selectCover(CoverType.package);
      expect(f.activeSteps, [1, 2, 3, 4, 6]);
      f.selectCover(CoverType.liability);
      expect(f.activeSteps, [1, 2, 3, 6]);
      f.selectCover(CoverType.standaloneOdEnh);
      expect(f.activeSteps, [1, 2, 3, 4, 5]);
    });
  });

  group('IDV', () {
    test('new IDV follows old IDV and depreciation until typed', () {
      final f = newForm()..selectCover(CoverType.package);
      f.setOldIdv('500000');
      expect(f.newIdv, '475000.00'); // default depreciation 5
      f.setDepreciation('10');
      expect(f.newIdv, '450000.00');
      f.setNewIdv('460000');
      f.setOldIdv('600000');
      expect(f.newIdv, '540000.00'); // an Old IDV edit takes back over
    });

    test('a non-number New IDV refuses to price', () {
      final f = newForm()..selectCover(CoverType.package);
      f.setNewIdv('45-');
      expect(f.newIdvIncomplete, isTrue);
    });
  });

  group('vehicle age', () {
    test('months from dates, day-of-month adjusted', () {
      final f = newForm()..selectCover(CoverType.package);
      f.setDate('purchDate', '2022-12-03');
      expect(f.vehicleAgeMonths, 47);
      expect(f.vehicleAgeDisplay, '3');
    });

    test('a typed age is sent as an override; nonsense is refused', () {
      final f = newForm()..selectCover(CoverType.package);
      f.setManualAge('4');
      expect(f.buildPayload()['vehicle_age_months_override'], 48);
      f.setManualAge('abc');
      expect(f.ageEntryRefused, isTrue);
      expect(f.stepIssue(3)!.field, 'vehicleAgeDisplay');
      f.setManualAge('');
      expect(f.vehicleAgeManual, isFalse);
    });

    test('War Cover is dropped for a vehicle past its last month', () {
      final f = newForm()..selectCover(CoverType.enhancement);
      f.setDate('purchDate', '2025-01-01');
      f.setAddon(PrivateCarAddons.warCover, true);
      expect(f.buildPayload()['war_risk'], 'Yes');
      f.setManualAge('8'); // 96 months > 95, also past Enhancement's cap
      expect(f.buildPayload()['war_risk'], 'No');
    });
  });

  group('add-ons', () {
    test('availability unticks and records discount maximums', () {
      final f = newForm();
      final nilDep = PrivateCarAddons.all.first;
      f.setAddon(nilDep, true);
      f.setAddon(PrivateCarAddons.byCode('consumables')!, true);
      f.setAddonDiscount('nilDep', '50');
      final applied = f.applyAvailability({
        'nil_dep': {'available': true, 'discount_pct': 35.0},
        'consumables': {'available': false, 'discount_pct': 10.0},
      });
      expect(applied.removed, ['Consumables']);
      expect(applied.cut, ['nilDep']);
      expect(f.discountPct['nilDep'], '35');
      final p = f.buildPayload();
      expect(p['addons'], {'nil_dep': true});
      expect(p['nil_dep_discount_pct'], '35');
    });

    test('before any answer only the powertrain add-on for the fuel shows', () {
      final f = newForm();
      expect(f.hiddenAddons, {'batteryProtect', 'hybridProtect'});
      f.setFuelType('EV');
      expect(f.hiddenAddons, {'engineProtect', 'hybridProtect'});
    });
  });

  test('going back to Basic resets Advanced fields and names them', () {
    final f = newForm()..setAdvanced(true);
    f.elecFittings = '15000';
    f.geoExt = 'Nepal';
    final voided = f.setAdvanced(false);
    expect(
      voided,
      containsAll(['Electrical Fittings', 'Geographical Extension']),
    );
    expect(f.elecFittings, '');
    expect(f.geoExt, 'None');
  });

  // Writes sample payloads for a manual parity check against the running
  // backend (see the PR notes). Opt-in so the normal suite stays offline.
  test('dump sample payloads', () {
    final out = Platform.environment['IFA_PAYLOAD_DUMP'];
    if (out == null) return;
    final pkg = newForm()..selectCover(CoverType.enhancement);
    pkg
      ..engineCc = '1197'
      ..ncb = '20%'
      ..setDate('purchDate', '2022-03-15')
      ..setOldIdv('520000');
    pkg.setAddon(PrivateCarAddons.all.first, true);
    final bundled =
        newForm()
          ..engineCc = '1498'
          ..fuelType = 'Diesel'
          ..exShowroomPrice = '1200000';
    File(out).writeAsStringSync(
      jsonEncode({
        'enhancement': pkg.buildPayload(),
        'bundled': bundled.buildPayload(),
      }),
    );
  });
}
