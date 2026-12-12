import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:insureflowai/features/calculator/cancer_guard/domain/cancer_guard_form.dart';

CancerGuardForm _form() => CancerGuardForm(clock: () => DateTime(2026, 12, 2));

void main() {
  test('starts as the page does', () {
    final f = _form();
    expect(f.policyStartDate, '2026-12-02');
    expect(f.dob, '');
    expect(f.gender, 'male');
    expect(f.category, 'non_tobacco');
    expect(f.sumInsured, 500000);
    expect(f.isRenewal, isFalse);
    expect(f.ageText, '');
    expect(f.siNotice, '');
    expect(f.sumInsuredOptions.where((o) => o.disabled), isEmpty);
    expect(f.blockingMessage, "Enter the proposer's date of birth.");
  });

  test('the payload matches quotePayload field for field', () {
    final f =
        _form()
          ..dob = '1990-05-10'
          ..chosenRiders = ['consumables', 'modern_treatment'];
    f.syncSumInsured();
    expect(f.blockingMessage, isNull);
    expect(f.buildPayload(), {
      'policyStartDate': '2026-12-02',
      'dob': '1990-05-10',
      'gender': 'male',
      'category': 'non_tobacco',
      'sumInsured': '500000',
      'isRenewal': false,
      'riders': ['consumables', 'modern_treatment'],
    });
  });

  test('age 58: only ₹5 and ₹10 Lakh; a chosen ₹25 Lakh is cleared', () {
    final f = _form()..chooseSumInsured(2500000);
    f.dob = '1968-06-01';
    f.syncSumInsured();
    expect(f.ageText, 'Age 58 on the policy start date');
    expect(f.sumInsured, isNull);
    expect(
      f.siNotice,
      '₹25 Lakh was cleared. At age 58 a new policy may take ₹5 Lakh or '
      '₹10 Lakh.',
    );
    expect(
      [
        for (final o in f.sumInsuredOptions)
          if (!o.disabled) o.value,
      ],
      [500000, 1000000],
    );
    expect(
      f.sumInsuredOptions.last.label,
      '₹50 Lakh (not for a new policy at this age)',
    );
    expect(f.blockingMessage, 'Choose a sum insured.');
    expect(f.buildPayload()['sumInsured'], '');

    // Picking again drops the cleared line; the rule stays.
    f.chooseSumInsured(1000000);
    f.syncSumInsured();
    expect(f.siNotice, 'At age 58 a new policy may take ₹5 Lakh or ₹10 Lakh.');
  });

  test('ruleText lists three or more with commas', () {
    final f = _form();
    expect(
      f.ruleText(53, f.allowedSums(53)),
      'At age 53 a new policy may take ₹5 Lakh, ₹10 Lakh or ₹15 Lakh.',
    );
    expect(
      f.ruleText(63, f.allowedSums(63)),
      'At age 63 a new policy may take ₹5 Lakh.',
    );
  });

  test('outside the entry ages every sum is off, unless renewing', () {
    final f = _form()..dob = '1956-01-01'; // 70
    f.syncSumInsured();
    expect(f.sumInsuredOptions.every((o) => o.disabled), isTrue);
    expect(f.sumInsured, isNull);
    expect(f.siNotice, startsWith('₹5 Lakh was cleared. New Cancer Guard'));

    f.isRenewal = true;
    f.syncSumInsured();
    expect(f.sumInsuredOptions.where((o) => o.disabled), isEmpty);
    // The cleared line stays until a sum insured is picked.
    expect(f.siNotice, startsWith('₹5 Lakh was cleared.'));
    f.chooseSumInsured(5000000);
    f.syncSumInsured();
    expect(f.siNotice, '');
    expect(f.buildPayload()['isRenewal'], true);
  });

  test('under three months is refused like over 65', () {
    final f = _form()..dob = '2026-09-03';
    f.syncSumInsured();
    expect(f.ageText, 'Age 0 on the policy start date');
    expect(f.sumInsured, isNull);
    final g = _form()..dob = '2026-09-02'; // exactly three months
    g.syncSumInsured();
    expect(g.sumInsured, 500000);
  });

  test('riders follow the server: removed ones are reported', () {
    final f = _form()..chosenRiders = ['consumables', 'modern_treatment'];
    final result = {
      'riders': [
        {'code': 'modern_treatment', 'label': 'NIA Modern Treatment'},
      ],
      'riders_removed': [
        {
          'code': 'consumables',
          'label': 'Non-Medical Expenses',
          'reason': 'Not for this age.',
        },
      ],
    };
    f.takeRidersFrom(result);
    expect(f.chosenRiders, ['modern_treatment']);
    expect(
      CancerGuardForm.removedNotice(result),
      'Non-Medical Expenses was unticked: Not for this age.',
    );
    f.setRider('consumables', true);
    f.setRider('consumables', true);
    expect(f.chosenRiders, ['modern_treatment', 'consumables']);
    f.setRider('modern_treatment', false);
    expect(f.chosenRiders, ['consumables']);
  });

  test('parity payloads (printed for the backend check)', () {
    final a =
        _form()
          ..dob = '1990-05-10'
          ..chosenRiders = ['consumables', 'modern_treatment'];
    final b =
        _form()
          ..dob = '1968-06-01'
          ..gender = 'female'
          ..category = 'aggregate'
          ..chooseSumInsured(1000000);
    final c =
        _form()
          ..dob = '1950-03-15'
          ..gender = 'third_gender'
          ..isRenewal = true
          ..chooseSumInsured(2500000)
          ..chosenRiders = ['modern_treatment'];
    for (final f in [a, b, c]) {
      f.syncSumInsured();
      expect(f.blockingMessage, isNull);
      // ignore: avoid_print
      print('PAYLOAD ${jsonEncode(f.buildPayload())}');
    }
  });
}
