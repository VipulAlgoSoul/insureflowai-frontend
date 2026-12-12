import 'renewal.dart';

/// Reads a New India "Policy Expiry Register Report" for one agent (the
/// Agent layout), on the phone. A port of the Agent path of the server's
/// `apps/renewals/services/new_india_importer.py`, with the same checks and
/// the same messages, so a file the website accepted is accepted here.
///
/// Only the Agent layout: the branch (Office) report lists every agent's
/// customers, which do not belong on one agent's phone.

/// A refusal: nothing was imported. [message] is shown as is.
class RegisterRejected implements Exception {
  const RegisterRejected(this.message);
  final String message;

  @override
  String toString() => message;
}

/// One policy row read from the report.
class ParsedRenewal {
  const ParsedRenewal({
    required this.sourceRow,
    required this.policyNumber,
    required this.clientName,
    required this.expiryDate,
    required this.policyExpiryDate,
    required this.odExpiryDate,
    required this.contactNumber,
    required this.productCode,
    required this.productName,
    required this.registrationNo,
    required this.insuredCode,
    required this.insuredPinCode,
    required this.operatingOffice,
    required this.sumInsuredPaise,
    required this.grossPremiumPaise,
    required this.gstPaise,
  });

  final int sourceRow;
  final String policyNumber;
  final String clientName;
  final DateTime expiryDate;
  final DateTime policyExpiryDate;
  final DateTime? odExpiryDate;
  final String contactNumber;
  final String productCode;
  final String productName;
  final String registrationNo;
  final String insuredCode;
  final String insuredPinCode;
  final String operatingOffice;
  final int sumInsuredPaise;
  final int grossPremiumPaise;
  final int gstPaise;

  int get netPremiumPaise => grossPremiumPaise + gstPaise;

  ParsedRenewal withExpiry(DateTime expiry) => ParsedRenewal(
    sourceRow: sourceRow,
    policyNumber: policyNumber,
    clientName: clientName,
    expiryDate: expiry,
    policyExpiryDate: policyExpiryDate,
    odExpiryDate: odExpiryDate,
    contactNumber: contactNumber,
    productCode: productCode,
    productName: productName,
    registrationNo: registrationNo,
    insuredCode: insuredCode,
    insuredPinCode: insuredPinCode,
    operatingOffice: operatingOffice,
    sumInsuredPaise: sumInsuredPaise,
    grossPremiumPaise: grossPremiumPaise,
    gstPaise: gstPaise,
  );

  /// Everything the report says about the policy: two rows with the same
  /// policy number and the same fingerprint are one row given twice.
  String get fingerprint => [
    clientName,
    policyNumber,
    expiryDate,
    policyExpiryDate,
    odExpiryDate,
    insuredCode,
    insuredPinCode,
    contactNumber,
    productCode,
    productName,
    registrationNo,
    sumInsuredPaise,
    grossPremiumPaise,
    gstPaise,
    operatingOffice,
  ].join('\u0000');
}

class ParsedRegister {
  const ParsedRegister({
    required this.month,
    required this.rows,
    required this.skipped,
    required this.warnings,
    required this.partyCode,
    required this.partyName,
  });

  /// The first day of the report's month.
  final DateTime month;
  final List<ParsedRenewal> rows;

  /// Rows passed over: totals, rows without a policy number, exact repeats.
  final int skipped;
  final List<String> warnings;
  final String partyCode;
  final String partyName;
}

const _aliases = <String, List<String>>{
  'operating_office': ['operating office'],
  'lob_description': ['lob description'],
  'policy_number': ['policy number'],
  'product_code': ['product code'],
  'product_name': ['product name'],
  'policy_inception_date': ['policy inception date'],
  'policy_expiry_date': ['policy expiry date'],
  'insured_code': ['policy holder code'],
  'insured_name': ['insured name'],
  'insured_address_1': ['insured address line 1'],
  'insured_address_2': ['insured address line 2'],
  'insured_address_3': ['insured address line 3'],
  'insured_pin_code': ['insured pin code'],
  'insured_phone_1': ['insured telephone 1'],
  'insured_phone_2': ['insured telephone 2'],
  'insured_phone_3': ['insured telephone 3'],
  'dev_officer_code': ['dev officer code'],
  'dev_officer_name': ['dev officer name'],
  'sum_insured': ['sum insured'],
  'gross_premium': ['gross premium'],
  'service_tax_gst': ['service tax'],
  'registration_no': ['registration no'],
  'od_expiry_date': ['od expiry date'],
};

/// Required columns, with the label the report itself uses.
const _required = <String, String>{
  'operating_office': 'Operating Office',
  'policy_number': 'Policy Number',
  'product_code': 'Product Code',
  'product_name': 'Product Name',
  'policy_expiry_date': 'Policy Expiry Date',
  'insured_code': 'Policy Holder Code',
  'insured_name': 'Insured Name',
  'insured_pin_code': 'Insured Pin Code',
  'insured_phone_3': 'Insured Telephone 3',
  'sum_insured': 'Sum Insured',
  'gross_premium': 'Gross Premium',
  'service_tax_gst': 'Service Tax',
};

const _minRecognized = 10;

final Map<String, String> _aliasToHeader = {
  for (final e in _aliases.entries)
    for (final alias in e.value) normalizeLabel(alias): e.key,
};

/// Parses [sheet] (rows of cell values, row 1 first) for the agent whose
/// code is [agentCode], on [today]. Throws [RegisterRejected].
ParsedRegister parseAgentRegister(
  List<List<Object?>> sheet, {
  required String agentCode,
  required DateTime today,
}) {
  final metadataRows = <List<Object?>>[];
  Map<String, int>? header;
  var bestRecognized = 0;
  List<String>? bestMissing;
  var skipped = 0;
  final warnings = <String>[];
  final rows = <ParsedRenewal>[];

  for (var i = 0; i < sheet.length; i++) {
    final rowNumber = i + 1;
    final row = sheet[i];
    final (map, missing, isCandidate) = _headerFor(row);
    if (isCandidate && header != null) {
      throw const RegisterRejected(
        'Multiple possible New India Agent header rows found.',
      );
    }
    if (header == null) {
      if (map.length > bestRecognized) {
        bestRecognized = map.length;
        bestMissing = missing;
      }
      if (isCandidate) {
        header = map;
      } else if (rowNumber <= 100) {
        metadataRows.add(row);
      }
      continue;
    }

    if (!row.any((v) => cellText(v).isNotEmpty)) continue;
    if (row.any((v) => normalizeLabel(v).contains('grand total'))) {
      skipped++;
      continue;
    }
    Object? value(String name) {
      final index = header![name];
      return index == null || index >= row.length ? null : row[index];
    }

    final policyNumber = normalizePolicyNumber(cellText(value('policy_number')));
    if (policyNumber.isEmpty) {
      skipped++;
      continue;
    }
    final clientName = cellText(value('insured_name'));
    if (clientName.isEmpty) {
      throw RegisterRejected('Row $rowNumber: Insured Name is required.');
    }
    final policyExpiry = parseSourceDate(value('policy_expiry_date'));
    if (policyExpiry == null) {
      throw RegisterRejected('Row $rowNumber: unrecognized Policy Expiry Date.');
    }
    DateTime? odExpiry;
    final rawOd = value('od_expiry_date');
    if (cellText(rawOd).isNotEmpty) {
      odExpiry = parseSourceDate(rawOd);
      if (odExpiry == null) {
        throw RegisterRejected('Row $rowNumber: unrecognized OD Expiry Date.');
      }
    }
    rows.add(
      ParsedRenewal(
        sourceRow: rowNumber,
        policyNumber: policyNumber,
        clientName: _cut(clientName, 120),
        expiryDate: policyExpiry,
        policyExpiryDate: policyExpiry,
        odExpiryDate: odExpiry,
        contactNumber: normalizeIndianMobile(value('insured_phone_3')),
        productCode: _cut(cellText(value('product_code')), 30),
        productName: _cut(cellText(value('product_name')), 100),
        registrationNo: _cut(cellText(value('registration_no')), 30),
        insuredCode: _cut(cellText(value('insured_code')), 30),
        insuredPinCode: _cut(cellText(value('insured_pin_code')), 10),
        operatingOffice: _cut(cellText(value('operating_office')), 30),
        sumInsuredPaise: _paise(value('sum_insured'), 'Sum Insured', rowNumber, warnings),
        grossPremiumPaise: _paise(value('gross_premium'), 'Gross Premium', rowNumber, warnings),
        gstPaise: _paise(value('service_tax_gst'), 'Service Tax/GST', rowNumber, warnings),
      ),
    );
  }

  if (header == null) {
    if (bestMissing != null && bestRecognized >= 5) {
      final labels = bestMissing.map((m) => _required[m] ?? m).join(', ');
      throw RegisterRejected('Missing required New India header(s): $labels.');
    }
    throw const RegisterRejected(
      'Could not find a New India Agent XLSX header row with the required columns.',
    );
  }

  final meta = _metadata(metadataRows);
  final month = _completeMonth(meta, today);
  if (rows.isEmpty) {
    throw const RegisterRejected(
      'This report has no policies. Nothing was changed.',
    );
  }

  // The row is worked to its policy expiry, or to its OD expiry when only
  // that falls in the report's month.
  final inMonth = <ParsedRenewal>[];
  final bad = <int>[];
  for (final r in rows) {
    if (_sameMonth(r.policyExpiryDate, month)) {
      inMonth.add(r);
    } else if (r.odExpiryDate != null && _sameMonth(r.odExpiryDate!, month)) {
      inMonth.add(r.withExpiry(r.odExpiryDate!));
    } else {
      bad.add(r.sourceRow);
    }
  }
  if (bad.isNotEmpty) {
    throw RegisterRejected(
      'Policy Expiry Date or OD Expiry Date must belong to report month '
      '${monthKey(month)}; mismatches at row(s) ${bad.take(5).join(', ')}.',
    );
  }

  final partyCode = normalizeProducerCode(meta.partyCode);
  final userCode = normalizeProducerCode(agentCode);
  if (!_agentCode.hasMatch(userCode)) {
    throw const RegisterRejected(
      'Your account does not have a valid configured Agent Code; contact administrator.',
    );
  }
  if (partyCode.isEmpty) {
    throw const RegisterRejected(
      'This report has no Party Code at the top, so it cannot be matched to you.',
    );
  }
  if (partyCode != userCode) {
    throw const RegisterRejected(
      'Agent file Party Code does not match the logged-in Agent.',
    );
  }

  final seen = <String, ParsedRenewal>{};
  final unique = <ParsedRenewal>[];
  for (final r in inMonth) {
    final existing = seen[r.policyNumber];
    if (existing == null) {
      seen[r.policyNumber] = r;
      unique.add(r);
    } else if (existing.fingerprint == r.fingerprint) {
      skipped++;
      warnings.add('Row ${r.sourceRow}: duplicate identical policy identity ignored.');
    } else {
      throw RegisterRejected(
        'Conflicting duplicate policy identity found at row ${r.sourceRow}.',
      );
    }
  }

  return ParsedRegister(
    month: month,
    rows: unique,
    skipped: skipped,
    warnings: warnings,
    partyCode: partyCode,
    partyName: meta.partyName,
  );
}

/// `AG` and 8 digits, or `1D`/`2D`/`3D` and 7 (`users.validators`).
final _agentCode = RegExp(r'^(?:AG\d{8}|[123]D\d{7})$');

(Map<String, int>, List<String>, bool) _headerFor(List<Object?> row) {
  final map = <String, int>{};
  for (var i = 0; i < row.length; i++) {
    final canonical = _aliasToHeader[normalizeLabel(row[i])];
    if (canonical != null && !map.containsKey(canonical)) map[canonical] = i;
  }
  final missing = [
    for (final name in _required.keys)
      if (!map.containsKey(name)) name,
  ]..sort();
  return (map, missing, missing.isEmpty && map.length >= _minRecognized);
}

class _Meta {
  DateTime? start;
  DateTime? end;
  String partyCode = '';
  String partyName = '';
}

_Meta _metadata(List<List<Object?>> rows) {
  final meta = _Meta();
  const labels = {
    'start date': 'start',
    'end date': 'end',
    'party code': 'party_code',
    'party name': 'party_name',
  };
  for (final values in rows) {
    _reportPeriod(values, meta);
    for (var i = 0; i < values.length; i++) {
      final text = cellText(values[i]);
      final normalized = normalizeLabel(text);
      for (final MapEntry(key: label, value: key) in labels.entries) {
        if (normalized != label && !normalized.startsWith('$label ')) continue;
        var candidate = '';
        final colon = text.indexOf(':');
        if (colon >= 0) candidate = text.substring(colon + 1).trim();
        if (candidate.isEmpty) {
          for (final next in values.skip(i + 1)) {
            candidate = cellText(next);
            if (candidate.isNotEmpty) break;
          }
        }
        if (candidate.isEmpty) continue;
        switch (key) {
          case 'start':
            meta.start = parseMetadataDate(candidate) ?? meta.start;
          case 'end':
            meta.end = parseMetadataDate(candidate) ?? meta.end;
          case 'party_code':
            meta.partyCode = candidate;
          case 'party_name':
            meta.partyName = candidate;
        }
      }
    }
  }
  return meta;
}

/// "Policy Expiry Register Report From | 01-Dec-2026 | to | 31-Dec-2026".
void _reportPeriod(List<Object?> values, _Meta meta) {
  final normalized = values.map(normalizeLabel).toList();
  for (var i = 0; i < normalized.length; i++) {
    final n = normalized[i];
    if (!n.contains('policy expiry register report') || !n.contains('from')) {
      continue;
    }
    final dates = <DateTime>[
      for (final v in values.skip(i + 1))
        if (parseMetadataDate(v) case final d?) d,
    ];
    final start = dates.isEmpty ? null : dates.first;
    DateTime? end;
    final toIndex = normalized.indexWhere((v) => v == 'to', i + 1);
    if (toIndex >= 0) {
      for (final v in values.skip(toIndex + 1)) {
        end = parseMetadataDate(v);
        if (end != null) break;
      }
    }
    if (end == null && dates.length >= 2) end = dates[1];
    if (start != null) meta.start = start;
    if (end != null) meta.end = end;
  }
}

DateTime _completeMonth(_Meta meta, DateTime today) {
  final start = meta.start;
  final end = meta.end;
  if (start == null || end == null) {
    throw const RegisterRejected(
      'New India report metadata must include Start Date and End Date.',
    );
  }
  if (start.year != end.year || start.month != end.month) {
    throw RegisterRejected(
      'Report date range spans multiple months: '
      '${_dmy(start)} to ${_dmy(end)}.',
    );
  }
  final lastDay = DateTime.utc(start.year, start.month + 1, 0);
  if (start.day != 1 || end != lastDay) {
    throw RegisterRejected(
      'Report date range is not a complete monthly register: '
      '${_dmy(start)} to ${_dmy(end)}.',
    );
  }
  final month = DateTime.utc(start.year, start.month);
  if (!activeRegisterMonths(today).contains(month)) {
    final allowed = activeRegisterMonths(today).map(monthLabel).join(', ');
    throw RegisterRejected(
      'This report is for ${monthLabel(month)}. Only $allowed can be imported now.',
    );
  }
  return month;
}

bool _sameMonth(DateTime d, DateTime month) =>
    d.year == month.year && d.month == month.month;

String _dmy(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}-${_mon[d.month - 1]}-${d.year}';

String _cut(String s, int max) => s.length <= max ? s : s.substring(0, max);

// ---------------------------------------------------------------------------
// Cell values. Exposed for tests.

/// `_cell_text`: whole floats lose their `.0`, text is trimmed.
String cellText(Object? v) {
  if (v == null) return '';
  if (v is String) return v.trim();
  if (v is double && v == v.truncateToDouble() && v.isFinite) {
    return v.toInt().toString();
  }
  return '$v'.trim();
}

/// Lower case, anything but letters and digits as one space.
String normalizeLabel(Object? v) => cellText(v)
    .toLowerCase()
    .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
    .trim();

String normalizeProducerCode(Object? v) =>
    cellText(v).replaceAll(RegExp(r'\s+'), '').toUpperCase();

/// A trailing ":" is dropped (`identity.normalize_policy_number`).
String normalizePolicyNumber(String v) {
  var p = v.trim();
  if (p.endsWith(':')) p = p.substring(0, p.length - 1).trim();
  return p;
}

/// The 10-digit mobile in a cell, or '' (`_normalize_indian_mobile`).
String normalizeIndianMobile(Object? v) {
  var digits = cellText(v).replaceAll(RegExp(r'\D+'), '');
  if (digits.length == 12 && digits.startsWith('91')) {
    digits = digits.substring(2);
  } else if (digits.length == 11 && digits.startsWith('0')) {
    digits = digits.substring(1);
  }
  return digits.length == 10 && '6789'.contains(digits[0]) ? digits : '';
}

/// Money in paise. Blank is 0 with a warning; anything but a plain number
/// refuses the file (`_parse_decimal`). Rounds half to even, as Python's
/// Decimal.quantize did.
int _paise(Object? v, String field, int row, List<String> warnings) {
  if (v is bool) {
    throw RegisterRejected('Row $row: malformed $field.');
  }
  final text = v is num ? _plainNumber(v) : cellText(v);
  if (text.isEmpty) {
    warnings.add('Row $row: blank $field stored as 0.00.');
    return 0;
  }
  final cleaned = text.replaceAll(',', '');
  final m = RegExp(r'^(-?)(\d+)(?:\.(\d+))?$').firstMatch(cleaned);
  if (m == null) throw RegisterRejected('Row $row: malformed $field.');
  final negative = m[1] == '-';
  final whole = BigInt.parse(m[2]!);
  final frac = m[3] ?? '';
  var cents = whole * BigInt.from(100) +
      BigInt.parse((frac.padRight(2, '0')).substring(0, 2));
  if (frac.length > 2) {
    final rest = frac.substring(2);
    final half = '5'.padRight(rest.length, '0');
    final cmp = rest.compareTo(half);
    final odd = cents.isOdd;
    if (cmp > 0 || (cmp == 0 && odd)) cents += BigInt.one;
  }
  final value = negative ? -cents : cents;
  if (value.bitLength > 52) throw RegisterRejected('Row $row: malformed $field.');
  return value.toInt();
}

/// A number as plain digits (no exponent), as Python's `str(float)` reads
/// for ordinary premiums.
String _plainNumber(num v) {
  if (v is int) return '$v';
  if (!v.isFinite) return 'x';
  final s = v.toString();
  if (!s.contains('e')) return s;
  return v.toStringAsFixed(6).replaceFirst(RegExp(r'\.?0+$'), '');
}

const _mon = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// Excel's day count from 30 Dec 1899 (openpyxl's `from_excel`).
DateTime? excelSerialDate(num v) {
  if (v <= 0 || v > 2958465) return null;
  var days = v.floor();
  // Excel counts a 29 Feb 1900 that never was.
  if (days < 60) days += 1;
  return DateTime.utc(1899, 12, 30).add(Duration(days: days));
}

/// A date cell in a policy row (`_parse_source_date`): an Excel date number,
/// or text in one of the report's formats.
DateTime? parseSourceDate(Object? v) {
  if (v is num) return v == 0 ? null : excelSerialDate(v);
  final text = cellText(v).replaceAll(RegExp(r'\s+'), ' ');
  if (text.isEmpty) return null;
  return _dbY(text, '-') ??
      _dby(text, '-') ??
      _numeric(text, '/', dayFirst: true, longYear: true) ??
      _numeric(text, '-', dayFirst: true, longYear: true) ??
      _ymd(text) ??
      _dbY(text, ' ') ??
      _numeric(text, '/', dayFirst: true, longYear: false) ??
      _numeric(text, '/', dayFirst: false, longYear: true);
}

/// A date in the report's heading (`_parse_new_india_metadata_date`):
/// slashes there are month first.
DateTime? parseMetadataDate(Object? v) {
  if (v is num) return v == 0 ? null : excelSerialDate(v);
  final text = cellText(v).replaceAll(RegExp(r'\s+'), ' ');
  if (text.isEmpty) return null;
  if (text.contains('/')) {
    return _numeric(text, '/', dayFirst: false, longYear: true) ??
        _numeric(text, '/', dayFirst: false, longYear: false);
  }
  return _dbY(text, '-') ?? _dby(text, '-') ?? _ymd(text) ?? _dbY(text, ' ');
}

DateTime? _valid(int y, int m, int d) {
  if (m < 1 || m > 12 || d < 1 || d > 31) return null;
  final date = DateTime.utc(y, m, d);
  return date.month == m && date.day == d ? date : null;
}

int? _monthNumber(String name) {
  final i = _mon.indexWhere((m) => m.toLowerCase() == name.toLowerCase());
  return i < 0 ? null : i + 1;
}

/// Python's `%y`: 69-99 are 1900s, 00-68 are 2000s.
int _twoDigitYear(int y) => y < 69 ? 2000 + y : 1900 + y;

DateTime? _dbY(String t, String sep) {
  final m = RegExp('^(\\d{1,2})$sep([A-Za-z]{3})$sep(\\d{4})\$').firstMatch(t);
  if (m == null) return null;
  final month = _monthNumber(m[2]!);
  return month == null ? null : _valid(int.parse(m[3]!), month, int.parse(m[1]!));
}

DateTime? _dby(String t, String sep) {
  final m = RegExp('^(\\d{1,2})$sep([A-Za-z]{3})$sep(\\d{2})\$').firstMatch(t);
  if (m == null) return null;
  final month = _monthNumber(m[2]!);
  return month == null
      ? null
      : _valid(_twoDigitYear(int.parse(m[3]!)), month, int.parse(m[1]!));
}

DateTime? _ymd(String t) {
  final m = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(t);
  return m == null
      ? null
      : _valid(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
}

DateTime? _numeric(
  String t,
  String sep, {
  required bool dayFirst,
  required bool longYear,
}) {
  final year = longYear ? r'(\d{4})' : r'(\d{2})';
  final m = RegExp('^(\\d{1,2})$sep(\\d{1,2})$sep$year\$').firstMatch(t);
  if (m == null) return null;
  final a = int.parse(m[1]!);
  final b = int.parse(m[2]!);
  final y = int.parse(m[3]!);
  return _valid(
    longYear ? y : _twoDigitYear(y),
    dayFirst ? b : a,
    dayFirst ? a : b,
  );
}
