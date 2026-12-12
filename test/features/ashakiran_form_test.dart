import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:insureflowai/features/calculator/ashakiran/domain/ashakiran_form.dart';
import 'package:insureflowai/features/calculator/ashakiran/domain/ashakiran_result.dart';

AshakiranForm _form() => AshakiranForm(clock: () => DateTime(2026, 12, 2));

void main() {
  test('starts as the page does: proposer and a Daughter, Zone II, 5 Lakh', () {
    final f = _form();
    expect(f.zone, 'II');
    expect(f.sumInsured, '500000');
    expect(f.policyStartDate, '2026-12-02');
    expect(f.cataractCover, 'no');
    expect(f.members, hasLength(2));
    expect(f.members[0].isProposer, isTrue);
    expect(f.members[0].gender, '');
    expect(f.members[1].relationship, 'daughter');
    expect(f.members[1].gender, 'female');
    expect(f.memberTitle(f.members[0]), 'Proposer');
    expect(f.memberTitle(f.members[1]), 'Family member 1');
    expect(f.memberCountText, '2 members');
    expect(f.blockingProblem, "Enter the proposer's date of birth or age.");
    expect(f.cataractOffered, isFalse);
    expect(
      f.cataractReason,
      'Offered only for sum insured ₹8, 10, 12 or 15 Lakh.',
    );
  });

  test('the payload matches buildPayload field for field', () {
    final f = _form();
    f.setAge(f.proposer, '40');
    f.members[1]
      ..name = ' Meera '
      ..age = '10';
    expect(f.blockingProblem, isNull);
    expect(f.buildPayload(), {
      'name': '',
      'age': '40',
      'zone': 'II',
      'sumInsured': '500000',
      'policyStartDate': '2026-12-02',
      'cataractCover': 'no',
      'familyMembers': [
        {
          'relationship': 'daughter',
          'name': 'Meera',
          'age': '10',
          'gender': 'female',
        },
      ],
    });
  });

  test('a date of birth wins over the age; riders in catalogue order', () {
    final f =
        _form()
          ..sumInsured = '1000000'
          ..cataractCover = 'yes';
    f.setDob(f.proposer, '1985-06-15');
    expect(f.proposer.age, '41');
    f.proposer
      ..gender = 'male'
      ..riders.addAll(['modern_treatment', 'critical_illness']);
    final spouse = f.addMember(relationship: 'spouse')!;
    expect(spouse.gender, ''); // a Spouse's gender is not fixed
    spouse
      ..age = '38'
      ..gender = 'female'
      ..riders.add('maternity');
    final blank = f.addMember()!; // a third row, left blank
    expect(blank.relationship, 'daughter');
    final p = f.buildPayload();
    expect(p['dob'], '1985-06-15');
    expect(p.containsKey('age'), isFalse);
    expect(p['riders'], ['critical_illness', 'modern_treatment']);
    expect(p['familyMembers'], [
      {'relationship': 'daughter', 'name': '', 'gender': 'female'},
      {
        'relationship': 'spouse',
        'name': '',
        'age': '38',
        'gender': 'female',
        'riders': ['maternity'],
      },
      {'relationship': 'daughter', 'name': '', 'gender': 'female'},
    ]);
    // Only rows with a date of birth or an age are priced.
    expect(f.sentMembers.map((m) => m.uid), [f.proposer.uid, spouse.uid]);
    expect(f.cataractOffered, isTrue);

    // Typing an age clears the date; a new start date refreshes ages.
    f.setPolicyStartDate('2027-06-15');
    expect(f.proposer.age, '42');
    f.setAge(f.proposer, '50');
    expect(f.proposer.dob, '');
  });

  test('ageOn is completed years, null before birth', () {
    expect(AshakiranForm.ageOn('2000-12-03', '2026-12-02'), 25);
    expect(AshakiranForm.ageOn('2000-12-02', '2026-12-02'), 26);
    expect(AshakiranForm.ageOn('2027-01-01', '2026-12-02'), isNull);
    expect(AshakiranForm.ageOn('', '2026-12-02'), isNull);
  });

  test('one Spouse, three Daughters, five members', () {
    final f = _form();
    final d1 = f.members[1];
    final d2 = f.addMember()!;
    final d3 = f.addMember()!;
    expect([d2.relationship, d3.relationship], ['daughter', 'daughter']);
    // Daughters full: the next is the Spouse, and no one else may be a
    // Daughter; only the Spouse's own list offers Spouse.
    final s = f.addMember()!;
    expect(s.relationship, 'spouse');
    expect(f.relationshipEnabled(s, 'daughter'), isFalse);
    expect(f.relationshipEnabled(d1, 'daughter'), isTrue);
    expect(f.relationshipEnabled(d1, 'spouse'), isFalse);
    expect(f.relationshipEnabled(s, 'spouse'), isTrue);
    expect(f.isFull, isTrue);
    expect(f.addMember(), isNull);
    expect(
      f.memberLimitText,
      'New India Asha Kiran covers at most 5 members: the Proposer, Spouse '
      'and up to 3 Daughters.',
    );
    f.removeMember(d2);
    expect(f.memberTitle(d3), 'Family member 2');
    expect(
      f.memberLimitText,
      'Up to 5 members in total: the Proposer, one Spouse and up to 3 '
      'Daughters.',
    );
    expect(f.relationshipEnabled(s, 'daughter'), isTrue);
    f.removeMember(f.proposer);
    expect(f.members, hasLength(4));
  });

  test('the estimate lines are the panel\'s', () {
    final r = {
      'member_count': 2,
      'total_base': 11682.0,
      'gst': 0.0,
      'total_premium': 11291.0,
      'breakup': [
        {
          'code': 'base_0',
          'label': 'Proposer (Self), age 40 · ₹5 Lakh',
          'kind': 'charge',
          'amount': 10901.0,
        },
        {
          'code': 'base_1',
          'label': 'Daughter, age 10 · ₹5 Lakh',
          'kind': 'charge',
          'amount': 781.0,
        },
        {
          'code': 'total_base',
          'label': 'Total base premium',
          'kind': 'subtotal',
          'amount': 11682.0,
        },
        {
          'code': 'girl_child_1',
          'label': 'Girl child discount · Daughter (50%)',
          'kind': 'discount',
          'amount': 391.0,
        },
        {'code': 'gst', 'label': 'GST (nil)', 'kind': 'charge', 'amount': 0.0},
        {
          'code': 'total',
          'label': 'Total premium',
          'kind': 'total',
          'amount': 11291.0,
        },
      ],
      'policy_rider_options': [
        {'code': 'cataract_revision', 'amount': 1200.0},
      ],
    };
    expect(estimateCaption(r), 'Total premium · 2 members · 1 year');
    expect(
      [for (final l in estimateLines(r)) '${l.label}=${l.amount}'],
      [
        'Base premium=₹11,682',
        'Girl child discount · Daughter (50%)=− ₹391',
        'GST (nil)=₹0',
      ],
    );
    expect(breakupLines(r), hasLength(6));
    expect(cataractAmountText(r), '₹1,200 for 2 members, 1 year');
    expect(
      removedText([
        {'code': 'x', 'label': 'Critical Illness', 'reason': 'Too young.'},
      ]),
      'Critical Illness removed: Too young.',
    );
  });

  // Writes the payloads used for the parity check against the live backend.
  test('parity payloads', () {
    final out = Platform.environment['ASHAKIRAN_PARITY_OUT'];
    if (out == null) return;
    final a = _form();
    a.setAge(a.proposer, '40');
    a.members[1].age = '10';

    final b =
        _form()
          ..zone = 'I'
          ..sumInsured = '1000000'
          ..cataractCover = 'yes';
    b.setDob(b.proposer, '1985-06-15');
    b.proposer.riders.add('critical_illness');
    b.setDob(b.members[1], '2012-03-01');
    b.members[1].riders.add('pre_post');
    b.addMember(relationship: 'spouse')!
      ..age = '45'
      ..gender = 'female';
    b.addMember()!.age = '8';
    b.addMember()!.age = '15';

    final c = _form()..zone = 'III';
    c.setAge(c.proposer, '62');
    c.members[1].relationship = 'spouse';
    c.members[1].gender = 'female';
    c.members[1].age = '58';

    File(out).writeAsStringSync(
      jsonEncode([a.buildPayload(), b.buildPayload(), c.buildPayload()]),
    );
  });
}
