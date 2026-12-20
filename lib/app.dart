import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/network/api_client.dart';
import 'core/network/token_store.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_controller.dart';
import 'core/widgets/brand_mark.dart';
import 'features/auth/data/auth_repository.dart';
import 'features/auth/presentation/auth_controller.dart';
import 'features/auth/presentation/complete_profile_screen.dart';
import 'features/auth/presentation/sign_in_screen.dart';
import 'features/calculator/data/calculator_repository.dart';
import 'features/home/data/dashboard_repository.dart';
import 'features/home/presentation/dashboard_controller.dart';
import 'features/shell/presentation/app_shell.dart';
import 'features/subscriptions/data/subscription_repository.dart';
import 'features/subscriptions/presentation/subscription_controller.dart';
import 'features/crm/data/crm_book.dart';
import 'features/insuresnap/data/insuresnap_repository.dart';
import 'features/lashwana_ai/data/lashwana_repository.dart';
import 'features/notifications/data/notifications_repository.dart';
import 'features/notifications/presentation/notifications_controller.dart';
import 'features/auth/data/google_identity.dart';
import 'features/ocr/data/ocr_repository.dart';
import 'features/lashwana_ai/presentation/lashwana_controller.dart';
import 'features/quotes/data/quotes_repository.dart';
import 'features/renewals/data/renewal_register.dart';

/// Composition root: builds the single object graph and hands it to the tree.
///
/// One [TokenStore] and one [ApiClient] for the whole app - two clients would
/// mean two independent token-refresh paths racing each other, and with
/// refresh-token rotation on the server that would invalidate sessions.
class InsureFlowApp extends StatelessWidget {
  const InsureFlowApp({
    required this.themeController,
    this.googleIdentity = const UnavailableGoogleIdentity(),
    super.key,
  });

  /// Built in `main` rather than here so the stored theme is already loaded by
  /// the time the first frame paints.
  final ThemeController themeController;

  /// Started in `main` (Firebase must initialise before the first frame);
  /// unavailable when this build has no Firebase config.
  final GoogleIdentity googleIdentity;

  @override
  Widget build(BuildContext context) {
    final tokenStore = TokenStore();
    final apiClient = ApiClient(tokenStore: tokenStore);

    final authRepository = AuthRepository(
      client: apiClient,
      tokenStore: tokenStore,
    );
    final dashboardRepository = DashboardRepository(client: apiClient);
    final subscriptionRepository = SubscriptionRepository(client: apiClient);
    // The CRM is kept on this phone, never on the server.
    final crmBook = CrmBook();
    // Set once the auth controller exists: whose CRM a saved quote joins.
    int? signedInUserId;
    final calculatorRepository = CalculatorRepository(
      client: apiClient,
      addToCrm: (contact) async {
        final userId = signedInUserId;
        if (userId == null) return false;
        (await crmBook.storeFor(userId)).addFromQuote(
          contact,
          now: DateTime.now(),
        );
        return true;
      },
    );
    final quotesRepository = QuotesRepository(client: apiClient);
    // The renewal register is kept on this phone, never on the server.
    final renewalRegister = RenewalRegister();
    final insuresnapRepository = InsuresnapRepository(client: apiClient);
    final lashwanaRepository = LashwanaRepository(client: apiClient);
    final ocrRepository = OcrRepository(client: apiClient);
    final notificationsRepository = NotificationsRepository(client: apiClient);

    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthController>(
          create: (_) {
            final controller = AuthController(
              repository: authRepository,
              googleIdentity: googleIdentity,
            );
            // The interceptor cannot reach the widget tree, so this is how a
            // dead refresh token mid-session becomes a visible sign-out.
            apiClient.onSessionExpired = controller.handleSessionExpired;
            // Same for "complete your profile first" (403 profile_incomplete).
            apiClient.onProfileIncomplete = controller.handleProfileIncomplete;
            // Close the open register and CRM when their user signs out.
            controller.addListener(() {
              signedInUserId = controller.user?.id;
              if (controller.user == null) {
                renewalRegister.close();
                crmBook.close();
              }
            });
            controller.restoreSession();
            return controller;
          },
        ),
        ChangeNotifierProvider<DashboardController>(
          create: (_) => DashboardController(repository: dashboardRepository),
        ),
        ChangeNotifierProvider<SubscriptionController>(
          create:
              (_) => SubscriptionController(repository: subscriptionRepository),
        ),
        ChangeNotifierProvider<NotificationsController>(
          create:
              (_) =>
                  NotificationsController(repository: notificationsRepository),
        ),
        ChangeNotifierProvider<ThemeController>.value(value: themeController),
        // Read by each calculator screen's own controller, which lives only
        // as long as that screen.
        Provider<CalculatorRepository>.value(value: calculatorRepository),
        // Work tools: each screen creates its own controller from these.
        Provider<CrmBook>.value(value: crmBook),
        Provider<QuotesRepository>.value(value: quotesRepository),
        Provider<RenewalRegister>.value(value: renewalRegister),
        Provider<InsuresnapRepository>.value(value: insuresnapRepository),
        Provider<OcrRepository>.value(value: ocrRepository),
        // LashwanaAI: app-wide so a minimised chat survives tab changes.
        ChangeNotifierProvider<LashwanaController>(
          create:
              (_) => LashwanaController(
                repository: lashwanaRepository,
                // Helps the phone find client names to take out of a
                // document before it is sent; the register and the CRM stay
                // here. A store that cannot open adds no names.
                clientNames:
                    (userId) async => [
                      ...await _namesOr(
                        () async => [
                          for (final row
                              in (await renewalRegister.storeFor(userId)).all())
                            row.clientName,
                        ],
                      ),
                      ...await _namesOr(
                        () async => [
                          for (final lead
                              in (await crmBook.storeFor(userId)).all())
                            lead.clientName,
                        ],
                      ),
                    ],
              ),
        ),
      ],
      // Only the theme rebuilds on a toggle; the providers above are outside
      // the consumer so a theme change never re-creates a controller and drops
      // its state.
      child: Consumer<ThemeController>(
        builder:
            (context, theme, _) => MaterialApp(
              title: 'InsureFlowAI',
              debugShowCheckedModeBanner: false,
              theme: AppTheme.light(),
              darkTheme: AppTheme.dark(),
              // Default when nothing is stored is light, matching the web shell's
              // `readSavedTheme() || (isPhone ? 'light' : 'dark')` in `base.html`
              // for a phone viewport. See [ThemeController].
              themeMode: theme.mode,
              home: const AuthGate(),
            ),
      ),
    );
  }
}

/// Chooses between the sign-in screen and the app shell based on auth state.
///
/// This is the only place that decision is made - no screen pushes or pops to
/// log a user in or out, they just change [AuthController.status].
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  /// Coming back to the app re-reads the profile, so a plan changed on the
  /// website or by the admin shows without signing out and in.
  late final AppLifecycleListener _lifecycle = AppLifecycleListener(
    onResume: () {
      final auth = context.read<AuthController>();
      if (auth.isSignedIn) auth.refreshUser();
    },
  );

  @override
  void initState() {
    super.initState();
    _lifecycle; // start listening
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (status, needsProfile) = context
        .select<AuthController, (AuthStatus, bool)>(
          (c) => (c.status, c.needsProfile),
        );

    // The gate lives on the root route. When it takes over (profile needed,
    // or signed out), close any screen pushed on top of it, or the
    // profile/sign-in screen would sit hidden underneath.
    if (needsProfile || status != AuthStatus.signedIn) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!context.mounted) return;
        final navigator = Navigator.of(context);
        if (navigator.canPop()) navigator.popUntil((route) => route.isFirst);
      });
    }

    return switch (status) {
      AuthStatus.restoring => const _SplashScreen(),
      // Profile first: the server refuses every other call until the branch
      // email is saved, so the app shows nothing else.
      AuthStatus.signedIn when needsProfile => const CompleteProfileScreen(),
      AuthStatus.signedIn => const AppShell(),
      AuthStatus.signedOut || AuthStatus.authenticating => const SignInScreen(),
    };
  }
}

/// Shown while the stored session is being checked on launch.
class _SplashScreen extends StatelessWidget {
  const _SplashScreen();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Scaffold(
      backgroundColor: colors.bgMain,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const BrandLogo(size: 64),
            const SizedBox(height: 18),
            const BrandWordmark(fontSize: 23),
            const SizedBox(height: 26),
            SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.2,
                color: colors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// [read]'s names, or none when that store cannot be opened.
Future<List<String>> _namesOr(Future<List<String>> Function() read) async {
  try {
    return await read();
  } catch (_) {
    return const [];
  }
}
