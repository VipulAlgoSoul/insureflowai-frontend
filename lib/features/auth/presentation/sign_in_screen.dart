import 'package:flutter/material.dart';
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
/// Credentials are the same email + password as the web UI; both hit
/// `/api/v1/auth/login/` against the same Postgres user table.
class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _passwordFocus = FocusNode();

  bool _obscurePassword = true;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final auth = context.read<AuthController>();
    // Guard on `authenticating` specifically, not the broader `isBusy`:
    // isBusy also covers `restoring`, which would make the form inert if this
    // screen were ever mounted during session restore.
    if (auth.status == AuthStatus.authenticating) return;

    // Dismiss the keyboard so the inline error is not hidden behind it.
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    await auth.signIn(
      email: _emailController.text,
      password: _passwordController.text,
    );
    // No navigation here: AuthGate swaps the screen off `status`, so a
    // successful sign-in is reflected by the tree rebuilding. On failure the
    // error is already in auth.errorMessage and renders inline below.
  }

  /// Only checks for an obviously malformed address. Whether the account
  /// exists is the backend's answer to give, not the form's.
  String? _validateEmail(String? value) {
    final email = value?.trim() ?? '';
    if (email.isEmpty) return 'Enter your email address';
    if (!email.contains('@') || !email.contains('.') || email.length < 5) {
      return 'Enter a valid email address';
    }
    return null;
  }

  String? _validatePassword(String? value) {
    // Worded differently from the field's "Enter your password" hint, which
    // is also on screen when the field is empty - the same sentence twice
    // reads like a rendering glitch.
    if (value == null || value.isEmpty) return 'Password is required';
    return null;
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
                            _FormCard(
                              formKey: _formKey,
                              emailController: _emailController,
                              passwordController: _passwordController,
                              passwordFocus: _passwordFocus,
                              obscurePassword: _obscurePassword,
                              onToggleObscure:
                                  () => setState(
                                    () => _obscurePassword = !_obscurePassword,
                                  ),
                              validateEmail: _validateEmail,
                              validatePassword: _validatePassword,
                              errorMessage: auth.errorMessage,
                              isBusy: isBusy,
                              onSubmit: _submit,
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

class _FormCard extends StatelessWidget {
  const _FormCard({
    required this.formKey,
    required this.emailController,
    required this.passwordController,
    required this.passwordFocus,
    required this.obscurePassword,
    required this.onToggleObscure,
    required this.validateEmail,
    required this.validatePassword,
    required this.errorMessage,
    required this.isBusy,
    required this.onSubmit,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController emailController;
  final TextEditingController passwordController;
  final FocusNode passwordFocus;
  final bool obscurePassword;
  final VoidCallback onToggleObscure;
  final String? Function(String?) validateEmail;
  final String? Function(String?) validatePassword;
  final String? errorMessage;
  final bool isBusy;
  final Future<void> Function() onSubmit;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Form(
        key: formKey,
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
              'Enter your credentials to access your workspace.',
              style: TextStyle(color: colors.textMuted, fontSize: 13),
            ),
            const SizedBox(height: 20),

            if (errorMessage != null) ...[
              _ErrorAlert(message: errorMessage!),
              const SizedBox(height: 16),
            ],

            _FieldLabel('Email address'),
            const SizedBox(height: 7),
            TextFormField(
              controller: emailController,
              enabled: !isBusy,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autocorrect: false,
              autofillHints: const [AutofillHints.email],
              validator: validateEmail,
              onFieldSubmitted: (_) => passwordFocus.requestFocus(),
              style: TextStyle(color: colors.textMain, fontSize: 14),
              decoration: const InputDecoration(
                hintText: 'you@example.com',
                prefixIcon: Icon(Icons.mail_outline, size: 19),
              ),
            ),
            const SizedBox(height: 16),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Flexible so a scaled-up font shortens the label instead of
                // pushing the link off the card.
                const Flexible(child: _FieldLabel('Password')),
                const SizedBox(width: 8),
                // The web UI links to Django's password-reset flow. There is
                // no app-side reset screen yet, so this points the user at
                // the web flow instead of silently doing nothing.
                Flexible(
                  child: GestureDetector(
                    onTap: () => _showForgotPasswordNotice(context),
                    child: Text(
                      'Forgot password?',
                      textAlign: TextAlign.right,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.accentBlue,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 7),
            TextFormField(
              controller: passwordController,
              focusNode: passwordFocus,
              enabled: !isBusy,
              obscureText: obscurePassword,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.password],
              validator: validatePassword,
              onFieldSubmitted: (_) => onSubmit(),
              style: TextStyle(color: colors.textMain, fontSize: 14),
              decoration: InputDecoration(
                hintText: 'Enter your password',
                prefixIcon: const Icon(Icons.lock_outline, size: 19),
                // Mirrors togglePassword() and its eye / eye-slash swap.
                suffixIcon: IconButton(
                  onPressed: onToggleObscure,
                  icon: Icon(
                    obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 19,
                  ),
                  tooltip: obscurePassword ? 'Show password' : 'Hide password',
                ),
              ),
            ),
            const SizedBox(height: 22),

            ElevatedButton(
              onPressed: isBusy ? null : onSubmit,
              child:
                  isBusy
                      ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Colors.white,
                        ),
                      )
                      : const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text('Sign in'),
                          SizedBox(width: 8),
                          Icon(Icons.arrow_forward, size: 18),
                        ],
                      ),
            ),
            const SizedBox(height: 18),

            // Wrap, not Row: at a large system font scale the two strings
            // exceed the card width and a Row would overflow rather than
            // reflow onto a second line.
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 4,
              children: [
                Text(
                  "Don't have an account?",
                  style: TextStyle(color: colors.textMuted, fontSize: 12.8),
                ),
                GestureDetector(
                  onTap: () => _showRegisterNotice(context),
                  child: Text(
                    'Sign up / Register',
                    style: TextStyle(
                      color: colors.accentBlue,
                      fontSize: 12.8,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showForgotPasswordNotice(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Password reset runs on the web for now — use '
          '/users/password-reset/ on the InsureFlowAI site.',
        ),
        duration: Duration(seconds: 4),
      ),
    );
  }

  void _showRegisterNotice(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Registration runs on the web for now — new accounts need '
          'email verification before first sign-in.',
        ),
        duration: Duration(seconds: 4),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        color: context.colors.textSecondary,
        fontSize: 12.8,
        fontWeight: FontWeight.w500,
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
