import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqlcipher_flutter_libs/sqlcipher_flutter_libs.dart';
import 'package:sqlite3/open.dart';
import 'package:sqlite3/sqlite3.dart';

import '../domain/register_parser.dart';
import 'renewal_store.dart';
import 'xlsx_reader.dart';

/// The phone cannot keep the register encrypted, so it is not kept at all.
class RegisterUnavailable implements Exception {
  const RegisterUnavailable(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Opens each signed-in user's renewal register on this phone.
///
/// One database file per user (`renewals/register_<id>.db` in the app's
/// private support folder), encrypted with SQLCipher. Its 256-bit key is
/// random, made on this phone, and kept only in secure storage (Android
/// Keystore / iOS Keychain), so the file is unreadable anywhere else. The
/// file is left out of Android backups (`data_extraction_rules.xml`).
///
/// Signing out keeps the register for that user's next sign-in on this
/// phone; another account on the same phone opens its own file.
class RenewalRegister {
  RenewalRegister({
    FlutterSecureStorage? keys,
    Future<Directory> Function()? folder,
  }) : _keys = keys ?? const FlutterSecureStorage(),
       _folder = folder ?? getApplicationSupportDirectory;

  final FlutterSecureStorage _keys;
  final Future<Directory> Function() _folder;

  int? _userId;
  RenewalStore? _store;
  Future<RenewalStore>? _opening;
  static bool _libraryReady = false;

  /// The register of [userId], opened once and kept open while they are
  /// signed in.
  Future<RenewalStore> storeFor(int userId) {
    if (_userId == userId) {
      final store = _store;
      if (store != null) return Future.value(store);
      final opening = _opening;
      if (opening != null) return opening;
    }
    close();
    _userId = userId;
    return _opening = _open(userId).then((store) {
      if (_userId == userId) {
        _store = store;
        _opening = null;
      }
      return store;
    }, onError: (Object e) {
      if (_userId == userId) {
        _userId = null;
        _opening = null;
      }
      throw e;
    });
  }

  /// Closes the open register (on sign-out).
  void close() {
    _store?.close();
    _store = null;
    _opening = null;
    _userId = null;
  }

  Future<RenewalStore> _open(int userId) async {
    await _prepareLibrary();
    final dir = Directory('${(await _folder()).path}/renewals');
    await dir.create(recursive: true);
    final file = File('${dir.path}/register_$userId.db');
    final keyName = 'renewals_register_key_$userId';
    var key = await _keys.read(key: keyName);
    if (key == null) {
      // No key means any old file can never be read again.
      if (await file.exists()) await file.delete();
      key = _newKey();
      await _keys.write(key: keyName, value: key);
    }

    Database db = _openEncrypted(file.path, key);
    try {
      db.select('SELECT count(*) FROM sqlite_master');
    } on SqliteException {
      // Unreadable with this key (left over from a reinstall): start again.
      db.dispose();
      await file.delete();
      db = _openEncrypted(file.path, key);
    }
    return RenewalStore(db);
  }

  static Database _openEncrypted(String path, String hexKey) {
    final db = sqlite3.open(path);
    final cipher = db.select('PRAGMA cipher_version');
    if (cipher.isEmpty || '${cipher.first.columnAt(0) ?? ''}'.isEmpty) {
      // Plain SQLite ignores PRAGMA key and would write customer data
      // unencrypted: refuse instead.
      db.dispose();
      throw const RegisterUnavailable(
        'Encrypted storage is not available on this phone, so renewals cannot be kept here.',
      );
    }
    db.execute("PRAGMA key = \"x'$hexKey'\"");
    return db;
  }

  static Future<void> _prepareLibrary() async {
    if (_libraryReady) return;
    open.overrideFor(OperatingSystem.android, openCipherOnAndroid);
    await applyWorkaroundToOpenSqlCipherOnOldAndroidVersions();
    _libraryReady = true;
  }

  static String _newKey() {
    final random = Random.secure();
    return [
      for (var i = 0; i < 32; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
  }
}

/// Reads and checks an agent's register file off the UI thread. Throws
/// [XlsxReadError] or [RegisterRejected] with the message to show.
Future<ParsedRegister> parseRegisterFile(
  Uint8List bytes, {
  required String agentCode,
  required DateTime today,
}) => Isolate.run(
  () => parseAgentRegister(
    readSingleSheetXlsx(bytes),
    agentCode: agentCode,
    today: today,
  ),
);
