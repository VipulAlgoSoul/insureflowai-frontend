import 'dart:typed_data';

import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insureflowai/features/renewals/data/xlsx_reader.dart';
import 'package:insureflowai/features/renewals/domain/register_parser.dart';
import 'package:insureflowai/features/renewals/domain/renewal.dart';

/// Made with openpyxl in the server's own test layout
/// (`agent_new_india_workbook_upload`), with made-up people. The expected
/// values below are what the server's `parse_new_india_xlsx` returns for it.
final _fixture = File('test/fixtures/renewals/agent_register_jan_2027.xlsx');
final _today = DateTime.utc(2026, 12, 11);

const _headers = [
  'Operating Office', 'Lob Description', 'Policy Number', 'Product Code', //
  'Product Name', 'Policy Expiry Date', 'Policy Holder Code', 'Insured Name',
  'Insured Pin Code', 'Insured Telephone 3', 'Sum Insured', 'Gross Premium',
  'Service Tax', 'Registration No', 'OD Expiry Date',
];

/// A minimal sheet: the report heading, then [rows] under the headers.
List<List<Object?>> _sheet(
  List<List<Object?>> rows, {
  String party = 'AG12345678',
  List<String> headers = _headers,
  String from = '01-Jan-2027',
  String to = '31-Jan-2027',
}) => [
  ['THE NEW INDIA ASSURANCE COMPANY LTD.'],
  ['Policy Expiry Register Report From', from, 'to', to],
  ['Party Code :', null, party, 'Party Name :', 'Sample Agent'],
  headers,
  ...rows,
];

List<Object?> _row({
  String policy = 'P-1',
  String name = 'Test Person',
  Object? expiry = '10-Jan-2027',
  Object? phone = '9000000001',
  Object? premium = '1,000.00',
  Object? od = '',
}) => [
  '762401', '31 MOTOR', policy, 'PC', 'Private Car', expiry, 'PH1', name, //
  '682001', phone, 100000, premium, '180.00', 'KL07AB1234', od,
];

ParsedRegister _parse(List<List<Object?>> sheet, {String code = 'AG12345678'}) =>
    parseAgentRegister(sheet, agentCode: code, today: _today);

Matcher _rejected(String message) => throwsA(
  isA<RegisterRejected>().having((e) => e.message, 'message', message),
);

void main() {
  group('the server sample file', () {
    late ParsedRegister parsed;

    setUpAll(() {
      final sheet = readSingleSheetXlsx(_fixture.readAsBytesSync());
      parsed = _parse(sheet);
    });

    test('reads the same rows the server does', () {
      expect(parsed.month, DateTime.utc(2027, 1));
      expect(parsed.partyCode, 'AG12345678');
      expect(parsed.rows.map((r) => r.policyNumber), [
        '76240131260100000001',
        '76240131260100000002',
        '76240131260100000003',
        '76240131260100000004',
      ]);
      // Grand total, the row without a policy number, the exact repeat.
      expect(parsed.skipped, 3);
      expect(parsed.warnings, [
        'Row 13: duplicate identical policy identity ignored.',
      ]);
    });

    test('dates, mobiles and money match the server', () {
      final [a, b, c, d] = parsed.rows;
      expect(a.clientName, 'Mr. Arun Test');
      expect(a.expiryDate, DateTime.utc(2027, 1, 5));
      expect(a.contactNumber, '9000000001');
      expect(a.sumInsuredPaise, 50000000);
      expect(a.grossPremiumPaise, 1245000);
      expect(a.gstPaise, 224100);
      expect(a.netPremiumPaise, 1469100);

      expect(b.contactNumber, '9000000002'); // "+91 90000 00002"
      expect(b.grossPremiumPaise, 120050); // the number 1200.5
      expect(b.gstPaise, 21609);
      expect(b.netPremiumPaise, 141659);

      // Policy expiry is in March; the OD expiry falls in January.
      expect(c.policyExpiryDate, DateTime.utc(2027, 3, 10));
      expect(c.expiryDate, DateTime.utc(2027, 1, 15));
      expect(c.contactNumber, '');

      expect(d.contactNumber, '9000000004'); // "09000000004"
    });
  });

  group('refusals', () {
    test('another agent\'s report', () {
      expect(
        () => _parse(_sheet([_row()]), code: 'AG87654321'),
        _rejected('Agent file Party Code does not match the logged-in Agent.'),
      );
    });

    test('an account without an agent code', () {
      expect(
        () => _parse(_sheet([_row()]), code: ''),
        _rejected(
          'Your account does not have a valid configured Agent Code; contact administrator.',
        ),
      );
    });

    test('a month outside this month and the next two', () {
      expect(
        () => _parse(
          _sheet(
            [_row(expiry: '10-Apr-2027')],
            from: '01-Apr-2027',
            to: '30-Apr-2027',
          ),
        ),
        _rejected(
          "This report is for Apr '27. Only Dec '26, Jan '27, Feb '27 can be imported now.",
        ),
      );
    });

    test('part of a month', () {
      expect(
        () => _parse(_sheet([_row()], to: '15-Jan-2027')),
        _rejected(
          'Report date range is not a complete monthly register: 01-Jan-2027 to 15-Jan-2027.',
        ),
      );
    });

    test('a policy expiring outside the report month', () {
      expect(
        () => _parse(_sheet([_row(), _row(policy: 'P-2', expiry: '02-Feb-2027')])),
        _rejected(
          'Policy Expiry Date or OD Expiry Date must belong to report month 2027-01; mismatches at row(s) 6.',
        ),
      );
    });

    test('missing columns are named', () {
      final headers = [..._headers]..remove('Insured Telephone 3');
      expect(
        () => _parse(_sheet([_row()], headers: headers)),
        _rejected('Missing required New India header(s): Insured Telephone 3.'),
      );
    });

    test('a premium that is not a number', () {
      expect(
        () => _parse(_sheet([_row(premium: 'about 1000')])),
        _rejected('Row 5: malformed Gross Premium.'),
      );
    });

    test('the same policy twice with different details', () {
      expect(
        () => _parse(_sheet([_row(), _row(name: 'Someone Else')])),
        _rejected('Conflicting duplicate policy identity found at row 6.'),
      );
    });

    test('a report with no policies', () {
      expect(
        () => _parse(_sheet([])),
        _rejected('This report has no policies. Nothing was changed.'),
      );
    });
  });

  group('cell values', () {
    test('mobiles', () {
      expect(normalizeIndianMobile('98765 43210'), '9876543210');
      expect(normalizeIndianMobile('919876543210'), '9876543210');
      expect(normalizeIndianMobile('09876543210'), '9876543210');
      expect(normalizeIndianMobile(9876543210), '9876543210');
      expect(normalizeIndianMobile('0484 2345678'), ''); // a landline
      expect(normalizeIndianMobile('5876543210'), '');
    });

    test('dates in every format the report uses', () {
      final jan5 = DateTime.utc(2027, 1, 5);
      expect(parseSourceDate('05-Jan-2027'), jan5);
      expect(parseSourceDate('5-jan-27'), jan5);
      expect(parseSourceDate('05/01/2027'), jan5); // day first
      expect(parseSourceDate('05-01-2027'), jan5);
      expect(parseSourceDate('2027-01-05'), jan5);
      expect(parseSourceDate('05 Jan 2027'), jan5);
      expect(parseSourceDate('01/31/2027'), DateTime.utc(2027, 1, 31));
      expect(parseSourceDate(46392), jan5); // an Excel date number
      expect(parseSourceDate('31-Feb-2027'), isNull);
      // The heading reads slashes month first.
      expect(parseMetadataDate('01/05/2027'), jan5);
    });

    test('money rounds half to even, as the server did', () {
      int paise(Object v) =>
          _parse(_sheet([_row(premium: v)])).rows.single.grossPremiumPaise;
      expect(paise('1200.505'), 120050);
      expect(paise('1200.515'), 120052);
      expect(paise('12,34,567'), 123456700);
      expect(paise(99.99), 9999);
    });
  });

  group('xlsx reader', () {
    test('refuses a file that is not a workbook', () {
      expect(
        () => readSingleSheetXlsx(Uint8List.fromList('hello'.codeUnits)),
        throwsA(isA<XlsxReadError>()),
      );
    });

    test('refuses a workbook with two sheets', () {
      final archive =
          Archive()..add(
            ArchiveFile.string(
              'xl/workbook.xml',
              '<workbook><sheets><sheet name="A" r:id="rId1" '
                  'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"/>'
                  '<sheet name="B" r:id="rId2" '
                  'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"/>'
                  '</sheets></workbook>',
            ),
          );
      final bytes = Uint8List.fromList(ZipEncoder().encode(archive));
      expect(
        () => readSingleSheetXlsx(bytes),
        throwsA(
          isA<XlsxReadError>().having(
            (e) => e.message,
            'message',
            contains('exactly one worksheet'),
          ),
        ),
      );
    });

    test('keeps row numbers and column positions', () {
      final rows = readSingleSheetXlsx(_fixture.readAsBytesSync());
      expect(rows[0], ['THE NEW INDIA ASSURANCE COMPANY LTD.']);
      expect(rows[5], isEmpty); // the blank sixth row
      expect(rows[7][3], 'Policy Number'); // after the blank third column
    });
  });

  group('register rules', () {
    RenewalRow row(int days, {String status = RenewalStatus.draft, int id = 1}) =>
        RenewalRow(
          id: id,
          month: '2026-12',
          policyNumber: 'P-$id',
          clientName: 'Mrs. Meena $id',
          expiryDate: _today.add(Duration(days: days)),
          policyExpiryDate: _today.add(Duration(days: days)),
          contactNumber: '9876543210',
          status: status,
        );

    test('urgency and countdown', () {
      expect(row(-2).urgency(_today), 'expired');
      expect(row(-2).countdown(_today), 'Expired 2 days ago');
      expect(row(0).countdown(_today), 'Expires today');
      expect(row(7).urgency(_today), 'critical');
      expect(row(8).urgency(_today), 'nearing');
      expect(row(31).urgency(_today), 'upcoming');
      expect(row(61).urgency(_today), 'safe');
    });

    test('the Total tracked figures', () {
      final rows = [
        row(-1, id: 1),
        row(3, id: 2, status: RenewalStatus.contacted),
        row(10, id: 3),
        row(40, id: 4),
      ];
      expect(renewalKpis(rows, _today), {
        'total': 4,
        'critical': 1,
        'nearing': 1,
        'sent': 1,
      });
    });

    test('due, expired, search and status', () {
      final rows = [row(5, id: 2), row(-1, id: 1), row(2, id: 3)];
      expect(selectRenewals(rows, today: _today).map((r) => r.id), [3, 2]);
      expect(
        selectRenewals(rows, today: _today, expired: true).map((r) => r.id),
        [1],
      );
      expect(
        selectRenewals(rows, today: _today, query: 'p-3').map((r) => r.id),
        [3],
      );
      expect(
        selectRenewals(rows, today: _today, status: 'lost'),
        isEmpty,
      );
    });

    test('display name, links and money', () {
      final r = row(5);
      expect(r.displayName, 'Meena 1');
      expect(r.callLink, 'tel:+919876543210');
      expect(
        Uri.parse(r.whatsappLink).queryParameters['text'],
        'Dear Mrs. Meena 1, your policy P-1 expires on 16 Dec 2026. '
        'Please contact us to renew your policy at the earliest.',
      );
      expect(formatIndianPaise(1234567800), '1,23,45,678');
      expect(formatIndianPaise(1234550, places: 2), '12,345.50');
      expect(formatIndianPaise(50), '1');
    });

    test('three active months', () {
      expect(activeRegisterMonths(_today).map(monthLabel), [
        "Dec '26",
        "Jan '27",
        "Feb '27",
      ]);
      expect(
        activeRegisterMonths(DateTime.utc(2027, 11, 30)).map(monthKey),
        ['2027-11', '2027-12', '2028-01'],
      );
    });
  });
}
