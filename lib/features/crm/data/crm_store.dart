import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';

import '../domain/crm_lead.dart';

/// What the add / edit form (or a saved quote) gives the CRM.
class CrmLeadFields {
  const CrmLeadFields({
    required this.clientName,
    this.phone = '',
    this.email = '',
    this.address = '',
    this.productType = 'motor',
    this.policyRef = '',
    this.vehicleReg = '',
    this.premium,
    this.expiryDate,
    this.notes = '',
  });

  final String clientName;
  final String phone;
  final String email;
  final String address;
  final String productType;
  final String policyRef;
  final String vehicleReg;
  final double? premium;
  final DateTime? expiryDate;
  final String notes;

  /// Field name -> message, empty when the form may be saved. The web form's
  /// rules: a name and a phone, a plausible email, a premium of 0 or more.
  Map<String, String> validate() => {
    if (clientName.trim().isEmpty) 'client_name': 'Client name is required.',
    if (phone.trim().isEmpty)
      'phone': 'Phone is required.'
    else if (digitsOf(phone).length < 10)
      'phone': 'Enter a phone number of at least 10 digits.',
    if (email.trim().isNotEmpty &&
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email.trim()))
      'email': 'Enter a valid email address.',
    if (premium != null && (premium! < 0 || premium! >= 1e10))
      'premium': 'Enter a premium of 0 or more.',
  };
}

/// A saved quote's customer, for "Also add to my CRM".
class QuoteContact {
  const QuoteContact({
    required this.quoteKey,
    required this.name,
    required this.mobile,
    this.email = '',
    this.vehicleReg = '',
    required this.productType,
    required this.productLabel,
    this.premium,
  });

  /// `car:12` or `product:34`.
  final String quoteKey;
  final String name;
  final String mobile;
  final String email;
  final String vehicleReg;
  final String productType;
  final String productLabel;
  final double? premium;
}

/// An agent's CRM, on this phone and nowhere else.
///
/// One SQLite database per signed-in user, encrypted with SQLCipher when
/// opened through [CrmBook] (the key never leaves the phone's
/// Keystore/Keychain). This class only reads and writes rows.
class CrmStore {
  CrmStore(this._db) {
    _migrate();
  }

  final Database _db;

  static const _schemaVersion = 1;
  static const historyMax = 50;
  static const quoteKeysMax = 200;

  void _migrate() {
    final version = _db.select('PRAGMA user_version').first.columnAt(0) as int;
    if (version >= _schemaVersion) return;
    _db.execute('''
      CREATE TABLE IF NOT EXISTS leads (
        id INTEGER PRIMARY KEY,
        client_name TEXT NOT NULL,
        phone TEXT NOT NULL DEFAULT '',
        email TEXT NOT NULL DEFAULT '',
        address TEXT NOT NULL DEFAULT '',
        product_type TEXT NOT NULL DEFAULT 'motor',
        policy_ref TEXT NOT NULL DEFAULT '',
        vehicle_reg TEXT NOT NULL DEFAULT '',
        premium_paise INTEGER,
        expiry_date TEXT,
        status TEXT NOT NULL DEFAULT 'new',
        notes TEXT NOT NULL DEFAULT '',
        quote_keys TEXT NOT NULL DEFAULT '[]',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      );
      CREATE TABLE IF NOT EXISTS activities (
        id INTEGER PRIMARY KEY,
        lead_id INTEGER NOT NULL,
        type TEXT NOT NULL,
        description TEXT NOT NULL,
        created_at TEXT NOT NULL
      );
      CREATE INDEX IF NOT EXISTS activities_lead ON activities (lead_id);
      PRAGMA user_version = $_schemaVersion;
    ''');
  }

  /// Every contact, newest first (no history: see [byId]).
  List<CrmLead> all() => [
    for (final r in _db.select('SELECT * FROM leads ORDER BY id DESC'))
      _lead(r),
  ];

  /// One contact with its history, newest first, or null.
  CrmLead? byId(int id) {
    final rows = _db.select('SELECT * FROM leads WHERE id = ?', [id]);
    if (rows.isEmpty) return null;
    final history = [
      for (final a in _db.select(
        'SELECT * FROM activities WHERE lead_id = ? ORDER BY id DESC',
        [id],
      ))
        CrmActivity(
          a['type'] as String,
          a['description'] as String,
          DateTime.tryParse(a['created_at'] as String)?.toLocal(),
        ),
    ];
    return _lead(rows.first, history);
  }

  /// A new contact always starts as New.
  CrmLead add(CrmLeadFields f, {required DateTime now}) {
    final stamp = _stamp(now);
    _db.execute(
      '''INSERT INTO leads (client_name, phone, email, address, product_type,
           policy_ref, vehicle_reg, premium_paise, expiry_date, status, notes,
           created_at, updated_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)''',
      [
        f.clientName.trim(),
        _phone(f.phone),
        f.email.trim(),
        f.address.trim(),
        f.productType,
        f.policyRef.trim(),
        f.vehicleReg.trim().toUpperCase(),
        _paise(f.premium),
        _day(f.expiryDate),
        CrmStatus.newLead,
        f.notes.trim(),
        stamp,
        stamp,
      ],
    );
    final id = _db.lastInsertRowId;
    _log(id, 'created', 'Contact added', stamp);
    return byId(id)!;
  }

  /// Replaces a contact's details; its status and history stay.
  CrmLead? update(int id, CrmLeadFields f, {required DateTime now}) {
    final stamp = _stamp(now);
    _db.execute(
      '''UPDATE leads SET client_name = ?, phone = ?, email = ?, address = ?,
           product_type = ?, policy_ref = ?, vehicle_reg = ?,
           premium_paise = ?, expiry_date = ?, notes = ?, updated_at = ?
         WHERE id = ?''',
      [
        f.clientName.trim(),
        _phone(f.phone),
        f.email.trim(),
        f.address.trim(),
        f.productType,
        f.policyRef.trim(),
        f.vehicleReg.trim().toUpperCase(),
        _paise(f.premium),
        _day(f.expiryDate),
        f.notes.trim(),
        stamp,
        id,
      ],
    );
    if (_db.updatedRows == 0) return null;
    _log(id, 'updated', 'Details edited', stamp);
    return byId(id);
  }

  /// Any status may follow any other.
  CrmLead? setStatus(int id, String status, {required DateTime now}) {
    if (!CrmStatus.isValid(status)) {
      throw ArgumentError.value(status, 'status', 'Unknown CRM status');
    }
    final stamp = _stamp(now);
    _db.execute(
      'UPDATE leads SET status = ?, updated_at = ? WHERE id = ? AND status != ?',
      [status, stamp, id, status],
    );
    if (_db.updatedRows > 0) {
      _log(id, 'status_changed', 'Status changed to ${crmStatusLabel(status)}', stamp);
    }
    return byId(id);
  }

  void delete(int id) {
    _db.execute('DELETE FROM activities WHERE lead_id = ?', [id]);
    _db.execute('DELETE FROM leads WHERE id = ?', [id]);
  }

  /// A saved quote joins the CRM, as the web's `addFromQuote`: the contact
  /// with the same last ten phone digits (else the one this quote made
  /// before) gets only its blank fields filled; otherwise a New contact is
  /// made. Either way it gains the quote and one history line; the same
  /// quote added twice changes nothing. Returns (contact, created).
  ///
  /// Throws [ArgumentError] without a customer name: the calculators always
  /// ask for one, and a nameless contact helps nobody.
  (CrmLead, bool) addFromQuote(QuoteContact q, {required DateTime now}) {
    if (q.name.trim().isEmpty) {
      throw ArgumentError.value(q.name, 'name', 'A contact needs a name');
    }
    final stamp = _stamp(now);
    final digits = last10(q.mobile);
    final leads = all();
    CrmLead? found;
    if (digits.isNotEmpty) {
      found = leads.where((l) => last10(l.phone) == digits).firstOrNull;
    }
    found ??=
        leads
            .where(
              (l) =>
                  l.quoteKeys.contains(q.quoteKey) &&
                  (digits.isEmpty || last10(l.phone).isEmpty),
            )
            .firstOrNull;

    _db.execute('BEGIN IMMEDIATE');
    try {
      final CrmLead lead;
      if (found == null) {
        lead = add(
          CrmLeadFields(
            clientName: q.name,
            phone: q.mobile,
            email: q.email,
            vehicleReg: q.vehicleReg,
            productType: q.productType,
            premium: q.premium,
          ),
          now: now,
        );
      } else {
        lead = found;
        String fill(String have, String given) =>
            have.trim().isEmpty ? given.trim() : have;
        _db.execute(
          '''UPDATE leads SET client_name = ?, phone = ?, email = ?,
               vehicle_reg = ?, premium_paise = ?, updated_at = ? WHERE id = ?''',
          [
            fill(lead.clientName, q.name),
            lead.phone.trim().isEmpty ? _phone(q.mobile) : lead.phone,
            fill(lead.email, q.email),
            fill(lead.vehicleReg, q.vehicleReg.toUpperCase()),
            lead.premium == null ? _paise(q.premium) : _paise(lead.premium),
            stamp,
            lead.id,
          ],
        );
      }
      final keys = [...lead.quoteKeys];
      if (!keys.contains(q.quoteKey)) {
        keys.add(q.quoteKey);
        _db.execute('UPDATE leads SET quote_keys = ? WHERE id = ?', [
          jsonEncode(keys.length > quoteKeysMax
              ? keys.sublist(keys.length - quoteKeysMax)
              : keys),
          lead.id,
        ]);
        _log(lead.id, 'quote_generated', 'Quote saved: ${q.productLabel}', stamp);
      }
      _db.execute('COMMIT');
      return (byId(lead.id)!, found == null);
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  /// Removes every contact (the "Delete all contacts" action).
  void clear() {
    _db.execute('DELETE FROM activities; DELETE FROM leads;');
  }

  void close() => _db.dispose();

  void _log(int leadId, String type, String description, String stamp) {
    _db.execute(
      'INSERT INTO activities (lead_id, type, description, created_at) VALUES (?, ?, ?, ?)',
      [leadId, type, description, stamp],
    );
    // The newest [historyMax] lines are kept, as on the web.
    _db.execute(
      '''DELETE FROM activities WHERE lead_id = ? AND id NOT IN (
           SELECT id FROM activities WHERE lead_id = ? ORDER BY id DESC LIMIT ?)''',
      [leadId, leadId, historyMax],
    );
  }

  static String _stamp(DateTime now) => now.toUtc().toIso8601String();

  /// A plain Indian mobile is kept as its ten digits; anything else as typed.
  static String _phone(String v) {
    final bare = bareMobile(v);
    return RegExp(r'^[6-9]\d{9}$').hasMatch(bare) ? bare : v.trim();
  }

  static int? _paise(double? rupees) =>
      rupees == null ? null : (rupees * 100).round();

  static String? _day(DateTime? d) =>
      d == null
          ? null
          : '${d.year.toString().padLeft(4, '0')}-'
              '${d.month.toString().padLeft(2, '0')}-'
              '${d.day.toString().padLeft(2, '0')}';

  static DateTime? _parseDay(Object? s) {
    if (s is! String || s.isEmpty) return null;
    final p = s.split('-').map(int.tryParse).toList();
    if (p.length != 3 || p.contains(null)) return null;
    return DateTime.utc(p[0]!, p[1]!, p[2]!);
  }

  static List<String> _keys(Object? raw) {
    try {
      final list = jsonDecode('${raw ?? '[]'}');
      return list is List ? [for (final k in list) '$k'] : const [];
    } on FormatException {
      return const [];
    }
  }

  static CrmLead _lead(Row r, [List<CrmActivity> history = const []]) =>
      CrmLead(
        id: r['id'] as int,
        clientName: r['client_name'] as String,
        phone: r['phone'] as String,
        email: r['email'] as String,
        address: r['address'] as String,
        productType: r['product_type'] as String,
        policyRef: r['policy_ref'] as String,
        vehicleReg: r['vehicle_reg'] as String,
        premium:
            r['premium_paise'] == null
                ? null
                : (r['premium_paise'] as int) / 100,
        expiryDate: _parseDay(r['expiry_date']),
        status: r['status'] as String,
        notes: r['notes'] as String,
        quoteKeys: _keys(r['quote_keys']),
        createdAt: DateTime.tryParse(r['created_at'] as String)?.toLocal(),
        updatedAt: DateTime.tryParse(r['updated_at'] as String)?.toLocal(),
        activities: history,
      );
}
