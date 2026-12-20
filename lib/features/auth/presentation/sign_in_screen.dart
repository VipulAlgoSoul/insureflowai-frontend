import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/brand_mark.dart';
import '../../../core/widgets/theme_toggle_button.dart';
import 'auth_controller.dart';

/// Sign-in, matching the mobile rendering of `users/login.html`.
///
/// Layout follows the `@media (max-width: 768px)` block of
/// `apps/core/static/core/css/auth_public.css`: the two-column desktop split
/// collapses to a stack of two cards - a compact brand strip (logo beside the
/// wordmark, feature list and status badge hidden) above the form card.
///
/// Google is the only way in, as on the website since phase 6 (17 Dec 2026):
/// "Continue with Google" signs in through `/api/v1/auth/google/`. The
/// server refuses every password, so there is no email/password form.
class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  Future<void> _signInWithGoogle() async {
    final auth = context.read<AuthController>();
    if (auth.status == AuthStatus.authenticating) return;
    await auth.signInWithGoogle();
    // No navigation here: AuthGate swaps the screen off `status`. On
    // failure the error is already in auth.errorMessage and shows inline.
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final auth = context.watch<AuthController>();
    final isBusy = auth.status == AuthStatus.authenticating;

    return Scaffold(
      // `body.auth-body` paints a coral wash over the dark mesh background.
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [colors.shellAccent.withValues(alpha: 0.11), colors.bgMain],
            stops: const [0, 0.34],
          ),
        ),
        child: SafeArea(
          // The toggle is overlaid rather than placed in the column because
          // this screen has no app bar to host it, and it must not shift the
          // centred card.
          child: Stack(
            children: [
              const Align(
                alignment: Alignment.topRight,
                child: Padding(
                  padding: EdgeInsets.only(top: 4, right: 4),
                  child: ThemeToggleButton(),
                ),
              ),
              LayoutBuilder(
                builder: (context, constraints) {
                  return SingleChildScrollView(
                    // 16px padding, matching the mobile breakpoint.
                    padding: const EdgeInsets.all(16),
                    child: ConstrainedBox(
                      // The desktop form column caps at 440px; keeping that cap
                      // means a tablet or a phone in landscape gets a centred
                      // card instead of a stretched one.
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight - 32,
                        maxWidth: 440,
                      ),
                      child: Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const _BrandStrip(),
                            const SizedBox(height: 14), // .auth-wrapper gap
                            _SignInCard(
                              errorMessage: auth.errorMessage,
                              isBusy: isBusy,
                              onGoogle:
                                  auth.canUseGoogle ? _signInWithGoogle : null,
                              googleInFlight: auth.isGoogleInFlight,
                            ),
                            const SizedBox(height: 18),
                            Text(
                              'InsureFlowAI — © ${DateTime.now().year} '
                              'All rights reserved.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: colors.textMuted,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// `.auth-panel` at the mobile breakpoint: a 52px logo in the first grid
/// column with the wordmark and tagline stacked beside it. The desktop
/// feature list and "System Active" badge are `display: none` here, so they
/// are omitted rather than shrunk.
class _BrandStrip extends StatelessWidget {
  const _BrandStrip();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      child: Row(
        children: [
          const BrandLogo(),
          const SizedBox(width: 14), // column-gap
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const BrandWordmark(),
                const SizedBox(height: 4),
                Text(
                  'Your intelligent insurance management platform.',
                  style: TextStyle(
                    color: colors.textMuted,
                    fontSize: 12.8,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SignInCard extends StatelessWidget {
  const _SignInCard({
    required this.errorMessage,
    required this.isBusy,
    required this.onGoogle,
    required this.googleInFlight,
  });

  final String? errorMessage;
  final bool isBusy;

  /// Null when this build has no Firebase config: Google sign-in, and so
  /// any sign-in, cannot work in it.
  final Future<void> Function()? onGoogle;
  final bool googleInFlight;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Sign in',
            style: TextStyle(
              color: colors.textMain,
              fontSize: 23.7, // 1.48rem
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Use your Google account to open your workspace. New here? '
            'Signing in with Google creates your account.',
            style: TextStyle(color: colors.textMuted, fontSize: 13, height: 1.4),
          ),
          const SizedBox(height: 20),

          if (errorMessage != null) ...[
            _ErrorAlert(message: errorMessage!),
            const SizedBox(height: 16),
          ],

          if (onGoogle != null)
            _GoogleButton(
              onPressed: isBusy ? null : onGoogle,
              inFlight: googleInFlight,
            )
          else
            const _ErrorAlert(
              message:
                  'Google sign-in is not set up in this build of the app, so '
                  'it cannot sign in. Install the latest InsureFlowAI app.',
            ),
          const SizedBox(height: 16),
          Text(
            'Passwords are no longer used to sign in to InsureFlowAI.',
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.textMuted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

/// "Continue with Google": white with Google's four-colour mark, as on the
/// website's login page.
class _GoogleButton extends StatelessWidget {
  const _GoogleButton({required this.onPressed, required this.inFlight});

  final Future<void> Function()? onPressed;
  final bool inFlight;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        foregroundColor: colors.textMain,
        side: BorderSide(color: colors.textMuted.withValues(alpha: 0.35)),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.badge),
        ),
      ),
      child:
          inFlight
              ? const SizedBox(
                height: 20,
                width: 20,
                child: CircularProgressIndicator(strokeWidth: 2.2),
              )
              : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SvgPicture.asset(
                    'assets/images/brand/google_g.svg',
                    width: 18,
                    height: 18,
                  ),
                  const SizedBox(width: 10),
                  const Flexible(
                    child: Text(
                      'Continue with Google',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
    );
  }
}

/// `.alert.alert-error` - the inline banner the login template uses for
/// Django's `messages`.
class _ErrorAlert extends StatelessWidget {
  const _ErrorAlert({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: colors.danger.withValues(alpha: 0.12),
        border: Border.all(color: colors.danger.withValues(alpha: 0.25)),
        borderRadius: BorderRadius.circular(AppRadius.badge),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline, color: colors.danger, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: colors.textMain,
                fontSize: 12.8,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
