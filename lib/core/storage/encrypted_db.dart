import 'dart:io';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:sqlcipher_flutter_libs/sqlcipher_flutter_libs.dart';
import 'package:sqlite3/open.dart';
import 'package:sqlite3/sqlite3.dart';

/// The phone cannot keep a database encrypted, so the data is not kept.
class EncryptedStorageUnavailable implements Exception {
  const EncryptedStorageUnavailable(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Opens (or makes) one user's SQLCipher database on this phone.
///
/// The file is `<folder>/<subfolder>/<fileName>`. Its 256-bit key is random,
/// made on this phone, and kept only in secure storage (Android Keystore /
/// iOS Keychain) under [keyName], so the file is unreadable anywhere else.
/// A file whose key is gone (a reinstall) is deleted and started again.
/// Throws [EncryptedStorageUnavailable] with [unavailableMessage] when
/// SQLCipher is missing, rather than writing customer data in the clear.
Future<Database> openEncryptedUserDb({
  required Directory folder,
  required String subfolder,
  required String fileName,
  required String keyName,
  required FlutterSecureStorage keys,
  required String unavailableMessage,
}) async {
  await _prepareLibrary();
  final dir = Directory('${folder.path}/$subfolder');
  await dir.create(recursive: true);
  final file = File('${dir.path}/$fileName');
  var key = await keys.read(key: keyName);
  if (key == null) {
    // No key means any old file can never be read again.
    if (await file.exists()) await file.delete();
    key = _newKey();
    await keys.write(key: keyName, value: key);
  }

  Database db = _openEncrypted(file.path, key, unavailableMessage);
  try {
    db.select('SELECT count(*) FROM sqlite_master');
  } on SqliteException {
    // Unreadable with this key (left over from a reinstall): start again.
    db.dispose();
    await file.delete();
    db = _openEncrypted(file.path, key, unavailableMessage);
  }
  return db;
}

Database _openEncrypted(String path, String hexKey, String unavailable) {
  final db = sqlite3.open(path);
  final cipher = db.select('PRAGMA cipher_version');
  if (cipher.isEmpty || '${cipher.first.columnAt(0) ?? ''}'.isEmpty) {
    // Plain SQLite ignores PRAGMA key and would write customer data
    // unencrypted: refuse instead.
    db.dispose();
    throw EncryptedStorageUnavailable(unavailable);
  }
  db.execute("PRAGMA key = \"x'$hexKey'\"");
  return db;
}

bool _libraryReady = false;

Future<void> _prepareLibrary() async {
  if (_libraryReady) return;
  open.overrideFor(OperatingSystem.android, openCipherOnAndroid);
  await applyWorkaroundToOpenSqlCipherOnOldAndroidVersions();
  _libraryReady = true;
}

String _newKey() {
  final random = Random.secure();
  return [
    for (var i = 0; i < 32; i++)
      random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
}
