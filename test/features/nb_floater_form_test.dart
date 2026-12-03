import 'package:flutter_test/flutter_test.dart';
import 'package:insureflowai/features/calculator/nb_floater/domain/nb_floater_form.dart';

NbFloaterForm _form() => NbFloaterForm(clock: () => DateTime(2026, 12, 2));

/// The payloads below are the ones the parity script sends to both the API
/// price route and the web calculate route.
const caseA = {
  'name': '',
  'age': '40',
  'zone': 'zone2',
  'sumInsured': '500000',
  'policyStartDate': '2026-12-02',
  'termYears': '1',
  'cataractCover': 'no',
  'familyMembers': [
    {'relationship': 'spouse', 'name': '', 'dob': '1988-03-15'},
  ],
  'policyRiders': <String>[],
  'deductible': '',
};

const caseB = {
  'name': 'Asha',
  'dob': '1980-06-01',
  'gender': 'female',
  'riders': ['critical_illness', 'maternity'],
  'zone': 'zone1',
  'sumInsured': '1000000',
  'policyStartDate': '2026-12-02',
  'termYears': '3',
  'cataractCover': 'yes',
  'familyMembers': [
    {
      'relationship': 'spouse',
      'name': '',
      'age': '48',
      'gender': 'male',
      'riders': ['pre_post'],
    },
    {'relationship': 'son', 'name': 'Ravi', 'dob': '2015-01-20'},
  ],
  'policyRiders': ['restoration'],
  'deductible': '10000',
};

const caseC = {
  'name': '',
  'age': '35',
  'zone': 'zone2',
  'sumInsured': '5000000',
  'policyStartDate': '2026-12-02',
  'termYears': '2',
  'cataractCover': 'no',
  'familyMembers': [
    {
      'relationship': 'daughter',
      'name': '',
      'age': '10',
      'riders': ['maternity'],
    },
    {'relationship': 'mother', 'name': ''},
  ],
  'policyRiders': <String>[],
  'deductible': '',
};

void main() {
  test('starts as the web page does', () {
    final f = _form();
    expect(f.startDate, '2026-12-02');
    expect(f.zone, 'zone2');
    expect(f.sumInsured, 500000);
    expect(f.termYears, 1);
    expect(f.cataractCover, 'no');
    expect(f.members, hasLength(2));
    expect(f.memberTitle(f.members[0]), 'Proposer');
    expect(f.memberTitle(f.members[1]), 'Family member 1');
    expect(f.members[1].relationship, 'spouse');
    expect(f.memberCountText, '2 members');
    expect(f.canPrice, isFalse);
    expect(f.policyOptions, isNull);
  });

  test('case A: age for the proposer, a date of birth for the spouse', () {
    final f = _form();
    f.setAge(f.members[0], '40');
    f.setDob(f.members[1], '1988-03-15');
    expect(f.members[1].age, '38'); // fillAgeFromDob
    expect(f.canPrice, isTrue);
    expect(f.buildPayload(), caseA);
  });

  test('case B: riders in catalogue order, cataract, deductible', () {
    final f =
        _form()
          ..zone = 'zone1'
          ..setSumInsured(1000000)
          ..termYears = 3
          ..cataractCover = 'yes';
    final p =
        f.members[0]
          ..name = 'Asha'
          ..gender = 'female';
    f.setDob(p, '1980-06-01');
    f.setMemberRider(p, 'maternity', true);
    f.setMemberRider(p, 'critical_illness', true);
    final spouse = f.members[1]..gender = 'male';
    f.setAge(spouse, '48');
    f.setMemberRider(spouse, 'pre_post', true);
    final son =
        f.addMember()!
          ..relationship = 'son'
          ..name = 'Ravi';
    f.setDob(son, '2015-01-20');
    f.setPolicyRider('restoration', true);
    f.setDeductible('10000');
    expect(f.buildPayload(), caseB);
  });

  test('case C: blank rows are still sent, in order', () {
    final f =
        _form()
          ..setSumInsured(5000000)
          ..termYears = 2;
    f.setAge(f.members[0], '35');
    final d = f.members[1]..relationship = 'daughter';
    f.setAge(d, '10');
    f.setMemberRider(d, 'maternity', true);
    f.addMember()!.relationship = 'mother';
    expect(f.filledCount, 2);
    expect(f.buildPayload(), caseC);
  });

  test('an age typed replaces the date of birth; start date re-ages', () {
    final f = _form();
    final m = f.members[1];
    f.setDob(m, '2000-12-03');
    expect(m.age, '25');
    f.setStartDate('2026-12-03');
    expect(m.age, '26');
    f.setAge(m, '30');
    expect(m.dob, '');
    expect(NbFloaterForm.ageOn('2030-01-01', '2026-12-02'), isNull);
  });

  test('cataract is offered only for the chart sums insured', () {
    final f = _form()..setSumInsured(800000);
    f.cataractCover = 'yes';
    expect(f.cataractOffered, isTrue);
    f.setSumInsured(2500000);
    expect(f.cataractOffered, isFalse);
    expect(f.cataractCover, 'no');
  });

  test('six members at most; the proposer stays', () {
    final f = _form();
    while (f.addMember() != null) {}
    expect(f.members, hasLength(6));
    expect(f.canAddMember, isFalse);
    f.removeMember(f.members.first);
    expect(f.members, hasLength(6));
    f.removeMember(f.members[2]);
    expect(f.memberTitle(f.members[2]), 'Family member 2');
  });

  test('renderRiders keeps the menus and unticks what the server left out', () {
    final f = _form();
    f.setAge(f.members[0], '35');
    final d = f.members[1];
    f.setAge(d, '10');
    f.setMemberRider(d, 'maternity', true);
    f.setPolicyRider('restoration', true);
    f.setDeductible('15000');
    final removed = f.renderRiders({
      'term_years': 2,
      'members': [
        {
          'age': 35,
          'rider_options': [
            {
              'code': 'pre_post',
              'label': 'Pre & Post',
              'note': '',
              'amount': 900.0,
            },
          ],
          'riders_removed': [],
        },
        {
          'age': 10,
          'rider_options': [],
          'riders_removed': [
            {
              'code': 'maternity',
              'label': 'Maternity',
              'reason': 'Maternity is for female members only.',
            },
          ],
        },
      ],
      'policy_rider_options': [
        {
          'code': 'deductible',
          'label': 'Deductible Rider',
          'note': '',
          'levels': [
            {'deductible': 10000, 'amount': 100.0},
          ],
        },
      ],
      'policy_riders_removed': [
        {'code': 'restoration', 'label': 'Restoration', 'reason': 'No.'},
      ],
    });
    expect(removed, isTrue);
    expect(d.riders, isEmpty);
    expect(
      d.riderNote,
      'Maternity removed: Maternity is for female members only.',
    );
    expect(f.showMemberRiders(d), isTrue); // the note keeps it open
    expect(f.memberOptions[f.members[0].uid]!.single.amount, 900);
    expect(f.policyRiders, isEmpty);
    expect(f.policyRiderNote, 'Restoration removed: No.');
    expect(f.deductibleOption!.levels.single, (10000, 100.0));
    expect(f.policyCheckboxes, isEmpty);
    expect(f.ridersTermText, '· amounts for 2 years');
    // Ticking any rider on the card clears its note.
    f.setMemberRider(d, 'pre_post', true);
    expect(d.riderNote, '');
  });

  test('applyServerAges shows the server age where there is a dob', () {
    final f = _form();
    f.setAge(f.members[0], '40');
    f.setDob(f.members[1], '1900-01-01');
    f.applyServerAges({
      'members': [
        {'age': 40},
        {'age': 100},
      ],
    });
    expect(f.members[1].age, '100');
  });

  test('estimate lines as renderEstimate draws them', () {
    final r = <String, dynamic>{
      'term_years': 2,
      'member_count': 2,
      'term_base_premium': 47248.0,
      'family_discount_pct': 5.0,
      'family_discount_amount': 2362.0,
      'long_term_discount_pct': 5.0,
      'long_term_discount_amount': 2474.0,
      'cataract_cover': true,
      'cataract_term_total': 2220.0,
      'gst': 0.0,
      'breakup': [
        {'code': 'total_base', 'label': 'x', 'kind': 'subtotal', 'amount': 1},
        {
          'code': 'deductible',
          'label': 'Deductible ₹10,000',
          'kind': 'discount',
          'amount': 3189.0,
        },
        {
          'code': 'member_0_maternity',
          'label': 'Maternity · Proposer (Self)',
          'kind': 'charge',
          'amount': 20000.0,
        },
      ],
    };
    expect(estimateCaption(r), 'Total premium · 2 members · 2 years');
    final lines = estimateLines(r);
    expect(lines.map((l) => l.label), [
      'Base premium (2 years)',
      'Family discount (2 members, 5%)',
      'Long-term discount (5%)',
      'Cataract cover',
      'Deductible ₹10,000',
      'Maternity · Proposer (Self)',
      'GST (nil)',
    ]);
    expect(lines.map((l) => l.discount), [
      false,
      true,
      true,
      false,
      true,
      false,
      false,
    ]);
  });
}
