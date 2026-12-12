import 'package:flutter_test/flutter_test.dart';
import 'package:insureflowai/features/renewals/data/renewal_store.dart';
import 'package:insureflowai/features/renewals/domain/register_parser.dart';
import 'package:insureflowai/features/renewals/domain/renewal.dart';
import 'package:sqlite3/sqlite3.dart';

/// The store on plain in-memory SQLite: encryption is SQLCipher's job on
/// the phone (checked by RenewalRegister); the rows behave the same.
final _now = DateTime.utc(2026, 12, 11, 9);

ParsedRenewal _policy(
  String policy, {
  int day = 20,
  int premium = 100000,
  String name = 'Test Person',
}) => ParsedRenewal(
  sourceRow: 1,
  policyNumber: policy,
  clientName: name,
  expiryDate: DateTime.utc(2026, 12, day),
  policyExpiryDate: DateTime.utc(2026, 12, day),
  odExpiryDate: null,
  contactNumber: '9000000001',
  productCode: 'PC',
  productName: 'Private Car',
  registrationNo: 'KL07AB1234',
  insuredCode: 'PH1',
  insuredPinCode: '682001',
  operatingOffice: '762401',
  sumInsuredPaise: 0,
  grossPremiumPaise: premium,
  gstPaise: 18000,
);

ParsedRegister _register(
  List<ParsedRenewal> rows, {
  int month = 12,
  int year = 2026,
}) => ParsedRegister(
  month: DateTime.utc(year, month),
  rows: rows,
  skipped: 0,
  warnings: const [],
  partyCode: 'AG12345678',
  partyName: 'Sample Agent',
);

void main() {
  late RenewalStore store;

  setUp(() => store = RenewalStore(sqlite3.openInMemory()));
  tearDown(() => store.close());

  test('an import adds the month as Draft and records the register', () {
    final s = store.replaceMonth(
      _register([_policy('A'), _policy('B')]),
      fileName: 'dec.xlsx',
      now: _now,
    );
    expect((s.added, s.updated, s.removed), (2, 0, 0));
    final rows = store.month('2026-12');
    expect(rows.map((r) => r.status).toSet(), {RenewalStatus.draft});
    expect(rows.first.netPremiumPaise, 118000);
    final info = store.registers()['2026-12']!;
    expect(info.fileName, 'dec.xlsx');
    expect(info.rowCount, 2);
  });

  test('importing again keeps status and notes, takes the new figures and '
      'removes policies no longer in the report', () {
    store.replaceMonth(
      _register([_policy('A'), _policy('B'), _policy('C')]),
      fileName: 'dec.xlsx',
      now: _now,
    );
    final a = store.month('2026-12').firstWhere((r) => r.policyNumber == 'A');
    store.setStatus(a.id, RenewalStatus.approved, now: _now);
    store.setNotes(a.id, '  Call after 5 pm ', now: _now);

    final s = store.replaceMonth(
      _register([_policy('A', premium: 250000), _policy('B'), _policy('D')]),
      fileName: 'dec-v2.xlsx',
      now: _now,
    );
    expect((s.added, s.updated, s.removed), (1, 2, 1));

    final rows = {for (final r in store.month('2026-12')) r.policyNumber: r};
    expect(rows.keys.toSet(), {'A', 'B', 'D'});
    expect(rows['A']!.id, a.id);
    expect(rows['A']!.status, RenewalStatus.approved);
    expect(rows['A']!.notes, 'Call after 5 pm');
    expect(rows['A']!.grossPremiumPaise, 250000);
    expect(rows['D']!.status, RenewalStatus.draft);
  });

  test('another month is left alone', () {
    store.replaceMonth(_register([_policy('A')]), fileName: 'dec', now: _now);
    store.replaceMonth(
      _register([_policy('J')], month: 1, year: 2027),
      fileName: 'jan',
      now: _now,
    );
    store.replaceMonth(_register([_policy('B')]), fileName: 'dec2', now: _now);
    expect(store.month('2027-01').single.policyNumber, 'J');
    expect(store.month('2026-12').single.policyNumber, 'B');
  });

  test('WhatsApp moves only Draft to Contacted', () {
    store.replaceMonth(_register([_policy('A')]), fileName: 'dec', now: _now);
    final id = store.month('2026-12').single.id;
    expect(store.markContacted(id, now: _now)!.status, RenewalStatus.contacted);
    store.setStatus(id, RenewalStatus.active, now: _now);
    expect(store.markContacted(id, now: _now)!.status, RenewalStatus.active);
  });

  test('any status may follow any other; unknown ones are refused', () {
    store.replaceMonth(_register([_policy('A')]), fileName: 'dec', now: _now);
    final id = store.month('2026-12').single.id;
    store.setStatus(id, RenewalStatus.lost, now: _now);
    expect(
      store.setStatus(id, RenewalStatus.draft, now: _now)!.status,
      'pending',
    );
    expect(() => store.setStatus(id, 'paid', now: _now), throwsArgumentError);
  });

  test('ended months are deleted; clear removes everything', () {
    store.replaceMonth(
      _register([_policy('N')], month: 11),
      fileName: 'nov',
      now: _now,
    );
    store.replaceMonth(_register([_policy('A')]), fileName: 'dec', now: _now);
    expect(store.pruneBefore('2026-12'), 1);
    expect(store.registers().keys, ['2026-12']);
    store.clear();
    expect(store.all(), isEmpty);
    expect(store.registers(), isEmpty);
  });

  group('findInRegister (LashwanaAI document card)', () {
    List<RenewalRow> rows() {
      store.replaceMonth(
        _register([
          _policy('7624-0131 2501 0001', name: 'Ravi Kumar'),
          _policy('B', name: 'Other Person'),
        ]),
        fileName: 'dec.xlsx',
        now: _now,
      );
      return store.all();
    }

    test('matches the policy number ignoring spaces, dashes and case', () {
      final hit = findInRegister(rows(), policyNumber: '762401312501 0001');
      expect(hit?.clientName, 'Ravi Kumar');
    });

    test('matches the registration when the policy number differs', () {
      final hit = findInRegister(
        rows(),
        policyNumber: 'NOT-THERE',
        registrationNo: 'kl-07-ab-1234',
      );
      expect(hit, isNotNull);
    });

    test('blank numbers or no match give nothing', () {
      expect(findInRegister(rows()), isNull);
      expect(findInRegister(rows(), policyNumber: 'ZZZ'), isNull);
      expect(findInRegister(const [], policyNumber: 'B'), isNull);
    });
  });
}
