import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// The user closed Google's account picker. Not an error worth showing.
class GoogleSignInCancelled implements Exception {
  const GoogleSignInCancelled();
}

/// Google sign-in failed on the phone, before the backend was asked.
/// [message] is display-ready.
class GoogleSignInFailed implements Exception {
  const GoogleSignInFailed(this.message);

  final String message;

  @override
  String toString() => 'GoogleSignInFailed: $message';
}

/// The phone's half of "Sign in with Google": Google's account picker, then
/// Firebase, ending with a Firebase ID token for the backend's
/// `POST /api/v1/auth/google/` (apps.users.services.google_auth checks it).
///
/// Abstract so tests and builds without Firebase can swap it out.
abstract class GoogleIdentity {
  /// Whether the button should show: Firebase started (the app has a
  /// `google-services.json`).
  bool get isAvailable;

  /// A fresh Firebase ID token for the account the user picks.
  ///
  /// Throws [GoogleSignInCancelled] when the picker is closed and
  /// [GoogleSignInFailed] for anything else.
  Future<String> firebaseIdToken();

  /// Forgets the Google account on the phone, so the next sign-in shows the
  /// picker again. Never throws.
  Future<void> signOut();
}

/// [GoogleIdentity] with `google_sign_in` (Credential Manager on Android)
/// and `firebase_auth`.
class FirebaseGoogleIdentity implements GoogleIdentity {
  FirebaseGoogleIdentity._(this._available);

  /// Starts Firebase. Never throws: without a Firebase config (no
  /// `google-services.json` yet, or a platform not set up) Google sign-in is
  /// simply unavailable and the button stays hidden.
  static Future<FirebaseGoogleIdentity> start() async {
    try {
      await Firebase.initializeApp();
      // serverClientId comes from google-services.json
      // (`default_web_client_id`), which the Google services Gradle plugin
      // turns into an Android resource.
      await GoogleSignIn.instance.initialize();
      return FirebaseGoogleIdentity._(true);
    } catch (e) {
      debugPrint('Google sign-in unavailable: $e');
      return FirebaseGoogleIdentity._(false);
    }
  }

  final bool _available;

  @override
  bool get isAvailable => _available;

  @override
  Future<String> firebaseIdToken() async {
    if (!_available) {
      throw const GoogleSignInFailed('Google sign-in is not set up in this app.');
    }

    final GoogleSignInAccount account;
    try {
      account = await GoogleSignIn.instance.authenticate();
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        throw const GoogleSignInCancelled();
      }
      debugPrint('Google sign-in failed: ${e.code} ${e.description}');
      throw const GoogleSignInFailed(
        "We couldn't sign you in with Google. Please try again.",
      );
    }

    final googleIdToken = account.authentication.idToken;
    if (googleIdToken == null) {
      throw const GoogleSignInFailed(
        "We couldn't sign you in with Google. Please try again.",
      );
    }

    try {
      final result = await FirebaseAuth.instance.signInWithCredential(
        GoogleAuthProvider.credential(idToken: googleIdToken),
      );
      // A fresh sign-in, so auth_time is now: the backend refuses a token
      // whose Google sign-in is more than 5 minutes old.
      final token = await result.user?.getIdToken();
      if (token == null) {
        throw const GoogleSignInFailed(
          "We couldn't sign you in with Google. Please try again.",
        );
      }
      return token;
    } on FirebaseAuthException catch (e) {
      debugPrint('Firebase sign-in failed: ${e.code} ${e.message}');
      throw GoogleSignInFailed(
        e.code == 'network-request-failed'
            ? 'Cannot reach Google. Check your connection and try again.'
            : "We couldn't sign you in with Google. Please try again.",
      );
    } finally {
      // The backend's JWTs are the session; nothing else needs Firebase's.
      // The web does the same right after posting the token.
      await _quietly(FirebaseAuth.instance.signOut);
    }
  }

  @override
  Future<void> signOut() async {
    if (!_available) return;
    await _quietly(GoogleSignIn.instance.signOut);
  }

  static Future<void> _quietly(Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      debugPrint('Google sign-out step failed: $e');
    }
  }
}

/// [GoogleIdentity] for builds and tests without Firebase: the button is
/// hidden.
class UnavailableGoogleIdentity implements GoogleIdentity {
  const UnavailableGoogleIdentity();

  @override
  bool get isAvailable => false;

  @override
  Future<String> firebaseIdToken() async =>
      throw const GoogleSignInFailed('Google sign-in is not set up in this app.');

  @override
  Future<void> signOut() async {}
}
