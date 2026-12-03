import '../../../core/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/token_store.dart';
import '../domain/app_user.dart';

/// Every auth call the app makes, in one place.
///
/// Credentials are the *same* ones the web/mobile UI uses: the backend's
/// `USERNAME_FIELD` is `email`, so sign-in is email + password checked against
/// the same Postgres `users_customuser` row the Django site authenticates
/// against. There is no separate app account and no local user table.
class AuthRepository {
  AuthRepository({required ApiClient client, required TokenStore tokenStore})
    : _client = client,
      _tokenStore = tokenStore;

  final ApiClient _client;
  final TokenStore _tokenStore;

  /// Exchanges credentials for a JWT pair and returns the signed-in user.
  ///
  /// Throws [ApiException]; a wrong email/password surfaces as
  /// [ApiErrorKind.unauthorized] with the backend's own wording
  /// ("No active account found with the given credentials").
  Future<AppUser> signIn({
    required String email,
    required String password,
  }) async {
    final tokens = await _client.post(
      AppConfig.login,
      // Keys must be `email`/`password`: SimpleJWT derives the credential
      // field from USERNAME_FIELD, which this project sets to email.
      body: {'email': email.trim(), 'password': password},
    );

    final access = tokens['access'] as String?;
    final refresh = tokens['refresh'] as String?;
    if (access == null || refresh == null) {
      throw const ApiException(
        message: 'The server did not return a valid session. Please try again.',
        kind: ApiErrorKind.server,
      );
    }

    // Store before fetching the profile - the profile call needs the token.
    await _tokenStore.save(access: access, refresh: refresh);

    try {
      return await fetchProfile();
    } on ApiException {
      // Don't leave a half-session behind if the profile call fails; the user
      // would look signed in with no data.
      await _tokenStore.clear();
      rethrow;
    }
  }

  /// GET /auth/profile/ -> `{status, user{...}}`.
  Future<AppUser> fetchProfile() async {
    final response = await _client.get(AppConfig.profile);
    final userJson = response['user'];
    if (userJson is! Map) {
      throw const ApiException(
        message: 'The server returned an unexpected profile response.',
        kind: ApiErrorKind.server,
      );
    }
    return AppUser.fromJson(Map<String, dynamic>.from(userJson));
  }

  /// True if a refresh token is on the device, i.e. worth trying to restore
  /// a session. It does not prove the token is still valid - only
  /// [fetchProfile] does that.
  Future<bool> hasStoredSession() => _tokenStore.hasSession();

  /// Retires the refresh token server-side (`token_blacklist`), then drops
  /// the local session. The server call is best-effort: signing out must work
  /// offline too, and the local tokens are cleared whatever it answers.
  Future<void> signOut() async {
    final refresh = await _tokenStore.readRefreshToken();
    if (refresh != null) {
      try {
        await _client.post(AppConfig.logout, body: {'refresh': refresh});
      } on ApiException {
        // Offline or already expired: nothing more to revoke.
      }
    }
    await _tokenStore.clear();
  }
}
