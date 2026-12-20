import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/storage/encrypted_db.dart';
import 'crm_store.dart';

/// Opens each signed-in user's CRM on this phone.
///
/// One database file per user (`crm/crm_<id>.db` in the app's private
/// support folder), encrypted with SQLCipher under a random key kept only in
/// secure storage, exactly as the renewal register is. The file is left out
/// of Android backups (`data_extraction_rules.xml`).
///
/// Signing out keeps the CRM for that user's next sign-in on this phone;
/// another account on the same phone opens its own file.
class CrmBook {
  CrmBook({FlutterSecureStorage? keys, Future<Directory> Function()? folder})
    : _keys = keys ?? const FlutterSecureStorage(),
      _folder = folder ?? getApplicationSupportDirectory;

  final FlutterSecureStorage _keys;
  final Future<Directory> Function() _folder;

  int? _userId;
  CrmStore? _store;
  Future<CrmStore>? _opening;

  /// The CRM of [userId], opened once and kept open while they are signed in.
  Future<CrmStore> storeFor(int userId) {
    if (_userId == userId) {
      final store = _store;
      if (store != null) return Future.value(store);
      final opening = _opening;
      if (opening != null) return opening;
    }
    close();
    _userId = userId;
    return _opening = _open(userId).then(
      (store) {
        if (_userId == userId) {
          _store = store;
          _opening = null;
        }
        return store;
      },
      onError: (Object e) {
        if (_userId == userId) {
          _userId = null;
          _opening = null;
        }
        throw e;
      },
    );
  }

  /// Closes the open CRM (on sign-out).
  void close() {
    _store?.close();
    _store = null;
    _opening = null;
    _userId = null;
  }

  Future<CrmStore> _open(int userId) async {
    final db = await openEncryptedUserDb(
      folder: await _folder(),
      subfolder: 'crm',
      fileName: 'crm_$userId.db',
      keyName: 'crm_key_$userId',
      keys: _keys,
      unavailableMessage:
          'Encrypted storage is not available on this phone, so your CRM cannot be kept here.',
    );
    return CrmStore(db);
  }
}
