import 'package:flutter/material.dart';

import '../../../../core/format/money.dart';
import '../../../../core/theme/app_colors.dart';
import '../../data/calculator_repository.dart';
import 'calc_fields.dart';

/// What the agent typed into the customer section.
class CustomerDetails {
  const CustomerDetails({
    required this.name,
    required this.mobile,
    required this.email,
    required this.addToCrm,
    this.regNo = '',
  });

  final String name;
  final String mobile;
  final String email;
  final bool addToCrm;

  /// Vehicle products only.
  final String regNo;

  /// The keys every web save view reads, trimmed as the web trims them.
  /// Add product extras (e.g. `reg_no`) yourself if the web sends them.
  Map<String, dynamic> toPayload() => {
    'proposer_name': name.trim(),
    'mobile': mobile.trim(),
    'email': email.trim(),
    'add_to_crm': addToCrm,
  };
}

/// The customer box at the end of every calculator: name, mobile, email,
/// (registration number), "Add this customer to CRM?" and Save.
///
/// [onSave] does the saving and returns an error message to show, or null
/// when the quote was saved (the caller shows [showQuoteSavedDialog]).
/// Name and mobile are required, as on the web; [onSave] is not called
/// without them.
class CustomerSaveSection extends StatefulWidget {
  const CustomerSaveSection({
    super.key,
    required this.onSave,
    required this.saving,
    this.title = 'Customer',
    this.askRegNo = false,
    this.regNoHint = 'KL07CD4567',
    this.enabled = true,
    this.disabledReason,
    this.leading = const [],
  });

  final Future<String?> Function(CustomerDetails details) onSave;
  final bool saving;
  final String title;
  final bool askRegNo;
  final String regNoHint;

  /// False while there is nothing priced to save.
  final bool enabled;
  final String? disabledReason;

  /// Product-specific fields shown above the standard ones.
  final List<Widget> leading;

  @override
  State<CustomerSaveSection> createState() => _CustomerSaveSectionState();
}

class _CustomerSaveSectionState extends State<CustomerSaveSection> {
  String _name = '';
  String _mobile = '';
  String _email = '';
  String _regNo = '';
  bool _addToCrm = false;
  String? _error;

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (_name.trim().isEmpty || _mobile.trim().isEmpty) {
      setState(() => _error = 'Please enter proposer name and mobile number.');
      return;
    }
    setState(() => _error = null);
    final error = await widget.onSave(
      CustomerDetails(
        name: _name,
        mobile: _mobile,
        email: _email,
        regNo: _regNo,
        addToCrm: _addToCrm,
      ),
    );
    if (mounted && error != null) setState(() => _error = error);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return CalcSection(
      title: widget.title,
      children: [
        ...widget.leading,
        FieldBlock(
          label: 'Proposer Name',
          required: true,
          child: CalcTextField(
            value: _name,
            hint: 'Full name',
            textCapitalization: TextCapitalization.words,
            onChanged: (v) => _name = v,
          ),
        ),
        FieldBlock(
          label: 'Mobile Number',
          required: true,
          child: CalcTextField(
            value: _mobile,
            hint: '10-digit mobile',
            keyboardType: TextInputType.phone,
            onChanged: (v) => _mobile = v,
          ),
        ),
        FieldBlock(
          label: 'Email (Optional)',
          child: CalcTextField(
            value: _email,
            hint: 'email@example.com',
            keyboardType: TextInputType.emailAddress,
            onChanged: (v) => _email = v,
          ),
        ),
        if (widget.askRegNo)
          FieldBlock(
            label: 'Vehicle Reg No.',
            child: CalcTextField(
              value: _regNo,
              hint: widget.regNoHint,
              textCapitalization: TextCapitalization.characters,
              onChanged: (v) => _regNo = v,
            ),
          ),
        CheckboxListTile(
          value: _addToCrm,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(
            'Add this customer to CRM?',
            style: TextStyle(color: colors.textSecondary, fontSize: 14),
          ),
          onChanged: (v) => setState(() => _addToCrm = v ?? false),
        ),
        if (_error != null)
          NoticeBanner(
            text: _error!,
            color: colors.danger,
            icon: Icons.error_outline,
          ),
        if (!widget.enabled && widget.disabledReason != null)
          FieldNote(widget.disabledReason!, warn: true),
        const SizedBox(height: 8),
        ElevatedButton(
          onPressed: widget.saving || !widget.enabled ? null : _save,
          child:
              widget.saving
                  ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                  : const Text('Save quote'),
        ),
      ],
    );
  }
}

/// "Quote saved" (or "Already saved"), then back to where the calculator was
/// opened from, as the web goes on to My Quotes.
Future<void> showQuoteSavedDialog(
  BuildContext context,
  SavedQuote quote,
) async {
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder:
        (context) => AlertDialog(
          icon: Icon(
            Icons.check_circle,
            color: context.colors.success,
            size: 40,
          ),
          title: Text(quote.alreadySaved ? 'Already saved' : 'Quote saved'),
          content: Text(
            'Quote #${quote.id} · Total '
            '${formatRupees(quote.totalPremium, decimals: 0)}'
            '${quote.addedToCrm ? '\nCustomer added to CRM.' : ''}',
            textAlign: TextAlign.center,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Done'),
            ),
          ],
        ),
  );
  if (context.mounted) Navigator.of(context).pop();
}
