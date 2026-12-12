import 'package:flutter/foundation.dart';

import '../../../core/config/app_config.dart';
import '../../../core/network/api_exception.dart';
import '../../subscriptions/domain/subscription_plan.dart';
import '../data/auth_repository.dart';
import '../data/google_identity.dart';
import '../domain/app_user.dart';

/// Stand-in for a real profile when [AppConfig.bypassAuth] is on.
///
/// `admin`/`advanced` on purpose: they are the most permissive role and plan,
/// so every nav entry and gated screen is reachable. That is the point of the
/// flag -- seeing the UI -- and it is debug-only, so it grants nothing. The
/// backend remains the real authority; without a token it refuses every call
/// regardless of what this object claims.
const _stubUser = AppUser(
  id: 0,
  email: 'dev@localhost',
  firstName: 'Dev',
  lastName: 'Preview',
  role: UserRole.admin,
  plan: SubscriptionPlan.advanced,
);

enum AuthStatus {
  /// Checking secure storage for a session on launch.
  restoring,

  /// No valid session - show the sign-in screen.
  signedOut,

  /// Credentials in flight.
  authenticating,

  /// Signed in, [AuthController.user] is non-null.
  signedIn,
}

/// Owns "who is signed in", and nothing else.
///
/// The widget tree reads this to decide between the sign-in screen and the
/// app shell, so it is the only place that flips that switch.
class AuthController extends ChangeNotifier {
  AuthController({
    required AuthRepository repository,
    GoogleIdentity googleIdentity = const UnavailableGoogleIdentity(),
  }) : _repository = repository,
       _google = googleIdentity;

  final AuthRepository _repository;
  final GoogleIdentity _google;

  /// Whether to show "Continue with Google" (Firebase is set up on this
  /// build). The server can still refuse: its switch may be off.
  bool get canUseGoogle => _google.isAvailable;

  /// True while the Google sign-in is in flight, so the sign-in screen puts
  /// the spinner on that button rather than on "Sign in".
  bool get isGoogleInFlight => _googleInFlight;
  bool _googleInFlight = false;

  AuthStatus _status = AuthStatus.restoring;
  AppUser? _user;
  String? _errorMessage;

  /// Whether the server refuses this user until the profile is saved. Set
  /// from the server's own answer (see [_settleProfileGate]), never from
  /// `profile_complete` alone: that flag is false for the operator (admin or
  /// superuser) too, whom the server exempts.
  bool _profileRequired = false;

  AuthStatus get status => _status;
  AppUser? get user => _user;
  String? get errorMessage => _errorMessage;

  bool get isSignedIn => _status == AuthStatus.signedIn && _user != null;

  /// Signed in, but the server refuses everything until the profile (branch
  /// email at least) is saved. [AuthGate] shows the profile screen instead of
  /// the app.
  bool get needsProfile => isSignedIn && _profileRequired;

  /// Decides the profile gate for [_user] the way the server does.
  ///
  /// `profile_complete: true` -> no gate. Otherwise the server's rule
  /// (`users.services.profile.needs_profile`) also exempts superusers, which
  /// the API does not expose, so ask the server: one gated call, and only a
  /// `403 profile_incomplete` means the profile is required. If the server
  /// cannot be reached, fall back to the part of the rule the app can see
  /// (role admin is exempt).
  Future<void> _settleProfileGate() async {
    final user = _user;
    if (user == null || user.profileComplete) {
      _profileRequired = false;
      return;
    }
    try {
      _profileRequired = await _repository.profileRequired();
    } on ApiException {
      _profileRequired = !user.role.isAdmin;
    }
  }

  bool get isBusy =>
      _status == AuthStatus.authenticating || _status == AuthStatus.restoring;

  /// Called once at startup. If a refresh token survived the last run, the
  /// profile call proves whether it is still good - the API client will
  /// transparently refresh an expired *access* token on the way.
  Future<void> restoreSession() async {
    if (AppConfig.bypassAuth) {
      _user = _stubUser;
      _set(AuthStatus.signedIn);
      return;
    }

    if (!await _repository.hasStoredSession()) {
      _set(AuthStatus.signedOut);
      return;
    }

    _set(AuthStatus.restoring);
    try {
      _user = await _repository.fetchProfile();
      await _settleProfileGate();
      _set(AuthStatus.signedIn);
    } on ApiException catch (e) {
      // The refresh was refused and [handleSessionExpired] has already
      // signed out with the server's reason (password sign-in switched off):
      // keep that message rather than clearing it below.
      if (_status == AuthStatus.signedOut) {
        _user = null;
        return;
      }
      // An expired/rejected session is the normal path here, not an error
      // worth showing: just land on sign-in. A network failure is worth
      // reporting, because the stored session may well still be valid and
      // the user should know why they are being asked to sign in again.
      _user = null;
      _errorMessage = e.isUnauthorized ? null : e.message;
      if (e.isUnauthorized) await _repository.signOut();
      _set(AuthStatus.signedOut);
    }
  }

  /// Returns true on success. The error is held in [errorMessage] rather than
  /// thrown, so the sign-in form can render it inline.
  Future<bool> signIn({required String email, required String password}) async {
    _errorMessage = null;
    _set(AuthStatus.authenticating);

    try {
      _user = await _repository.signIn(email: email, password: password);
      await _settleProfileGate();
      _set(AuthStatus.signedIn);
      return true;
    } on ApiException catch (e) {
      _user = null;
      _errorMessage = e.message;
      _set(AuthStatus.signedOut);
      return false;
    } catch (e) {
      _user = null;
      _errorMessage = 'Unexpected error: $e';
      _set(AuthStatus.signedOut);
      return false;
    }
  }

  /// Google's account picker, then the backend's `POST /auth/google/`.
  /// Returns true on success; closing the picker returns false with no
  /// error. Errors land in [errorMessage] as with [signIn].
  Future<bool> signInWithGoogle() async {
    _errorMessage = null;
    _googleInFlight = true;
    _set(AuthStatus.authenticating);

    try {
      final idToken = await _google.firebaseIdToken();
      _user = await _repository.signInWithGoogle(idToken);
      await _settleProfileGate();
      _googleInFlight = false;
      _set(AuthStatus.signedIn);
      return true;
    } on GoogleSignInCancelled {
      _errorMessage = null;
    } on GoogleSignInFailed catch (e) {
      _errorMessage = e.message;
    } on ApiException catch (e) {
      // 404: the server's GOOGLE_SIGNIN_ENABLED is off.
      _errorMessage =
          e.statusCode == 404
              ? 'Google sign-in is not available right now.'
              : e.message;
      // Let the next try offer the account picker again.
      await _google.signOut();
    } catch (e) {
      _errorMessage = 'Unexpected error: $e';
      await _google.signOut();
    }
    _user = null;
    _googleInFlight = false;
    _set(AuthStatus.signedOut);
    return false;
  }

  Future<void> signOut() async {
    await _repository.signOut();
    // So the next Google sign-in asks which account, not reuses this one.
    await _google.signOut();
    _user = null;
    _errorMessage = null;
    _profileRequired = false;
    _set(AuthStatus.signedOut);
  }

  /// Saves the profile. Returns null on success; on a refusal returns the
  /// exception so the form can show [ApiException.fieldErrors] per field.
  Future<ApiException?> saveProfile(Map<String, String> fields) async {
    if (!isSignedIn) return null;
    try {
      _user = await _repository.updateProfile(fields);
      // The server saved a branch email, so it serves this user now.
      _profileRequired = !_user!.profileComplete;
      notifyListeners();
      return null;
    } on ApiException catch (e) {
      if (e.isUnauthorized && _status != AuthStatus.signedOut) await signOut();
      return e;
    }
  }

  /// Wired to [ApiClient.onProfileIncomplete]: a call was refused with
  /// `403 profile_incomplete`, so show the profile screen from wherever the
  /// user is.
  void handleProfileIncomplete() {
    if (AppConfig.bypassAuth) return;
    if (!isSignedIn || _profileRequired) return;
    _profileRequired = true;
    notifyListeners();
  }

  /// Re-reads the profile, e.g. after the plan changes. Keeps the user signed
  /// in if it fails - a failed refresh of already-displayed data is not a
  /// reason to eject someone.
  Future<void> refreshUser() async {
    if (!isSignedIn) return;
    try {
      _user = await _repository.fetchProfile();
      if (_user!.profileComplete) _profileRequired = false;
      notifyListeners();
    } on ApiException catch (e) {
      // Already signed out by [handleSessionExpired]: keep its message.
      if (e.isUnauthorized && _status != AuthStatus.signedOut) await signOut();
    }
  }

  /// Wired to [ApiClient.onSessionExpired]: the refresh token was rejected
  /// mid-session, so drop to sign-in from wherever the user is.
  ///
  /// [reason] is the server's message when it gave one (password sign-in
  /// switched off); otherwise the usual "session expired" wording is shown.
  void handleSessionExpired([String? reason]) {
    // Under the bypass there is no session to expire, and the stub user holds
    // no token -- so the first authenticated call 401s and would otherwise
    // eject straight back to the sign-in screen the flag exists to skip.
    if (AppConfig.bypassAuth) return;
    if (_status == AuthStatus.signedOut) return;
    _user = null;
    _profileRequired = false;
    _errorMessage = reason ?? 'Your session has expired. Please sign in again.';
    _set(AuthStatus.signedOut);
  }

  void clearError() {
    if (_errorMessage == null) return;
    _errorMessage = null;
    notifyListeners();
  }

  void _set(AuthStatus status) {
    _status = status;
    notifyListeners();
  }
}
