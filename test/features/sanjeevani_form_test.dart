import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:insureflowai/features/calculator/sanjeevani/domain/sanjeevani_form.dart';
import 'package:insureflowai/features/calculator/sanjeevani/presentation/sanjeevani_screen.dart';

SanjeevaniForm _form() => SanjeevaniForm(clock: () => DateTime(2026, 12, 2));

/// The three payloads used for the web/API parity check (printed by the last
/// test, then posted to both routes in a rolled-back Django shell).
Map<String, Map<String, dynamic>> parityPayloads() {
  // 1. Individual, annual, location discount, loading and a rider.
  final a = _form()..outsideMetro = true;
  final p = a.members.first;
  a.setAge(p, '40');
  p.loading = true;
  a.setRider(p, 'critical_illness', true);
  final son = a.addMember()!;
  a.setRelationship(son, 'son');
  a.setAge(son, '10');
  son.sumInsured = 300000;

  // 2. Floater of three, monthly, dates of birth.
  final b =
      _form()
        ..mode = 'floater'
        ..sumInsured = 1000000;
  b.setPaymentTerm('monthly');
  b.setDob(b.members.first, '1980-05-15');
  final spouse = b.addMember()!;
  b.setAge(spouse, '45');
  final daughter = b.addMember()!;
  b.setRelationship(daughter, 'daughter');
  b.setDob(daughter, '2015-03-01');
  b.setName(daughter, 'Anu');

  // 3. A renewal past the entry age, with a father on the policy.
  final c = _form()..isRenewal = true;
  c.setAge(c.members.first, '70');
  c.members.first.gender = 'male';
  final father = c.addMember()!;
  c.setRelationship(father, 'father');
  c.setAge(father, '92');

  return {
    'individual': a.buildPayload(),
    'floater': b.buildPayload(),
    'renewal': c.buildPayload(),
  };
}

void main() {
  test('starts as the page does: one Proposer, annual, individual', () {
    final f = _form();
    expect(f.policyStartDate, '2026-12-02');
    expect(f.members.single.isProposer, isTrue);
    expect(f.memberTitle(f.members.single), 'Proposer');
    expect(f.memberCountLabel, '1 member');
    expect(f.buildPayload(), {
      'mode': 'individual',
      'paymentTerm': 'annual',
      'policyStartDate': '2026-12-02',
      'isRenewal': false,
      'outsideMetro': false,
      'members': [
        {'relationship': 'proposer', 'name': '', 'sumInsured': '500000'},
      ],
    });
  });

  test('buildPayload matches the web field for field', () {
    final p = parityPayloads();
    expect(p['individual'], {
      'mode': 'individual',
      'paymentTerm': 'annual',
      'policyStartDate': '2026-12-02',
      'isRenewal': false,
      'outsideMetro': true,
      'members': [
        {
          'relationship': 'proposer',
          'name': '',
          'age': '40',
          'sumInsured': '500000',
          'loading': true,
          'riders': ['critical_illness'],
        },
        {
          'relationship': 'son',
          'name': '',
          'age': '10',
          'gender': 'male',
          'sumInsured': '300000',
        },
      ],
    });
    expect(p['floater'], {
      'mode': 'floater',
      'paymentTerm': 'monthly',
      'policyStartDate': '2026-12-02',
      'isRenewal': false,
      'outsideMetro': false,
      'members': [
        {'relationship': 'proposer', 'name': '', 'dob': '1980-05-15'},
        {'relationship': 'spouse', 'name': '', 'age': '45'},
        {
          'relationship': 'daughter',
          'name': 'Anu',
          'dob': '2015-03-01',
          'gender': 'female',
        },
      ],
      'sumInsured': '1000000',
    });
  });

  test('a date of birth fills the age; a typed age clears the date', () {
    final f = _form();
    final m = f.members.first;
    f.setDob(m, '1990-12-03');
    expect(m.age, '35');
    f.setPolicyStartDate('2026-12-03');
    expect(m.age, '36');
    f.setAge(m, '50');
    expect(m.dob, '');
    expect(f.buildPayload()['members'][0]['age'], '50');
    expect(SanjeevaniForm.ageOn('2030-01-01', '2026-12-02'), isNull);
  });

  test('new members take the first relationship that is not full', () {
    final f = _form();
    final first = f.addMember()!;
    expect(first.relationship, 'spouse');
    final second = f.addMember()!;
    expect(second.relationship, 'son');
    expect(second.gender, 'male');
    expect(f.memberTitle(second), 'Member 3');
    // The Spouse is full: not offered on the other cards, kept on its own.
    expect(f.relationshipOffered(second, 'spouse'), isFalse);
    expect(f.relationshipOffered(first, 'spouse'), isTrue);
    f.setRelationship(second, 'mother');
    expect(second.gender, 'female');
    // Up to ten people; the Proposer is never removed.
    while (f.addMember() != null) {}
    expect(f.members, hasLength(sanjeevaniMaxMembers));
    expect(f.canAddMember, isFalse);
    f.removeMember(f.members.first);
    expect(f.members, hasLength(sanjeevaniMaxMembers));
  });

  test('riders: annual only, sent in catalogue order', () {
    final f = _form();
    final m = f.members.first;
    f.setRider(m, 'modern_treatment', true);
    f.setRider(m, 'critical_illness', true);
    expect(f.buildPayload()['members'][0]['riders'], [
      'critical_illness',
      'modern_treatment',
    ]);
    f.setPaymentTerm('quarterly');
    expect(m.riders, isEmpty);
    f.setRider(m, 'critical_illness', true);
    expect(m.riders, isEmpty);
    expect(f.showsRiders(m), isTrue);
  });

  test('applyResult: server ages, rider options, removed riders', () {
    final f = _form();
    final m = f.members.first;
    f.setDob(m, '1986-06-01');
    f.setRider(m, 'maternity', true);
    final removedAny = f.applyResult(
      {
        'riders_available': true,
        'members': [
          {
            'age': 41,
            'rider_options': [
              {'code': 'pre_post', 'label': 'Pre & Post', 'amount': 385.0},
            ],
            'riders_removed': [
              {
                'code': 'maternity',
                'label': 'Maternity',
                'reason': 'Not for this member.',
              },
            ],
          },
        ],
      },
      [m.uid],
    );
    expect(removedAny, isTrue);
    expect(m.age, '41');
    expect(m.riders, isEmpty);
    expect(m.riderOptions.single['code'], 'pre_post');
    expect(m.riderNote, 'Maternity removed: Not for this member.');
    f.setRider(m, 'pre_post', true);
    expect(m.riderNote, '');
  });

  test('estimate lines add up as the panel shows them', () {
    final r = {
      'members_premium': 14406.0,
      'gst': 0.0,
      'instalments_per_year': 12,
      'yearly_total': 12000.0,
      'premium_period': 'per month',
      'mode_label': 'Individual',
      'payment_term_label': 'Monthly',
      'member_count': 2,
      'breakup': [
        {'code': 'base_0', 'label': 'P', 'kind': 'charge', 'amount': 7700.0},
        {
          'code': 'location_discount',
          'label': 'Location discount (20%)',
          'kind': 'discount',
          'amount': 2881.0,
        },
        {
          'code': 'member_0_pre_post',
          'label': 'Pre · Proposer',
          'kind': 'charge',
          'amount': 381.0,
        },
        {'code': 'total', 'label': 'Total', 'kind': 'total', 'amount': 1000.0},
      ],
    };
    expect(estimateLines(r), [
      ("Members' premium", '₹14,406', false),
      ('Location discount (20%)', '− ₹2,881', true),
      ('Pre · Proposer', '₹381', false),
      ('GST (nil)', '₹0', false),
    ]);
    expect(breakupLines(r).last, ('Total', '₹1,000 per month', 'total'));
    expect(
      estimateCaption(r),
      'Total premium · Individual · Monthly · 2 members',
    );
    expect(estimateYear(r), '₹12,000 over the year (12 instalments)');
  });

  test('parity payloads (printed for the backend check)', () {
    // ignore: avoid_print
    print('PARITY ${jsonEncode(parityPayloads())}');
  });
}
