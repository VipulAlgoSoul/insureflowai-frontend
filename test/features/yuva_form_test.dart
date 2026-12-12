import 'package:flutter_test/flutter_test.dart';
import 'package:insureflowai/features/calculator/yuva/domain/yuva_form.dart';
import 'package:insureflowai/features/calculator/yuva/presentation/yuva_screen.dart';

YuvaForm _form() => YuvaForm(clock: () => DateTime(2026, 12, 2));

void main() {
  test('starts as the web does: one proposer, priced on nothing yet', () {
    final f = _form();
    expect(f.startDate, '2026-12-02');
    expect(f.endDateText, '01-12-2027');
    expect(f.members.single.role, YuvaRole.proposer);
    final problems = f.inputProblems();
    expect(problems, ['Proposer: age']);
    expect(
      f.blockingMessage(problems),
      "Enter the proposer's age to see the premium.",
    );
  });

  test('the payload matches buildYuvaPayload field for field', () {
    final f =
        _form()
          ..members.first.age = '30'
          ..members.first.riders.add('critical_illness');
    f.addMember(YuvaRole.child)!.age = '5';
    f.term = '2';
    f.paymentFrequency = 'monthly';
    expect(f.inputProblems(), isEmpty);
    expect(f.buildPayload(), {
      'planType': 'basic',
      'zoneType': 'zone_1',
      'coverType': 'individual',
      'paymentFrequency': 'monthly',
      'policyTerm': 2,
      'policyStartDate': '2026-12-02',
      'members': [
        {
          'role': 'proposer',
          'age': 30,
          'sumInsured': 500000,
          'riders': ['critical_illness'],
          'bpBand': 'le_120_80',
          'hba1c': 'le_6_4',
          'heightCm': 170,
          'weightKg': 70,
          'hospitalisedLast3y': false,
        },
        // Under 18: no health answers, as hasHealthAnswers decides.
        {'role': 'child', 'age': 5, 'sumInsured': 500000},
      ],
    });
  });

  test('floater shares the proposer\'s sum insured, sent once', () {
    final f = _form()..members.first.age = '30';
    f.setMemberSumInsured(f.members.first, 1000000);
    f.setCoverType('floater');
    expect(f.sumInsured, 1000000);
    expect(f.rosterError, isNotNull, reason: 'a floater needs two members');
    f.addMember(YuvaRole.spouse)!.age = '29';
    expect(f.rosterError, isNull);
    final p = f.buildPayload();
    expect(p['sumInsured'], 1000000);
    for (final m in p['members'] as List) {
      expect((m as Map).containsKey('sumInsured'), isFalse);
    }
  });

  test('platinum adds the spouse; maternity only while it applies', () {
    final f = _form()..members.first.age = '30';
    final spouse = f.setPlan('platinum');
    expect(spouse?.role, YuvaRole.spouse);
    expect(f.platinumProblem, contains('Finish the spouse'));
    spouse!.age = '28';
    expect(f.platinumProblem, isNull);
    f.maternityLimit = 50000;
    expect(f.buildPayload()['maternityLimit'], 50000);

    f.removeMember(spouse);
    expect(f.maternityLimit, 0);
    expect(f.platinumProblem, yuvaPlatinumNeedsSpouse);
    expect(f.blockingMessage(f.inputProblems()), yuvaPlatinumNeedsSpouse);
  });

  test('members sort proposer, spouse, children; six at most', () {
    final f = _form();
    f.addMember(YuvaRole.child);
    f.addMember(YuvaRole.spouse);
    expect(f.members.map((m) => m.role), [
      YuvaRole.proposer,
      YuvaRole.spouse,
      YuvaRole.child,
    ]);
    expect(f.addMember(YuvaRole.spouse), isNull);
    for (var i = 0; i < 3; i++) {
      f.addMember(YuvaRole.child);
    }
    expect(f.members.length, yuvaMaxMembers);
    expect(f.canAddChild, isFalse);
    expect(f.memberTitle(f.members.last), 'Child 4');
  });

  test('ages are checked as the page checks them', () {
    final f = _form();
    final p = f.members.first..age = '46';
    expect(f.memberCheck(p).ageError, contains('covers ages 18 to 45'));
    p.age = '0';
    expect(f.memberCheck(p).ageError, yuvaAgeUnderOneMessage);

    final child =
        f.addMember(YuvaRole.child)!
          ..entryMode = 'dob'
          ..dob = '2026-10-01'; // 62 days before the start
    expect(f.memberCheck(child).ageError, contains('at least 91 days'));
    child.dob = '2000-01-01';
    expect(f.memberCheck(child).ageError, contains('covered up to 25'));
    child.dob = '2020-12-03';
    expect(f.memberAge(child), 5);
    expect(f.ageNote(child), 'Age 5 on 02-12-2026');
    expect(f.memberCheck(child).ok, isTrue);
  });

  test('height, weight and BMI', () {
    final f = _form();
    final p = f.members.first..age = '30';
    p.height = 100;
    expect(f.memberCheck(p).sizeError, 'Enter a height of 120 to 220 cm.');
    expect(f.memberCheck(p).badHeight, isTrue);
    p
      ..height = 180
      ..weight = 50;
    final check = f.memberCheck(p);
    expect(check.sizeError, startsWith('BMI 15.43 is below the minimum'));
    expect(check.problems, ['Proposer: BMI']);
  });

  test('riders: CI needs ages 18-55, unavailable riders are dropped', () {
    final f = _form();
    final child = f.addMember(YuvaRole.child)!..age = '20';
    f.members.first.age = '30';
    f.toggleRiderColumn('critical_illness');
    expect(f.columnState('critical_illness'), 'all');
    expect(child.riders, ['critical_illness']);

    child.age = '10';
    f.pruneAllRiders();
    expect(child.riders, isEmpty);
    expect(
      f.riderUnavailable(child, 'critical_illness'),
      'Entry ages 18 to 55 only; this member is 10.',
    );
    expect(
      f.columnState('critical_illness'),
      'all',
      reason: 'everyone still eligible has it',
    );
    f.toggleRiderColumn('critical_illness');
    expect(f.members.first.riders, isEmpty);
  });

  test('instalments round half-up to the paisa, as fmtInstalment', () {
    expect(formatInstalment('5645.083333333333333333333333'), '₹5,645.08');
    expect(formatInstalment('1000.005'), '₹1,000.01');
    expect(formatInstalment('12000'), '₹12,000');
    expect(
      paymentSentence({
        'instalments_in_first_year': 12,
        'first_year_instalment_amount': '5645.0833',
        'term_years': 2,
      }),
      '12 monthly payments of ₹5,645.08, all in the first year.',
    );
    expect(
      paymentSentence({
        'instalments_in_first_year': 1,
        'first_year_instalment_amount': '8123.00',
        'term_years': 1,
      }),
      'One yearly payment of ₹8,123.',
    );
  });
}
