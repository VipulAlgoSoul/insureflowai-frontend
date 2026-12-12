import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:insureflowai/features/calculator/mediclaim/domain/mediclaim_form.dart';

MediclaimForm _form() => MediclaimForm(clock: () => DateTime(2026, 12, 2));

void main() {
  test('defaults: Zone 2, today, 1 year, a blank Basic 5L Proposer', () {
    final f = _form();
    expect(f.buildPayload(), {
      'zone': 'zone2',
      'policyStartDate': '2026-12-02',
      'policyTerm': '1',
      'members': [
        {'relationship': 'proposer', 'plan': 'basic', 'sumInsured': '500000'},
      ],
    });
    expect(f.endDateText, '01 Dec 2027');
    expect(f.memberCountText, '1 member');
  });

  test('new cards: Spouse while there is none, then Members; max six', () {
    final f = _form();
    final a = f.addMember()!;
    final b = f.addMember()!;
    expect(a.relationship, 'spouse');
    expect(b.relationship, 'member');
    expect(f.title(b), 'Member 1');
    expect(f.spouseOptionDisabled(b), isTrue);
    expect(f.spouseOptionDisabled(a), isFalse);
    f.removeMember(a);
    expect(f.spouseOptionDisabled(b), isFalse);
    final c = f.addMember()!;
    expect(c.relationship, 'spouse');
    f.addMember();
    f.addMember();
    f.addMember();
    expect(f.isFull, isTrue);
    expect(f.addMember(), isNull);
    expect(f.title(f.members.last), 'Member 4');
    f.removeMember(f.members.first); // never the Proposer
    expect(f.members.first.isProposer, isTrue);
  });

  test('plan change resets the sum insured; dob fills the age', () {
    final f = _form();
    final p = f.members.first;
    f.setPlan(p, 'uplift');
    expect(p.sumInsured, '2500000');
    f.setDob(p, '1986-12-03');
    expect(p.age, '39');
    f.setStartDate('2026-12-03');
    expect(p.age, '40');
    expect(f.memberEntry(p), {
      'relationship': 'proposer',
      'plan': 'uplift',
      'sumInsured': '2500000',
      'dob': '1986-12-03',
    });
    // Typing an age replaces the date.
    f.setAge(p, '41');
    expect(p.dob, '');
    expect(f.memberEntry(p)['age'], '41');
    // A date after the start leaves the age blank.
    f.setDob(p, '2027-01-01');
    expect(p.age, '');
  });

  test('riders go in the server order; deductible as a string', () {
    final f = _form();
    final p = f.members.first;
    f.setAge(p, '40');
    p.gender = 'female';
    f.setRider(p, 'modern_treatment', true);
    f.setRider(p, 'critical_illness', true);
    f.setDeductible(p, '10000');
    expect(f.memberEntry(p), {
      'relationship': 'proposer',
      'plan': 'basic',
      'sumInsured': '500000',
      'age': '40',
      'gender': 'female',
      'riders': ['critical_illness', 'modern_treatment'],
      'deductible': '10000',
    });
  });

  test('applyResult: server ages, rider options, removed riders', () {
    final f = _form();
    final p = f.members.first;
    f.setDob(p, '1986-06-01');
    f.setRider(p, 'maternity', true);
    p.deductible = '10000';
    final removed = f.applyResult({
      'members': [
        {
          'age': 40,
          'rider_options': [
            {
              'code': 'restoration',
              'label': 'Restoration of Sum Insured',
              'note': '',
              'amount': 553.0,
            },
            {
              'code': 'deductible',
              'label': 'Deductible Rider',
              'note': '',
              'levels': [
                {'deductible': 10000, 'amount': 1575.0},
              ],
            },
          ],
          'riders_removed': [
            {
              'code': 'maternity',
              'label': 'Maternity',
              'reason': 'Women only.',
            },
            {'code': 'deductible', 'label': 'Deductible Rider', 'reason': 'x'},
          ],
        },
      ],
    });
    expect(removed, isTrue);
    expect(p.age, '40');
    expect(p.riders, isEmpty);
    expect(p.deductible, '');
    expect(
      p.riderNote,
      'Maternity removed: Women only. Deductible Rider removed: x',
    );
    expect(p.riderOptions.map((o) => o.code), ['restoration', 'deductible']);
    expect(p.riderOptions.last.levels, [(10000, 1575.0)]);
    f.setRider(p, 'restoration', true);
    expect(p.riderNote, '');
  });

  test('parity payloads (printed for the backend check)', () {
    final one = _form();
    final p = one.members.first;
    one.setAge(p, '40');
    p.gender = 'female';
    one.policyTerm = '2';
    one.setRider(p, 'critical_illness', true);
    one.setRider(p, 'maternity', true);
    one.setDeductible(p, '10000');

    final family =
        _form()
          ..zone = 'zone1'
          ..policyTerm = '3';
    family.setDob(family.members.first, '1980-04-15');
    final s = family.addMember()!;
    family.setPlan(s, 'uplift');
    s.sumInsured = '10000000';
    family.setAge(s, '44');
    family.setRider(s, 'day1_protection', true);
    final m = family.addMember()!;
    family.setAge(m, '12');
    m.sumInsured = '300000';

    final blank = _form()..addMember();

    for (final f in [one, family, blank]) {
      // ignore: avoid_print
      print('PAYLOAD ${jsonEncode(f.buildPayload())}');
    }
    expect(family.buildPayload()['members'], hasLength(3));
  });
}
