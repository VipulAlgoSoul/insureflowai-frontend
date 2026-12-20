import 'package:flutter/material.dart';

import '../../../core/data/paged.dart';
import '../../../core/format/money.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/work_ui.dart';
import '../data/crm_store.dart';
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
      // useSafeArea keeps the sheet below the status bar only; this keeps
      // its last button above the phone's navigation bar.
      builder: (c) => SafeArea(top: false, child: builder(c)),
    );

/// The web "Add New Contact" form, or its edit form when [lead] is given.
/// Client name and phone are required. Returns the saved contact.
Future<CrmLead?> showLeadFormSheet(
  BuildContext context, {
  CrmLead? lead,
  required Future<CrmLead?> Function(CrmLeadFields) onSubmit,
}) => _sheet<CrmLead>(
  context,
  (_) => _LeadForm(lead: lead, onSubmit: onSubmit),
);

class _LeadForm extends StatefulWidget {
  const _LeadForm({required this.lead, required this.onSubmit});

  final CrmLead? lead;
  final Future<CrmLead?> Function(CrmLeadFields) onSubmit;

  @override
  State<_LeadForm> createState() => _LeadFormState();
}

class _LeadFormState extends State<_LeadForm> {
  final _form = GlobalKey<FormState>();
  late final CrmLead? _old = widget.lead;
  late final _name = TextEditingController(text: _old?.clientName);
  late final _phone = TextEditingController(text: _old?.phone);
  late final _email = TextEditingController(text: _old?.email);
  late final _address = TextEditingController(text: _old?.address);
  late final _vehicle = TextEditingController(text: _old?.vehicleReg);
  late final _policy = TextEditingController(text: _old?.policyRef);
  late final _premium = TextEditingController(
    text: _old?.premium == null ? '' : _plain(_old!.premium!),
  );
  late final _notes = TextEditingController(text: _old?.notes);
  late String _product = _old?.productType ?? 'motor';
  late DateTime? _expiry = _old?.expiryDate;
  bool _busy = false;
  Map<String, String> _errors = const {};
  String? _error;

  static String _plain(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

  @override
  void dispose() {
    for (final c in [
      _name,
      _phone,
      _email,
      _address,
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
    if (picked != null) setState(() => _expiry = crmDay(picked));
  }

  Future<void> _submit() async {
    setState(() {
      _errors = const {};
      _error = null;
    });
    if (!_form.currentState!.validate()) return;
    final premiumText = _premium.text.trim().replaceAll(RegExp(r'[₹,\s]'), '');
    final premium = premiumText.isEmpty ? null : double.tryParse(premiumText);
    if (premiumText.isNotEmpty && premium == null) {
      setState(() => _errors = {'premium': 'Enter the premium as a number.'});
      return;
    }
    setState(() => _busy = true);
    try {
      final lead = await widget.onSubmit(
        CrmLeadFields(
          clientName: _name.text,
          phone: _phone.text,
          email: _email.text,
          address: _address.text,
          productType: _product,
          vehicleReg: _vehicle.text,
          policyRef: _policy.text,
          premium: premium,
          expiryDate: _expiry,
          notes: _notes.text,
        ),
      );
      if (!mounted) return;
      if (lead == null) {
        setState(() {
          _busy = false;
          _error = 'This contact is no longer on this phone.';
        });
        return;
      }
      Navigator.of(context).pop(lead);
    } on CrmFormRejected catch (e) {
      setState(() {
        _busy = false;
        _errors = e.fieldErrors;
      });
    } catch (e) {
      setState(() {
        _busy = false;
        _error = e is ApiException ? e.message : 'The contact was not saved.';
      });
    }
  }

  InputDecoration _dec(String label, String field) =>
      InputDecoration(labelText: label, errorText: _errors[field]);

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    const products = crmProductChoices;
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
                _old == null ? 'Add New Contact' : 'Edit Contact',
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
                        decoration: _dec('Expiry date', 'expiry_date').copyWith(
                          suffixIcon:
                              _expiry == null
                                  ? null
                                  : IconButton(
                                    tooltip: 'Clear expiry date',
                                    icon: const Icon(Icons.close, size: 18),
                                    onPressed:
                                        () => setState(() => _expiry = null),
                                  ),
                        ),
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
                controller: _address,
                decoration: _dec('Address', 'address'),
                maxLines: 2,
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
                label: _old == null ? 'Save contact' : 'Save changes',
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
    // The list row has no history; the stored contact does.
    _refresh();
  }

  Future<void> _refresh() async {
    try {
      final full = await widget.controller.detail(_lead.id);
      if (mounted && full != null) setState(() => _lead = full);
    } catch (_) {
      // The row from the list stays on screen.
    }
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
    if (ok) await _refresh();
  }

  Future<void> _edit() async {
    final saved = await showLeadFormSheet(
      context,
      lead: _lead,
      onSubmit: (f) => widget.controller.edit(_lead, f),
    );
    if (saved != null && mounted) {
      setState(() => _lead = saved);
      showNote(context, 'Contact updated.');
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
              'History',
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
                subtitle: Text(
                  a.createdAt == null
                      ? ''
                      : '${formatDay(a.createdAt)} ${formatTime(a.createdAt!)}',
                ),
              ),
          ],
          const SizedBox(height: 18),
          OutlinedButton.icon(
            onPressed: _busy ? null : _edit,
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Edit details'),
          ),
          const SizedBox(height: 10),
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
