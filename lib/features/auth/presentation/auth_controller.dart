import 'package:flutter/foundation.dart';

import '../../../core/config/app_config.dart';
import '../../../core/network/api_exception.dart';
import '../../subscriptions/domain/subscription_plan.dart';
import '../data/auth_repository.dart';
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
  AuthController({required AuthRepository repository})
    : _repository = repository;

  final AuthRepository _repository;

  AuthStatus _status = AuthStatus.restoring;
  AppUser? _user;
  String? _errorMessage;

  AuthStatus get status => _status;
  AppUser? get user => _user;
  String? get errorMessage => _errorMessage;

  bool get isSignedIn => _status == AuthStatus.signedIn && _user != null;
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
      _set(AuthStatus.signedIn);
    } on ApiException catch (e) {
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

  Future<void> signOut() async {
    await _repository.signOut();
    _user = null;
    _errorMessage = null;
    _set(AuthStatus.signedOut);
  }

  /// Re-reads the profile, e.g. after the plan changes. Keeps the user signed
  /// in if it fails - a failed refresh of already-displayed data is not a
  /// reason to eject someone.
  Future<void> refreshUser() async {
    if (!isSignedIn) return;
    try {
      _user = await _repository.fetchProfile();
      notifyListeners();
    } on ApiException catch (e) {
      if (e.isUnauthorized) await signOut();
    }
  }

  /// Wired to [ApiClient.onSessionExpired]: the refresh token was rejected
  /// mid-session, so drop to sign-in from wherever the user is.
  void handleSessionExpired() {
    // Under the bypass there is no session to expire, and the stub user holds
    // no token -- so the first authenticated call 401s and would otherwise
    // eject straight back to the sign-in screen the flag exists to skip.
    if (AppConfig.bypassAuth) return;
    if (_status == AuthStatus.signedOut) return;
    _user = null;
    _errorMessage = 'Your session has expired. Please sign in again.';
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
