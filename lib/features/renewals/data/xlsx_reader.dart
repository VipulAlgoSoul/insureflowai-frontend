import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

/// Why a file could not be read as a workbook. [message] is shown as is.
class XlsxReadError implements Exception {
  const XlsxReadError(this.message);
  final String message;

  @override
  String toString() => message;
}

/// The same limits the server used for uploaded registers
/// (`new_india_importer.MAX_XLSX_*`): a workbook is a zip, and a small zip
/// can expand into something huge.
const int maxXlsxFiles = 1000;
const int maxXlsxUncompressedBytes = 50 * 1024 * 1024;

/// Reads the cell values of an .xlsx workbook that has exactly one
/// worksheet.
///
/// Row `i` of the result is sheet row `i + 1`; blank rows come back empty,
/// so row numbers in messages match what the agent sees in Excel. A cell is
/// a [String], a [num], a [bool] or null. Dates are numbers (Excel's day
/// count): the register parser converts the date columns, as openpyxl's
/// `from_excel` did on the server, so cell styles are never needed.
///
/// Written here rather than taken from a package: the `excel` package needs
/// `archive` 3, and the app's `image` package needs `archive` 4.
List<List<Object?>> readSingleSheetXlsx(Uint8List bytes) {
  final Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(bytes);
  } catch (_) {
    throw const XlsxReadError(
      'That file is not an Excel workbook (.xlsx). Save it as .xlsx and try again.',
    );
  }
  final files = archive.files.where((f) => f.isFile).toList();
  if (files.length > maxXlsxFiles) {
    throw const XlsxReadError('That workbook contains too many internal files.');
  }
  final declared = files.fold<int>(0, (sum, f) => sum + f.size);
  if (declared > maxXlsxUncompressedBytes) {
    throw const XlsxReadError('That workbook is too large to read.');
  }

  var expanded = 0;
  XmlDocument? part(String path) {
    final file = archive.find(path);
    if (file == null || !file.isFile) return null;
    final data = file.content;
    // The sizes in a zip's directory can lie: count what really came out.
    expanded += data.length;
    if (expanded > maxXlsxUncompressedBytes) {
      throw const XlsxReadError('That workbook is too large to read.');
    }
    try {
      return XmlDocument.parse(_decode(data));
    } on XmlException {
      throw const XlsxReadError('That workbook is damaged and could not be read.');
    }
  }

  final workbook = part('xl/workbook.xml');
  if (workbook == null) {
    throw const XlsxReadError(
      'That file is not an Excel workbook (.xlsx). Save it as .xlsx and try again.',
    );
  }
  final sheets = workbook.findAllElements('sheet').toList();
  if (sheets.length != 1) {
    throw const XlsxReadError(
      'The register must have exactly one worksheet. Delete the other sheets and try again.',
    );
  }
  final sheetPath = _sheetPath(sheets.single, part('xl/_rels/workbook.xml.rels'));
  final strings = _sharedStrings(part('xl/sharedStrings.xml'));
  final sheet = part(sheetPath);
  if (sheet == null) {
    throw const XlsxReadError('That workbook is damaged and could not be read.');
  }
  return _rows(sheet, strings);
}

/// XML parts of an xlsx are UTF-8; a stray bad byte is not worth refusing
/// the whole register over.
String _decode(Uint8List data) => utf8.decode(data, allowMalformed: true);

String _sheetPath(XmlElement sheet, XmlDocument? rels) {
  const fallback = 'xl/worksheets/sheet1.xml';
  final id =
      sheet.getAttribute(
        'id',
        namespace:
            'http://schemas.openxmlformats.org/officeDocument/2006/relationships',
      ) ??
      sheet.getAttribute('r:id');
  if (id == null || rels == null) return fallback;
  for (final rel in rels.findAllElements('Relationship')) {
    if (rel.getAttribute('Id') != id) continue;
    final target = rel.getAttribute('Target') ?? '';
    if (target.isEmpty) return fallback;
    // "worksheets/sheet1.xml" is relative to xl/; "/xl/worksheets/..." is not.
    return target.startsWith('/') ? target.substring(1) : 'xl/$target';
  }
  return fallback;
}

/// The text of each shared string, in order. Rich text is joined from its
/// runs; phonetic hints (`rPh`) are left out, as Excel shows them.
List<String> _sharedStrings(XmlDocument? doc) {
  if (doc == null) return const [];
  return [
    for (final si in doc.findAllElements('si')) _text(si),
  ];
}

String _text(XmlElement element) {
  final out = StringBuffer();
  for (final t in element.findAllElements('t')) {
    if (t.ancestors.whereType<XmlElement>().any(
      (a) => a.name.local == 'rPh',
    )) {
      continue;
    }
    out.write(t.innerText);
  }
  return out.toString();
}

List<List<Object?>> _rows(XmlDocument sheet, List<String> strings) {
  final rows = <List<Object?>>[];
  for (final row in sheet.findAllElements('row')) {
    final number = int.tryParse(row.getAttribute('r') ?? '') ?? rows.length + 1;
    if (number < 1 || number > 1048576) continue;
    while (rows.length < number) {
      rows.add(<Object?>[]);
    }
    final cells = <Object?>[];
    for (final c in row.findElements('c')) {
      final ref = c.getAttribute('r');
      final column = ref == null ? cells.length : _columnIndex(ref);
      if (column < 0 || column > 16383) continue;
      while (cells.length < column) {
        cells.add(null);
      }
      final value = _cellValue(c, strings);
      if (cells.length == column) {
        cells.add(value);
      } else {
        cells[column] = value;
      }
    }
    rows[number - 1] = cells;
  }
  return rows;
}

/// "C12" -> 2; -1 when it is not a cell reference.
int _columnIndex(String ref) {
  var index = 0;
  var letters = 0;
  for (final unit in ref.codeUnits) {
    final upper = unit & ~0x20;
    if (upper < 0x41 || upper > 0x5A) break;
    index = index * 26 + (upper - 0x40);
    letters++;
  }
  return letters == 0 ? -1 : index - 1;
}

Object? _cellValue(XmlElement c, List<String> strings) {
  final type = c.getAttribute('t') ?? 'n';
  if (type == 'inlineStr') {
    final inline = c.getElement('is');
    return inline == null ? null : _text(inline);
  }
  final v = c.getElement('v')?.innerText;
  if (v == null) return null;
  switch (type) {
    case 's':
      final i = int.tryParse(v);
      return i != null && i >= 0 && i < strings.length ? strings[i] : null;
    case 'str':
    case 'd': // ISO 8601 text; the date parser reads it
      return v;
    case 'b':
      return v == '1';
    case 'e':
      return null; // #N/A, #REF! and friends: treated as blank
    default:
      return num.tryParse(v) ?? v;
  }
}
