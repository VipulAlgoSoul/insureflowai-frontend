import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// The only thing this app persists on-device: the SimpleJWT access/refresh
/// pair issued by the Django backend.
///
/// Deliberately *not* a database. Users, members and subscriptions stay in the
/// backend's Postgres; duplicating them on the device would mean two sources
/// of truth for data (plans, entitlements) that must be server-authoritative.
///
/// Secure storage, not SharedPreferences: a refresh token is a 7-day bearer
/// credential for the user's whole account. On Android the plugin encrypts
/// with a Keystore-backed cipher (hence minSdk 23); on iOS it is the Keychain.
///
/// `first_unlock` on iOS rather than the stricter `.unlocked`: the token has
/// to be readable when a background fetch for renewal reminders runs on a
/// locked device. It still requires at least one unlock since boot.
class TokenStore {
  TokenStore({FlutterSecureStorage? storage})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            // No AndroidOptions: `encryptedSharedPreferences` is deprecated
            // in v10 and ignored, and the plugin's custom ciphers are the
            // default now. Passing it only produces an analyzer warning.
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock,
            ),
          );

  final FlutterSecureStorage _storage;

  static const _kAccess = 'ifa_access_token';
  static const _kRefresh = 'ifa_refresh_token';

  // Read-through cache. The interceptor touches the access token on every
  // request and platform secure storage is a channel hop each time.
  String? _access;
  String? _refresh;
  bool _loaded = false;

  Future<void> _ensureLoaded() async {
    if (_loaded) return;
    _access = await _storage.read(key: _kAccess);
    _refresh = await _storage.read(key: _kRefresh);
    _loaded = true;
  }

  Future<String?> readAccessToken() async {
    await _ensureLoaded();
    return _access;
  }

  Future<String?> readRefreshToken() async {
    await _ensureLoaded();
    return _refresh;
  }

  Future<bool> hasSession() async => (await readRefreshToken()) != null;

  /// Persists both halves.
  ///
  /// [refresh] is required on login and on every rotation: the backend sets
  /// `ROTATE_REFRESH_TOKENS: True`, so a refresh call returns a *new* refresh
  /// token and dropping it would strand the session at the old token's expiry.
  Future<void> save({required String access, required String refresh}) async {
    _access = access;
    _refresh = refresh;
    _loaded = true;
    await _storage.write(key: _kAccess, value: access);
    await _storage.write(key: _kRefresh, value: refresh);
  }

  Future<void> saveAccessToken(String access) async {
    _access = access;
    _loaded = true;
    await _storage.write(key: _kAccess, value: access);
  }

  Future<void> clear() async {
    _access = null;
    _refresh = null;
    _loaded = true;
    await _storage.delete(key: _kAccess);
    await _storage.delete(key: _kRefresh);
  }
}
