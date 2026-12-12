import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

/// Where the Flutter app finds the Django backend, and the endpoint paths it
/// talks to.
///
/// The app is a pure client - it has no database of its own. Users, members
/// and subscriptions all live in the same Postgres instance the Django site
/// uses; the only thing stored on the device is the JWT pair (see
/// [TokenStore]), and that is a cache of a server-issued credential, not data.
class AppConfig {
  const AppConfig._();

  /// Overridable at build time so a device/staging build needs no code edit:
  ///
  /// ```
  /// flutter run --dart-define=IFA_API_BASE_URL=http://192.168.1.20:8000
  /// ```
  static const String _baseUrlOverride = String.fromEnvironment(
    'IFA_API_BASE_URL',
    defaultValue: '',
  );

  /// The live backend on the Hostinger VPS (behind Cloudflare, HTTPS).
  static const String productionBaseUrl = 'https://insureflowai.com';

  /// Base origin of the Django server, no trailing slash.
  ///
  /// A release build talks to [productionBaseUrl], so an installable app can
  /// never ship pointing at a laptop. Debug and profile builds default to the
  /// *local* dev server. IFA_API_BASE_URL overrides both. Each platform needs
  /// a different spelling of "the machine running `manage.py runserver`":
  ///  - Android emulator: `10.0.2.2` is the host loopback alias. `localhost`
  ///    there means the emulator itself and would refuse the connection.
  ///  - iOS simulator / desktop / web: they share the host's network stack,
  ///    so plain `localhost` is correct.
  ///
  /// A *physical* Android device matches neither - use the dart-define above
  /// with your machine's LAN IP, or `adb reverse tcp:8000 tcp:8000`.
  static String get baseUrl {
    if (_baseUrlOverride.isNotEmpty) return _baseUrlOverride;
    if (kReleaseMode) return productionBaseUrl;
    if (kIsWeb) return 'http://localhost:8000';
    if (Platform.isAndroid) return 'http://10.0.2.2:8000';
    return 'http://localhost:8000';
  }

  static String get apiRoot => '$baseUrl/api/v1';

  /// Whether the app may send the user to the website to pay for a plan
  /// (plans are paid only there, through Razorpay). On for the APK shared
  /// directly. Google Play forbids in-app links to another way to pay, so a
  /// Play build turns it off, leaving plan details without the link:
  ///
  /// ```
  /// flutter build appbundle --dart-define=IFA_WEB_PLANS=false
  /// ```
  static const bool webPlans = bool.fromEnvironment(
    'IFA_WEB_PLANS',
    defaultValue: true,
  );

  /// The live website's plans page, with [planCode] (`pro`, `advanced`)
  /// highlighted. Always [productionBaseUrl], even in a build talking to a
  /// local server: payment only happens on the real website. Signed out, the
  /// website asks to sign in and comes back.
  static String webPlansUrl([String? planCode]) =>
      planCode == null
          ? '$productionBaseUrl/billing/plans/'
          : '$productionBaseUrl/billing/plans/?plan=$planCode#plan-$planCode';

  /// Dev escape hatch: skip the sign-in screen and land straight on the app
  /// shell with a stub user.
  ///
  /// ```
  /// flutter run --dart-define=IFA_BYPASS_AUTH=true
  /// ```
  ///
  /// `kDebugMode` is AND-ed in deliberately, so even a release build that was
  /// handed the define still gets real auth -- the flag cannot ship enabled.
  /// Nothing is signed in for real: there is no token, so every authenticated
  /// call still 401s and data-backed screens render empty. This exists to work
  /// on UI without a backend, not to fake a session.
  static bool get bypassAuth =>
      kDebugMode &&
      const bool.fromEnvironment('IFA_BYPASS_AUTH', defaultValue: false);

  // --- Endpoints -----------------------------------------------------------
  // Verified against the running backend. `login` and `tokenRefresh` are
  // SimpleJWT's TokenObtainPairView / TokenRefreshView; the rest are the
  // project's own DRF views.

  /// POST {email, password} -> 200 {access, refresh} | 401 {detail}
  static const String login = '/auth/login/';

  /// POST {id_token} -> 200 {status, access, refresh, created, user{...}}
  /// | 400/403/429/503 {status: error, message} | 404 while the server's
  /// Google sign-in is switched off. `id_token` is a Firebase ID token from
  /// [GoogleIdentity]; the refresh token it returns keeps renewing while
  /// password sign-in is off.
  static const String googleSignIn = '/auth/google/';

  /// POST {refresh} -> 200 {access, refresh}
  ///
  /// Returns a *new* refresh token as well, because the backend sets
  /// `ROTATE_REFRESH_TOKENS: True`. Both halves must be persisted or the
  /// session dies at the old refresh token's expiry.
  static const String tokenRefresh = '/auth/token/refresh/';

  /// POST {refresh} -> 200. Blacklists the refresh token (sign out).
  static const String logout = '/auth/logout/';

  /// GET -> {status, user{...}} - see [AppUser.fromJson].
  /// PATCH {agent_code, branch_name, branch_email, branch_email_confirm,
  /// mobile} -> 200 {status, user} | 400 {status: error, errors{field: [..]}}.
  /// Both stay open while the profile is incomplete.
  static const String profile = '/auth/profile/';

  /// GET -> {status, data{...}} - see [DashboardStats.fromJson]
  static const String dashboardStats = '/dashboard/stats/';

  /// GET -> {status, data[{title, link, description, pubDate}]}
  ///
  /// The "Industry Insights" feed behind the home screen's news section. It
  /// predates the versioned API and is served from `/api/insurance-news`, so
  /// this is an absolute URL rather than a path under [apiRoot]. It needs no
  /// authentication.
  static String get insuranceNews => '$baseUrl/api/insurance-news';

  // --- Work tools (CRM, My Quotes, Renewals, InsureSnap) -------------------
  static const String crm = '/crm/';
  static const String crmLeads = '/crm/leads/';
  static String crmLead(int id) => '/crm/leads/$id/';
  static String crmLeadStatus(int id) => '/crm/leads/$id/status/';

  static const String quotesSummary = '/quotes/';
  static const String quotesList = '/quotes/list/';
  static String quoteDetail(String kind, int id) => '/quotes/$kind/$id/';
  static String quoteStatus(String kind, int id) => '/quotes/$kind/$id/status/';

  static const String inspections = '/insuresnap/';
  static String inspection(int id) => '/insuresnap/$id/';
  static String inspectionSend(int id) => '/insuresnap/$id/send/';
  static String inspectionRegenerate(int id) => '/insuresnap/$id/regenerate/';
  static String inspectionCancel(int id) => '/insuresnap/$id/cancel/';

  // Calculator routes live with their products in
  // `features/calculator/data/calc_product.dart`.

  /// Subscriptions land tomorrow. These paths are the *expected* shape and
  /// are not live yet - [SubscriptionRepository] is wired to derive the plan
  /// from the user profile until they exist. Confirm against the backend
  /// before relying on them.
  static const String subscriptionCurrent = '/subscriptions/current/';
  static const String subscriptionPlans = '/subscriptions/plans/';
  static const String subscriptionUsage = '/subscriptions/usage/';

  // LashwanaAI (apps/lashwana_ai): premium-plan assistant. Stateless on the
  // server: the app holds the chat and sends it back as a signed token.
  static const String lashwanaAccess = '/lashwana-ai/access/';
  static const String lashwanaStart = '/lashwana-ai/conversations/';
  static const String lashwanaMessages = '/lashwana-ai/messages/';
  static const String lashwanaDocuments = '/lashwana-ai/documents/';

  // Notifications (apps/notifications/api): plan usage warnings and others.
  static const String notifications = '/notifications/';
  static String notificationRead(int id) => '/notifications/$id/read/';
  static const String notificationsReadAll = '/notifications/read-all/';

  // OCR (apps/ocr): documents are read on the phone; this only says who may.
  static const String ocrAccess = '/ocr/access/';

  // --- Timeouts ------------------------------------------------------------
  static const Duration connectTimeout = Duration(seconds: 15);
  static const Duration receiveTimeout = Duration(seconds: 20);

  /// An AI turn can run several engine calls and model round trips.
  static const Duration aiReceiveTimeout = Duration(seconds: 120);
}
