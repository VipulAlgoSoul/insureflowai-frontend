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
import 'features/auth/presentation/sign_in_screen.dart';
import 'features/home/data/dashboard_repository.dart';
import 'features/home/presentation/dashboard_controller.dart';
import 'features/shell/presentation/app_shell.dart';
import 'features/subscriptions/data/subscription_repository.dart';
import 'features/subscriptions/presentation/subscription_controller.dart';

/// Composition root: builds the single object graph and hands it to the tree.
///
/// One [TokenStore] and one [ApiClient] for the whole app - two clients would
/// mean two independent token-refresh paths racing each other, and with
/// refresh-token rotation on the server that would invalidate sessions.
class InsureFlowApp extends StatelessWidget {
  const InsureFlowApp({required this.themeController, super.key});

  /// Built in `main` rather than here so the stored theme is already loaded by
  /// the time the first frame paints.
  final ThemeController themeController;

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

    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthController>(
          create: (_) {
            final controller = AuthController(repository: authRepository);
            // The interceptor cannot reach the widget tree, so this is how a
            // dead refresh token mid-session becomes a visible sign-out.
            apiClient.onSessionExpired = controller.handleSessionExpired;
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
        ChangeNotifierProvider<ThemeController>.value(value: themeController),
      ],
      // Only the theme rebuilds on a toggle; the providers above are outside
      // the consumer so a theme change never re-creates a controller and drops
      // its state.
      child: Consumer<ThemeController>(
        builder: (context, theme, _) => MaterialApp(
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
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final status = context.select<AuthController, AuthStatus>((c) => c.status);

    return switch (status) {
      AuthStatus.restoring => const _SplashScreen(),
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
