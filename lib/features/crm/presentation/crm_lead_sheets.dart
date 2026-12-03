import 'package:flutter/material.dart';

import '../../../core/data/paged.dart';
import '../../../core/format/money.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/work_ui.dart';
import '../domain/crm_lead.dart';
import 'crm_controller.dart';
import 'crm_screen.dart';

Future<T?> _sheet<T>(BuildContext context, WidgetBuilder builder) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: context.colors.bgCard,
      builder: builder,
    );

/// The web "Add New Contact" form: client name and phone required.
Future<CrmLead?> showAddLeadSheet(
  BuildContext context, {
  required List<Choice> productChoices,
  required Future<CrmLead> Function(Map<String, dynamic>) onSubmit,
}) => _sheet<CrmLead>(
  context,
  (_) => _AddLeadForm(productChoices: productChoices, onSubmit: onSubmit),
);

class _AddLeadForm extends StatefulWidget {
  const _AddLeadForm({required this.productChoices, required this.onSubmit});

  final List<Choice> productChoices;
  final Future<CrmLead> Function(Map<String, dynamic>) onSubmit;

  @override
  State<_AddLeadForm> createState() => _AddLeadFormState();
}

class _AddLeadFormState extends State<_AddLeadForm> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _vehicle = TextEditingController();
  final _policy = TextEditingController();
  final _premium = TextEditingController();
  final _notes = TextEditingController();
  String _product = 'motor';
  DateTime? _expiry;
  bool _busy = false;
  Map<String, String> _serverErrors = const {};
  String? _error;

  @override
  void dispose() {
    for (final c in [
      _name,
      _phone,
      _email,
      _vehicle,
      _policy,
      _premium,
      _notes,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickExpiry() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _expiry ?? now,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 5),
    );
    if (picked != null) setState(() => _expiry = picked);
  }

  Future<void> _submit() async {
    setState(() {
      _serverErrors = const {};
      _error = null;
    });
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final e = _expiry;
    try {
      final lead = await widget.onSubmit({
        'client_name': _name.text.trim(),
        'phone': _phone.text.trim(),
        'email': _email.text.trim(),
        'product_type': _product,
        'vehicle_reg': _vehicle.text.trim().toUpperCase(),
        'policy_ref': _policy.text.trim(),
        if (_premium.text.trim().isNotEmpty) 'premium': _premium.text.trim(),
        if (e != null)
          'expiry_date':
              '${e.year}-${e.month.toString().padLeft(2, '0')}-${e.day.toString().padLeft(2, '0')}',
        'notes': _notes.text.trim(),
      });
      if (mounted) Navigator.of(context).pop(lead);
    } on ApiException catch (err) {
      setState(() {
        _busy = false;
        _serverErrors = err.fieldErrors;
        _error = err.fieldErrors.isEmpty ? err.message : null;
      });
    }
  }

  InputDecoration _dec(String label, String field) =>
      InputDecoration(labelText: label, errorText: _serverErrors[field]);

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final products =
        widget.productChoices.isEmpty
            ? const [Choice('motor', 'Motor Insurance')]
            : widget.productChoices;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Add New Contact',
                style: TextStyle(
                  color: colors.textMain,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _name,
                decoration: _dec('Client name *', 'client_name'),
                textCapitalization: TextCapitalization.words,
                validator:
                    (v) =>
                        (v ?? '').trim().isEmpty
                            ? 'Client name is required.'
                            : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phone,
                decoration: _dec('Phone *', 'phone'),
                keyboardType: TextInputType.phone,
                validator:
                    (v) =>
                        (v ?? '').trim().isEmpty ? 'Phone is required.' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _email,
                decoration: _dec('Email', 'email'),
                keyboardType: TextInputType.emailAddress,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value:
                    products.any((p) => p.value == _product)
                        ? _product
                        : products.first.value,
                decoration: _dec('Product', 'product_type'),
                items: [
                  for (final p in products)
                    DropdownMenuItem(value: p.value, child: Text(p.label)),
                ],
                onChanged: (v) => setState(() => _product = v ?? _product),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _vehicle,
                      decoration: _dec('Vehicle reg.', 'vehicle_reg'),
                      textCapitalization: TextCapitalization.characters,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _policy,
                      decoration: _dec('Policy no.', 'policy_ref'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _premium,
                      decoration: _dec('Premium (₹)', 'premium'),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: InkWell(
                      onTap: _pickExpiry,
                      child: InputDecorator(
                        decoration: _dec('Expiry date', 'expiry_date'),
                        child: Text(
                          _expiry == null ? 'Pick' : formatDay(_expiry),
                          style: TextStyle(color: colors.textMain),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _notes,
                decoration: _dec('Notes', 'notes'),
                maxLines: 3,
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: TextStyle(color: colors.danger)),
              ],
              const SizedBox(height: 18),
              CoralButton(
                label: 'Save contact',
                expand: true,
                busy: _busy,
                onPressed: _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A lead's details, its status control, contact buttons and delete.
Future<void> showLeadSheet(
  BuildContext context,
  CrmController controller,
  CrmLead lead,
) => _sheet<void>(
  context,
  (_) => _LeadSheet(controller: controller, lead: lead),
);

class _LeadSheet extends StatefulWidget {
  const _LeadSheet({required this.controller, required this.lead});

  final CrmController controller;
  final CrmLead lead;

  @override
  State<_LeadSheet> createState() => _LeadSheetState();
}

class _LeadSheetState extends State<_LeadSheet> {
  late CrmLead _lead = widget.lead;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // The list row has no activity history; the detail does.
    widget.controller.detail(_lead.id).then((full) {
      if (mounted) setState(() => _lead = full);
    }, onError: (_) {});
  }

  Future<void> _status(String status) async {
    setState(() => _busy = true);
    final ok = await runAction(
      context,
      () => widget.controller.setStatus(_lead, status),
      done: 'Status updated.',
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      final full = await widget.controller.detail(_lead.id);
      if (mounted) setState(() => _lead = full);
    }
  }

  Future<void> _delete() async {
    final yes = await showDialog<bool>(
      context: context,
      builder:
          (d) => AlertDialog(
            title: const Text('Delete lead?'),
            content: Text('Delete lead for ${_lead.clientName}?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(d, false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(d, true),
                child: const Text('Delete'),
              ),
            ],
          ),
    );
    if (yes != true || !mounted) return;
    final nav = Navigator.of(context);
    final ok = await runAction(
      context,
      () => widget.controller.delete(_lead),
      done: 'Lead deleted.',
    );
    if (ok) nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final choices = widget.controller.summary.statusChoices;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _lead.clientName,
                  style: TextStyle(
                    color: colors.textMain,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              ContactButtons(
                callLink: _lead.callLink,
                whatsappLink: _lead.whatsappLink,
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (choices.isNotEmpty)
            DropdownButtonFormField<String>(
              value:
                  choices.any((c) => c.value == _lead.status)
                      ? _lead.status
                      : null,
              decoration: const InputDecoration(labelText: 'Status'),
              items: [
                for (final c in choices)
                  DropdownMenuItem(value: c.value, child: Text(c.label)),
              ],
              onChanged:
                  _busy
                      ? null
                      : (v) {
                        if (v != null && v != _lead.status) _status(v);
                      },
            ),
          const SizedBox(height: 10),
          DetailRow(label: 'Phone', value: _lead.phone),
          DetailRow(label: 'Email', value: _lead.email),
          DetailRow(label: 'Product', value: _lead.productLabel),
          DetailRow(label: 'Vehicle reg.', value: _lead.vehicleReg),
          DetailRow(label: 'Policy no.', value: _lead.policyRef),
          DetailRow(
            label: 'Premium',
            value: _lead.premium == null ? '' : formatRupees(_lead.premium!),
          ),
          DetailRow(
            label: 'Expiry',
            value:
                _lead.expiryDate == null
                    ? ''
                    : '${formatDay(_lead.expiryDate)} · ${_lead.expiryCaption}',
          ),
          if (_lead.address.isNotEmpty)
            DetailRow(label: 'Address', value: _lead.address),
          if (_lead.notes.isNotEmpty)
            DetailRow(label: 'Notes', value: _lead.notes),
          DetailRow(
            label: 'Created',
            value:
                _lead.createdAt == null
                    ? ''
                    : '${formatDay(_lead.createdAt)} ${formatTime(_lead.createdAt!)}',
          ),
          if (_lead.activities.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              'Activity',
              style: TextStyle(
                color: colors.textMain,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            for (final a in _lead.activities)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: Icon(Icons.history, color: colors.textMuted),
                title: Text(a.description.isEmpty ? a.type : a.description),
                subtitle: Text(formatDay(a.createdAt)),
              ),
          ],
          const SizedBox(height: 18),
          OutlinedButton.icon(
            onPressed: _busy ? null : _delete,
            icon: Icon(Icons.delete_outline, color: colors.danger),
            label: Text('Delete lead', style: TextStyle(color: colors.danger)),
          ),
        ],
      ),
    );
  }
}

/// "Renewal alerts" and "Today's Follow-ups" from the CRM figures.
Future<void> showFollowUpsSheet(BuildContext context, CrmSummary summary) =>
    _sheet<void>(context, (sheetContext) {
      final colors = sheetContext.colors;
      final a = summary.alerts;
      Widget band(String label, int n, Color color) => Expanded(
        child: WorkCard(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          child: Column(
            children: [
              Text(
                '$n',
                style: TextStyle(
                  color: color,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(color: colors.textMuted, fontSize: 11.5),
              ),
            ],
          ),
        ),
      );
      return ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
        children: [
          Text(
            'Renewal alerts',
            style: TextStyle(
              color: colors.textMain,
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              band('Within 7 days', a['critical'] ?? 0, colors.danger),
              const SizedBox(width: 8),
              band('8–30 days', a['high'] ?? 0, const Color(0xFFF97316)),
              const SizedBox(width: 8),
              band('31–60 days', a['medium'] ?? 0, const Color(0xFFF59E0B)),
            ],
          ),
          const SizedBox(height: 20),
          Text(
            "Today's Follow-ups",
            style: TextStyle(
              color: colors.textMain,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          if (summary.followUps.isEmpty)
            Text(
              'Nothing to follow up today.',
              style: TextStyle(color: colors.textMuted),
            )
          else
            for (final lead in summary.followUps)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: LeadCard(lead: lead),
              ),
        ],
      );
    });
