import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/brand_mark.dart';
import '../../home/presentation/dashboard_controller.dart';
import '../../notifications/presentation/notifications_controller.dart';
import '../../subscriptions/presentation/subscription_controller.dart';
import 'auth_controller.dart';

/// "Complete your profile" (profile first, phase 2), matching the web's
/// `users/complete_profile.html` and its `_profile_fields.html`.
///
/// Two uses:
///  - the gate: [AuthGate] shows it in place of the app while the server
///    says `profile_complete: false`. No way past it but Save or Sign out.
///  - editing: pushed from the account menu ([editing] true); pops on save.
///
/// First and last name come first: the server's sign-up rule (required,
/// letters, spaces, ' - . only, at most 50 characters), the same as the
/// website's Settings page. A Google sign-up whose names Google did not
/// send fills them in here.
///
/// Every rule (names, agency code format and uniqueness, branch name
/// characters, the two branch emails matching, phone format and uniqueness)
/// is the server's, through `PATCH /api/v1/auth/profile/`; this screen only shows
/// its answers beside each field.
class CompleteProfileScreen extends StatefulWidget {
  const CompleteProfileScreen({super.key, this.editing = false});

  final bool editing;

  @override
  State<CompleteProfileScreen> createState() => _CompleteProfileScreenState();
}

class _CompleteProfileScreenState extends State<CompleteProfileScreen> {
  late final TextEditingController _firstName;
  late final TextEditingController _lastName;
  late final TextEditingController _branchEmail;
  late final TextEditingController _branchEmailConfirm;
  late final TextEditingController _branchName;
  late final TextEditingController _agentCode;
  late final TextEditingController _mobile;

  bool _saving = false;
  String? _formError;
  Map<String, String> _fieldErrors = const {};

  @override
  void initState() {
    super.initState();
    final user = context.read<AuthController>().user;
    _firstName = TextEditingController(text: user?.firstName ?? '');
    _lastName = TextEditingController(text: user?.lastName ?? '');
    _branchEmail = TextEditingController(text: user?.branchEmail ?? '');
    _branchEmailConfirm = TextEditingController();
    // The web form pre-fills an empty profile from the old Branch row
    // (`Branch.display_name` and its email). The API sends neither, so the
    // app starts from the saved values only.
    _branchName = TextEditingController(text: user?.branchName ?? '');
    _agentCode = TextEditingController(text: user?.agentCode ?? '');
    _mobile = TextEditingController(text: user?.mobile ?? '');
  }

  @override
  void dispose() {
    _firstName.dispose();
    _lastName.dispose();
    _branchEmail.dispose();
    _branchEmailConfirm.dispose();
    _branchName.dispose();
    _agentCode.dispose();
    _mobile.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _formError = null;
      _fieldErrors = const {};
    });

    final auth = context.read<AuthController>();
    final error = await auth.saveProfile({
      'first_name': _firstName.text.trim(),
      'last_name': _lastName.text.trim(),
      'branch_email': _branchEmail.text.trim(),
      'branch_email_confirm': _branchEmailConfirm.text.trim(),
      'branch_name': _branchName.text.trim(),
      'agent_code': _agentCode.text.trim(),
      'mobile': _mobile.text.trim(),
    });
    if (!mounted) return;

    if (error == null) {
      setState(() => _saving = false);
      if (widget.editing) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Profile saved.')));
        Navigator.of(context).pop();
      }
      // As the gate, AuthGate swaps to the app once profile_complete is true.
      return;
    }

    setState(() {
      _saving = false;
      _fieldErrors = error.fieldErrors;
      // Field errors show under their fields; the banner is for the rest.
      _formError =
          error.fieldErrors.isEmpty
              ? error.message
              : 'Please correct the highlighted fields.';
    });
  }

  Future<void> _signOut() async {
    await context.read<AuthController>().signOut();
    if (!mounted) return;
    context.read<DashboardController>().reset();
    context.read<SubscriptionController>().reset();
    context.read<NotificationsController>().reset();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    final form = AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.editing ? 'Your profile' : 'Complete your profile',
            style: TextStyle(
              color: colors.textMain,
              fontSize: 23.7,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Inspection reports will be sent to your branch email.',
            style: TextStyle(color: colors.textMuted, fontSize: 13),
          ),
          const SizedBox(height: 20),
          if (_formError != null) ...[
            _Banner(message: _formError!),
            const SizedBox(height: 16),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _Field(
                  label: 'First name *',
                  controller: _firstName,
                  error: _fieldErrors['first_name'],
                  enabled: !_saving,
                  autofillHints: const [AutofillHints.givenName],
                  capitalization: TextCapitalization.words,
                  maxLength: 50,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _Field(
                  label: 'Last name *',
                  controller: _lastName,
                  error: _fieldErrors['last_name'],
                  enabled: !_saving,
                  autofillHints: const [AutofillHints.familyName],
                  capitalization: TextCapitalization.words,
                  maxLength: 50,
                ),
              ),
            ],
          ),
          _Field(
            label: 'Branch email *',
            controller: _branchEmail,
            error: _fieldErrors['branch_email'],
            enabled: !_saving,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            maxLength: 254,
          ),
          _Field(
            label: 'Branch email again *',
            controller: _branchEmailConfirm,
            error: _fieldErrors['branch_email_confirm'],
            enabled: !_saving,
            keyboardType: TextInputType.emailAddress,
            maxLength: 254,
            hint:
                widget.editing
                    ? 'Only needed if you change the branch email'
                    : null,
          ),
          _Field(
            label: 'Branch name',
            controller: _branchName,
            error: _fieldErrors['branch_name'],
            enabled: !_saving,
            maxLength: 100,
          ),
          _Field(
            label: 'Agency code',
            controller: _agentCode,
            error: _fieldErrors['agent_code'],
            enabled: !_saving,
            hint: 'e.g. AGXXXXXXX',
            capitalization: TextCapitalization.characters,
            maxLength: 40,
          ),
          _Field(
            label: 'Phone',
            controller: _mobile,
            error: _fieldErrors['mobile'],
            enabled: !_saving,
            hint: '',
            keyboardType: TextInputType.phone,
            maxLength: 40,
            last: true,
            onSubmitted: _save,
          ),
          const SizedBox(height: 22),
          ElevatedButton(
            onPressed: _saving ? null : _save,
            child:
                _saving
                    ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Colors.white,
                      ),
                    )
                    : const Text('Save'),
          ),
          if (!widget.editing) ...[
            const SizedBox(height: 10),
            TextButton.icon(
              onPressed: _saving ? null : _signOut,
              icon: Icon(Icons.logout, size: 17, color: colors.danger),
              label: Text('Sign out', style: TextStyle(color: colors.danger)),
            ),
          ],
        ],
      ),
    );

    return Scaffold(
      backgroundColor: colors.bgMain,
      appBar: widget.editing ? AppBar(title: const Text('Profile')) : null,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!widget.editing) ...[
                    const SizedBox(height: 12),
                    const Center(child: BrandLogo(size: 52)),
                    const SizedBox(height: 18),
                  ],
                  form,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.label,
    required this.controller,
    required this.enabled,
    this.error,
    this.hint,
    this.keyboardType,
    this.autofillHints,
    this.capitalization = TextCapitalization.none,
    this.maxLength,
    this.last = false,
    this.onSubmitted,
  });

  final String label;
  final TextEditingController controller;
  final bool enabled;
  final String? error;
  final String? hint;
  final TextInputType? keyboardType;
  final Iterable<String>? autofillHints;
  final TextCapitalization capitalization;
  final int? maxLength;
  final bool last;
  final VoidCallback? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            label,
            style: TextStyle(
              color: colors.textSecondary,
              fontSize: 12.8,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 7),
          TextField(
            controller: controller,
            enabled: enabled,
            keyboardType: keyboardType,
            autofillHints: autofillHints,
            autocorrect: false,
            textCapitalization: capitalization,
            maxLength: maxLength,
            textInputAction: last ? TextInputAction.done : TextInputAction.next,
            onSubmitted: onSubmitted == null ? null : (_) => onSubmitted!(),
            style: TextStyle(color: colors.textMain, fontSize: 14),
            decoration: InputDecoration(
              hintText: hint,
              errorText: error,
              errorMaxLines: 3,
              counterText: '',
            ),
          ),
        ],
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.message});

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
