import 'package:sqlite3/sqlite3.dart';

import '../domain/register_parser.dart';
import '../domain/renewal.dart';

/// The register month an import replaced, with what changed.
class ImportSummary {
  const ImportSummary({
    required this.month,
    required this.added,
    required this.updated,
    required this.removed,
    required this.skipped,
  });

  final DateTime month;
  final int added;
  final int updated;
  final int removed;
  final int skipped;

  int get total => added + updated;
}

/// When a month's register was last imported.
class RegisterInfo {
  const RegisterInfo({
    required this.month,
    required this.fileName,
    required this.importedAt,
    required this.rowCount,
  });

  final String month;
  final String fileName;
  final DateTime importedAt;
  final int rowCount;
}

/// An agent's renewal register, on this phone and nowhere else.
///
/// One SQLite database per signed-in user, encrypted with SQLCipher when
/// opened through [RenewalRegister] (the key never leaves the phone's
/// Keystore/Keychain). This class only reads and writes rows: the rules are
/// in `domain/`.
class RenewalStore {
  RenewalStore(this._db) {
    _migrate();
  }

  final Database _db;

  static const _schemaVersion = 1;

  void _migrate() {
    final version = _db.select('PRAGMA user_version').first.columnAt(0) as int;
    if (version >= _schemaVersion) return;
    _db.execute('''
      CREATE TABLE IF NOT EXISTS registers (
        month TEXT PRIMARY KEY,
        file_name TEXT NOT NULL,
        imported_at TEXT NOT NULL,
        row_count INTEGER NOT NULL
      );
      CREATE TABLE IF NOT EXISTS renewals (
        id INTEGER PRIMARY KEY,
        month TEXT NOT NULL,
        policy_number TEXT NOT NULL,
        client_name TEXT NOT NULL,
        expiry_date TEXT NOT NULL,
        policy_expiry_date TEXT NOT NULL,
        od_expiry_date TEXT,
        contact_number TEXT NOT NULL,
        product_code TEXT NOT NULL,
        product_name TEXT NOT NULL,
        registration_no TEXT NOT NULL,
        insured_code TEXT NOT NULL,
        insured_pin_code TEXT NOT NULL,
        operating_office TEXT NOT NULL,
        sum_insured_paise INTEGER NOT NULL,
        gross_premium_paise INTEGER NOT NULL,
        gst_paise INTEGER NOT NULL,
        net_premium_paise INTEGER NOT NULL,
        status TEXT NOT NULL DEFAULT 'pending',
        notes TEXT NOT NULL DEFAULT '',
        updated_at TEXT NOT NULL,
        UNIQUE (month, policy_number)
      );
      PRAGMA user_version = $_schemaVersion;
    ''');
  }

  /// Every row of one register month (`2026-12`).
  List<RenewalRow> month(String month) => [
    for (final r in _db.select(
      'SELECT * FROM renewals WHERE month = ?',
      [month],
    ))
      _row(r),
  ];

  /// Every row across the stored months.
  List<RenewalRow> all() => [
    for (final r in _db.select('SELECT * FROM renewals')) _row(r),
  ];

  Map<String, RegisterInfo> registers() => {
    for (final r in _db.select('SELECT * FROM registers'))
      r['month'] as String: RegisterInfo(
        month: r['month'] as String,
        fileName: r['file_name'] as String,
        importedAt: DateTime.parse(r['imported_at'] as String),
        rowCount: r['row_count'] as int,
      ),
  };

  /// Replaces [register]'s month with the rows in it, in one transaction.
  ///
  /// A policy already on the phone keeps the agent's own work (status and
  /// notes) and takes the report's figures; a policy no longer in the report
  /// is removed; a new one starts as Draft. As the server's
  /// `replace_renewal_snapshot_rows` did.
  ImportSummary replaceMonth(
    ParsedRegister register, {
    required String fileName,
    required DateTime now,
  }) {
    final month = monthKey(register.month);
    final stamp = now.toUtc().toIso8601String();
    final existing = {
      for (final r in _db.select(
        'SELECT policy_number FROM renewals WHERE month = ?',
        [month],
      ))
        r['policy_number'] as String,
    };
    final incoming = {for (final r in register.rows) r.policyNumber};
    var added = 0, updated = 0;

    _db.execute('BEGIN IMMEDIATE');
    try {
      final upsert = _db.prepare('''
        INSERT INTO renewals (
          month, policy_number, client_name, expiry_date, policy_expiry_date,
          od_expiry_date, contact_number, product_code, product_name,
          registration_no, insured_code, insured_pin_code, operating_office,
          sum_insured_paise, gross_premium_paise, gst_paise, net_premium_paise,
          updated_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT (month, policy_number) DO UPDATE SET
          client_name = excluded.client_name,
          expiry_date = excluded.expiry_date,
          policy_expiry_date = excluded.policy_expiry_date,
          od_expiry_date = excluded.od_expiry_date,
          contact_number = excluded.contact_number,
          product_code = excluded.product_code,
          product_name = excluded.product_name,
          registration_no = excluded.registration_no,
          insured_code = excluded.insured_code,
          insured_pin_code = excluded.insured_pin_code,
          operating_office = excluded.operating_office,
          sum_insured_paise = excluded.sum_insured_paise,
          gross_premium_paise = excluded.gross_premium_paise,
          gst_paise = excluded.gst_paise,
          net_premium_paise = excluded.net_premium_paise,
          updated_at = excluded.updated_at
      ''');
      try {
        for (final r in register.rows) {
          upsert.execute([
            month,
            r.policyNumber,
            r.clientName,
            _day(r.expiryDate),
            _day(r.policyExpiryDate),
            r.odExpiryDate == null ? null : _day(r.odExpiryDate!),
            r.contactNumber,
            r.productCode,
            r.productName,
            r.registrationNo,
            r.insuredCode,
            r.insuredPinCode,
            r.operatingOffice,
            r.sumInsuredPaise,
            r.grossPremiumPaise,
            r.gstPaise,
            r.netPremiumPaise,
            stamp,
          ]);
          existing.contains(r.policyNumber) ? updated++ : added++;
        }
      } finally {
        upsert.dispose();
      }
      final gone = existing.difference(incoming);
      for (final policy in gone) {
        _db.execute(
          'DELETE FROM renewals WHERE month = ? AND policy_number = ?',
          [month, policy],
        );
      }
      _db.execute(
        '''INSERT INTO registers (month, file_name, imported_at, row_count)
           VALUES (?, ?, ?, ?)
           ON CONFLICT (month) DO UPDATE SET file_name = excluded.file_name,
             imported_at = excluded.imported_at, row_count = excluded.row_count''',
        [month, fileName, stamp, register.rows.length],
      );
      _db.execute('COMMIT');
      return ImportSummary(
        month: register.month,
        added: added,
        updated: updated,
        removed: gone.length,
        skipped: register.skipped,
      );
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  /// Any status may follow any other (`status_workflow.change_status`).
  RenewalRow? setStatus(int id, String status, {required DateTime now}) {
    if (!RenewalStatus.isValid(status)) {
      throw ArgumentError.value(status, 'status', 'Unknown renewal status');
    }
    _db.execute('UPDATE renewals SET status = ?, updated_at = ? WHERE id = ?', [
      status,
      now.toUtc().toIso8601String(),
      id,
    ]);
    return byId(id);
  }

  /// Draft moves to Contacted when the customer is messaged from the app;
  /// any later status is left alone (`status_workflow.mark_contacted`).
  RenewalRow? markContacted(int id, {required DateTime now}) {
    _db.execute(
      'UPDATE renewals SET status = ?, updated_at = ? WHERE id = ? AND status = ?',
      [
        RenewalStatus.contacted,
        now.toUtc().toIso8601String(),
        id,
        RenewalStatus.draft,
      ],
    );
    return byId(id);
  }

  RenewalRow? setNotes(int id, String notes, {required DateTime now}) {
    _db.execute('UPDATE renewals SET notes = ?, updated_at = ? WHERE id = ?', [
      notes.trim(),
      now.toUtc().toIso8601String(),
      id,
    ]);
    return byId(id);
  }

  RenewalRow? byId(int id) {
    final rows = _db.select('SELECT * FROM renewals WHERE id = ?', [id]);
    return rows.isEmpty ? null : _row(rows.first);
  }

  /// Deletes registers of months before [firstKept] (`2026-12`): a month
  /// that has ended is not worked any more, and keeping customer data no
  /// longer needed is what this change is about. Returns rows removed.
  int pruneBefore(String firstKept) {
    _db.execute('DELETE FROM renewals WHERE month < ?', [firstKept]);
    final removed = _db.updatedRows;
    _db.execute('DELETE FROM registers WHERE month < ?', [firstKept]);
    return removed;
  }

  /// Removes every row and register (the "Delete register" action).
  void clear() {
    _db.execute('DELETE FROM renewals; DELETE FROM registers;');
  }

  void close() => _db.dispose();

  static String _day(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static DateTime _parseDay(String s) {
    final p = s.split('-').map(int.parse).toList();
    return DateTime.utc(p[0], p[1], p[2]);
  }

  static RenewalRow _row(Row r) => RenewalRow(
    id: r['id'] as int,
    month: r['month'] as String,
    policyNumber: r['policy_number'] as String,
    clientName: r['client_name'] as String,
    expiryDate: _parseDay(r['expiry_date'] as String),
    policyExpiryDate: _parseDay(r['policy_expiry_date'] as String),
    odExpiryDate:
        r['od_expiry_date'] == null
            ? null
            : _parseDay(r['od_expiry_date'] as String),
    contactNumber: r['contact_number'] as String,
    productCode: r['product_code'] as String,
    productName: r['product_name'] as String,
    registrationNo: r['registration_no'] as String,
    insuredCode: r['insured_code'] as String,
    insuredPinCode: r['insured_pin_code'] as String,
    operatingOffice: r['operating_office'] as String,
    sumInsuredPaise: r['sum_insured_paise'] as int,
    grossPremiumPaise: r['gross_premium_paise'] as int,
    gstPaise: r['gst_paise'] as int,
    netPremiumPaise: r['net_premium_paise'] as int,
    status: r['status'] as String,
    notes: r['notes'] as String,
  );
}
