import 'package:flutter_test/flutter_test.dart';
import 'package:insureflowai/core/privacy/pii_redactor.dart';

const _schedule = '''
THE NEW INDIA ASSURANCE CO. LTD.
Registered Office: New India Assurance Bldg., 87 M.G. Road, Fort, Mumbai - 400001
PRIVATE CAR PACKAGE POLICY - SCHEDULE
Policy No: 76010031240100001234
Insured Name: RAMESH KUMAR NAIR
Address: 12/345, Sreenilayam, MG Road
Ernakulam, Kochi - 682016
Mobile No: 9876543210
Email: ramesh.nair@gmail.com
Period of Insurance: 01/01/2026 to 31/12/2026
Registration No: KL07AB1234   Make/Model: MARUTI SWIFT VXI
Insured Declared Value (IDV): 500000
Sum Insured  Rs 500000
NCB: 25%
Total Premium: 12500
Nominee Name: SITA NAIR   Relationship: Spouse
PAN: ABCPN1234K
Dear Mr. Ramesh Kumar Nair, thank you for choosing us.
Branch Address: 2nd Floor, Kochi DO, Kochi - 682011
''';

void main() {
  group('a policy schedule', () {
    final r = PiiRedactor().redact(_schedule);

    test('takes out the client', () {
      for (final gone in [
        'RAMESH',
        'Ramesh',
        'SITA',
        'Sreenilayam',
        '9876543210',
        'ramesh.nair@gmail.com',
        'ABCPN1234K',
        '682016',
      ]) {
        expect(r.text, isNot(contains(gone)), reason: gone);
      }
      expect(r.text, contains('Insured Name: [NAME]'));
      expect(r.text, contains('Address: [ADDRESS]'));
      expect(r.text, contains('Mobile No: [PHONE]'));
      expect(r.text, contains('Email: [EMAIL]'));
      expect(r.text, contains('Nominee Name: [NAME]   Relationship: Spouse'));
      expect(r.text, contains('Dear Mr. [NAME], thank you'));
    });

    test('keeps what a quote needs', () {
      for (final kept in [
        'THE NEW INDIA ASSURANCE CO. LTD.',
        '76010031240100001234',
        'KL07AB1234',
        'MARUTI SWIFT VXI',
        '01/01/2026 to 31/12/2026',
        'Insured Declared Value (IDV): 500000',
        'Sum Insured  Rs 500000',
        'NCB: 25%',
        'Total Premium: 12500',
        // The insurer's and the branch's addresses are not the client's;
        // only a PIN code after a place name goes, which costs nothing.
        'Fort, Mumbai - [PIN]',
        'Branch Address: 2nd Floor, Kochi DO, Kochi - [PIN]',
      ]) {
        expect(r.text, contains(kept), reason: kept);
      }
    });

    test('counts what it took out', () {
      expect(r.removed['phone'], 1);
      expect(r.removed['email'], 1);
      expect(r.removed['pan'], 1);
      expect(r.removed['address'], 1);
      expect(r.removed['name'], greaterThanOrEqualTo(3));
      expect(r.summary, startsWith('${r.removed['name']} names, 1 address'));
    });
  });

  test("a renewal letter's To, block", () {
    final r = PiiRedactor().redact(
      'Date: 01/12/2026\nTo,\nMr. JOHN VARGHESE\nKallingal House, Aluva\n'
      'Ernakulam - 683101\n\nSub: Renewal of your policy',
    );
    expect(
      r.text,
      'Date: 01/12/2026\nTo,\n[ADDRESS]\n\nSub: Renewal of your policy',
    );
  });

  test('a name on the line after its label (OCR of a table)', () {
    final r = PiiRedactor().redact('Name of the Insured\nANITA GEORGE\nAge 34');
    expect(r.text, 'Name of the Insured\n[NAME]\nAge 34');
  });

  test('an address over several lines ends at the next field', () {
    final r = PiiRedactor().redact(
      'Communication Address:\nFlat No: 4B, Green Villa\nKakkanad\n'
      'Vehicle Make: HONDA',
    );
    expect(r.text, 'Communication Address:\n[ADDRESS]\nVehicle Make: HONDA');
  });

  test('phone numbers in their usual shapes', () {
    final r = PiiRedactor().redact(
      'Call +91 98765 43210 or 09876543210. Tel: 0484-2345678',
    );
    expect(r.text, 'Call [PHONE] or [PHONE]. Tel: [PHONE]');
  });

  test('a 10-digit policy or receipt number is not a phone', () {
    const text = 'Policy Number 9123456780\nReceipt No. 8123456789';
    expect(PiiRedactor().redact(text).text, text);
  });

  test('Aadhaar, spaced or labelled', () {
    final r = PiiRedactor().redact(
      'UID 2345 6789 0123\nAadhaar No: XXXXXXXX9012',
    );
    expect(r.text, 'UID [AADHAAR]\nAadhaar No: [AADHAAR]');
  });

  test('labels that are not a person keep their value', () {
    const text =
        'Insurer Name: Tata AIG\nProduct Name: Auto Secure\n'
        'Financier Name: HDFC Bank\nAgent Name - ';
    expect(PiiRedactor().redact(text).text, text);
  });

  test('client names from the renewal register, anywhere', () {
    final r = PiiRedactor(
      knownNames: ['Joseph Mathew', 'A K', '  '],
    ).redact('Vehicle of JOSEPH  MATHEW, parked at Aluva. A K Motors.');
    expect(r.text, 'Vehicle of [NAME], parked at Aluva. A K Motors.');
  });

  test('labels without a colon (OCR loses it)', () {
    final r = PiiRedactor().redact(
      'Insured Name DEEPAK JOSE\nS/W/D of: GOPALAN NAIR\nMobile 987-654-3210',
    );
    expect(r.text, 'Insured Name [NAME]\nS/W/D of: [NAME]\nMobile [PHONE]');
  });

  test('name and address together, and an address of the proposer', () {
    final r = PiiRedactor().redact(
      'Name & Address of Insured: RAJESH P, 14 Main Street, Thrissur 680001\n'
      'Address of the Proposer:\nKallingal House\nAluva 683101\n'
      'Owner-Driver: 1500000',
    );
    expect(
      r.text,
      'Name & Address of Insured: [ADDRESS]\n'
      'Address of the Proposer:\n[ADDRESS]\n'
      'Owner-Driver: 1500000',
    );
  });

  test("family members in a health policy's table", () {
    final r = PiiRedactor().redact(
      '1. ANJALI VARMA (Self) 34 Female\n2. RAHUL VARMA (Son) 8 Male',
    );
    expect(r.text, '1. [NAME] (Self) 34 Female\n2. [NAME] (Son) 8 Male');
  });

  test('a name stops before the car and the cover', () {
    final r = PiiRedactor().redact(
      'Owner: ANIL KUMAR Maruti Swift VXI Petrol\n'
      'Insured\nDeclared Value (IDV) 450000\nName: Comprehensive Package',
    );
    expect(
      r.text,
      'Owner: [NAME] Maruti Swift VXI Petrol\n'
      'Insured\nDeclared Value (IDV) 450000\nName: Comprehensive Package',
    );
  });

  test('insurance figures and codes are left alone', () {
    const text =
        'Sum Insured 500000\nTotal Premium 12500\n'
        'PA Cover for Owner Driver: 1500000\n'
        "Insured's Declared Value  450000\n"
        'Previous Insurer Name: HDFC ERGO\n'
        'Hypothecated to: State Bank of India\n'
        'Engine No: K12MN1234567  Chassis No: MA3EHKD17A1234567\n'
        'GSTIN: 32AAACN4165C1ZQ\nToll free 1800-209-1415';
    expect(PiiRedactor().redact(text).text, text);
  });

  group('messy OCR text', () {
    String clean(String t) => PiiRedactor().redact(t).text;

    test('digits misread as letters, or spaced out', () {
      expect(clean('Ph 9876S43210\nMobile: 98765 4321O'), 'Ph [PHONE]\nMobile: [PHONE]');
      expect(clean('Contact 9 8 7 6 5 4 3 2 1 0'), 'Contact [PHONE]');
    });

    test('emails with stray spaces', () {
      expect(
        clean('Email: ramesh. nair @gmail.com\nE-mail ID ramesh_nair@gmail .com'),
        'Email: [EMAIL]\nE-mail ID [EMAIL]',
      );
      // An @ in a rate is not an email.
      expect(clean('GST @ 18.00%'), 'GST @ 18.00%');
    });

    test('a table with | borders', () {
      expect(
        clean('| Insured Name | RAMESH KUMAR | Policy No | 7601003124 |\n'
            '| Address | 12 MG Road, Kochi 682016 |'),
        '| Insured Name | [NAME] | Policy No | 7601003124 |\n'
        '| Address | [ADDRESS] |',
      );
    });

    test('column titles with the values on the next line', () {
      expect(
        clean('Insured Name Policy Number\nRAMESH KUMAR 76010031240100001234'),
        'Insured Name Policy Number\n[NAME] 76010031240100001234',
      );
    });

    test('labels run together, lowercase, initials, spaced PAN', () {
      expect(clean('InsuredName:RAMESH KUMAR'), 'InsuredName:[NAME]');
      expect(
        clean('insured name : ramesh kumar\naddress : 12 mg road kochi 682016'),
        'insured name : [NAME]\naddress : [ADDRESS]',
      );
      expect(clean('Proposer: T.K. Anil Kumar'), 'Proposer: [NAME]');
      expect(clean('PAN: ABCPN 1234K\nPAN No. abcpn1234k'), 'PAN: [PAN]\nPAN No. [PAN]');
    });
  });

  group('New India schedule layouts', () {
    String clean(String t) => PiiRedactor().redact(t).text;

    test('business client and possessive address labels, no colons', () {
      expect(
        clean("Insured's Name THE MANAGING PARTNER RAHIM K A Customer ID "
            'POA1234567 (PAN No :NA)\n'
            "Insured's Address LOTUS TILES AND SANITARY,,MAIN\n"
            'ROAD,PAZHAYANNUR.P.O,CHELAKKARA,\n'
            'PAZHAYANNUR ,KERALA, 680587\n'
            'Contact Number  /  / XXXXXX1234'),
        "Insured's Name [NAME] Customer ID POA1234567 (PAN No :NA)\n"
        "Insured's Address [ADDRESS]\n"
        'Contact Number  /  / XXXXXX1234',
      );
    });

    test('trailing initials and the name repeated in the tables', () {
      expect(
        clean('Policyholder Name VINEETH  R Customer ID POB1234567\n'
            'Name of the Nominee DIVYA M S\n'
            '1 Vineeth\nVINEETH  R NA NA NO\n'
            'This is to certify that Mr./Mrs. VINEETH  R has paid'),
        'Policyholder Name [NAME] Customer ID POB1234567\n'
        'Name of the Nominee [NAME]\n'
        '1 [NAME]\n[NAME] NA NA NO\n'
        'This is to certify that Mr./Mrs. [NAME] has paid',
      );
    });

    test('table headers and policy wording are not names', () {
      const text =
          'Sum\nInsured\nCumulat\nive\nBonus\n'
          'Name of Insured PRE AND POST\nHOSPITALISATION RIDER\n'
          'SL No Name of\nthe Insured\nBasic\nPremium\n'
          'Insured\nName of the Appointee (if\n'
          'insured: see clause headed "AVOIDANCE OF CERTAIN TERMS"\n'
          'Section I - Loss of Or Damage To The Vehicle Insured:\n'
          'Sum / Limit Insured - Maximum\n'
          'none Colour: PORT BLUE\n'
          'NAME:DI_TOWNBRANCH BO\n'
          ' Jackson T  Varghese - (AG00000001),\n'
          'Regional Contact No 04840000001/04840000002 SAC 997133';
      final r = PiiRedactor().redact(text);
      expect(
        r.text,
        text.replaceFirst('04840000001/04840000002', '[PHONE]'),
      );
    });
  });

  test('nothing personal: unchanged and no summary', () {
    const text = 'Private car, petrol, 1197 cc, IDV - 500000';
    final r = PiiRedactor().redact(text);
    expect(r.text, text);
    expect(r.changed, isFalse);
    expect(r.summary, '');
  });
}
