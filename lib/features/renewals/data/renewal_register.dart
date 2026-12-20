import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/storage/encrypted_db.dart';

import '../domain/register_parser.dart';
import 'renewal_store.dart';
import 'xlsx_reader.dart';

/// The phone cannot keep the register encrypted, so it is not kept at all.
typedef RegisterUnavailable = EncryptedStorageUnavailable;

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
    final db = await openEncryptedUserDb(
      folder: await _folder(),
      subfolder: 'renewals',
      fileName: 'register_$userId.db',
      keyName: 'renewals_register_key_$userId',
      keys: _keys,
      unavailableMessage:
          'Encrypted storage is not available on this phone, so renewals cannot be kept here.',
    );
    return RenewalStore(db);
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
