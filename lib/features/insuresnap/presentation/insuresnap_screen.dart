import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/data/paged.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/work_ui.dart';
import '../data/insuresnap_repository.dart';
import '../domain/inspection.dart';
import 'inspection_detail_screen.dart';
import 'insuresnap_controller.dart';

/// The web's InsureSnap page (`insuresnap/`) on a phone: the gradient hero,
/// four figures, the folding "New inspection" form, a status filter and the
/// inspection list.
class InsuresnapScreen extends StatelessWidget {
  const InsuresnapScreen({super.key, this.asTab = false});

  final bool asTab;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create:
          (c) => InsuresnapController(c.read<InsuresnapRepository>())..load(),
      child: _InsuresnapView(asTab: asTab),
    );
  }
}

class _InsuresnapView extends StatelessWidget {
  const _InsuresnapView({required this.asTab});

  final bool asTab;

  @override
  Widget build(BuildContext context) {
    final c = context.watch<InsuresnapController>();
    final k = c.kpis;

    return WorkScaffold(
      asTab: asTab,
      title: 'InsureSnap',
      onRefresh: () => c.load(silent: true),
      onEndReached: c.loadMore,
      children: [
        const _Hero(),
        const SizedBox(height: 14),
        KpiGrid(
          tiles: [
            KpiTile(label: 'Total', value: '${k['total'] ?? 0}'),
            KpiTile(label: 'Review', value: '${k['pending_review'] ?? 0}'),
            KpiTile(label: 'Received', value: '${k['photos_received'] ?? 0}'),
            KpiTile(label: 'Approved', value: '${k['approved'] ?? 0}'),
          ],
        ),
        const SizedBox(height: 14),
        if (c.canCreate) ...[
          _NewInspectionCard(controller: c),
          const SizedBox(height: 14),
        ],
        FilterPills(
          choices: c.statusChoices,
          selected: c.status,
          allLabel: 'All statuses',
          onSelected: c.filterStatus,
        ),
        const SizedBox(height: 14),
        if (c.phase == LoadPhase.ready && c.items.isEmpty)
          const EmptyStateCard(
            icon: Icons.photo_camera_outlined,
            tint: Color(0xFFF1EDFB),
            title: 'No inspections here',
            message: 'New customer upload requests will appear here.',
          )
        else
          for (final i in c.items)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: InspectionCard(
                inspection: i,
                onTap: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder:
                          (_) => InspectionDetailScreen(
                            repository: c.repo,
                            id: i.id,
                            title: i.registrationNumber,
                          ),
                    ),
                  );
                  c.load(silent: true);
                },
              ),
            ),
        ListStatus(controller: c, onRetry: c.load),
      ],
    );
  }
}

/// INSURESNAP eyebrow, "Vehicle inspections", on a pink-to-lavender card
/// with the gradient camera tile.
class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.border),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors:
              dark
                  ? [const Color(0x26FF7567), const Color(0x264F7BEA)]
                  : [const Color(0xFFFCE9EC), const Color(0xFFEEF1FB)],
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFF0736A), Color(0xFF4F7BEA)],
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x334F7BEA),
                  offset: Offset(0, 6),
                  blurRadius: 14,
                ),
              ],
            ),
            child: const Icon(
              Icons.photo_camera_outlined,
              color: Colors.white,
              size: 22,
            ),
          ),
          const SizedBox(width: 14),
          const Expanded(
            child: PageHeading(
              eyebrow: 'InsureSnap',
              title: 'Vehicle inspections',
              subtitle: 'Send links, watch uploads, review photos.',
            ),
          ),
        ],
      ),
    );
  }
}

/// "+ New inspection", folded until tapped.
class _NewInspectionCard extends StatefulWidget {
  const _NewInspectionCard({required this.controller});

  final InsuresnapController controller;

  @override
  State<_NewInspectionCard> createState() => _NewInspectionCardState();
}

class _NewInspectionCardState extends State<_NewInspectionCard> {
  bool _open = false;
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _mobile = TextEditingController();
  final _reg = TextEditingController();
  final _email = TextEditingController();
  String? _type;
  bool _busy = false;
  Map<String, String> _fieldErrors = const {};
  String? _error;

  @override
  void dispose() {
    for (final t in [_name, _mobile, _reg, _email]) {
      t.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _fieldErrors = const {};
      _error = null;
    });
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final created = await widget.controller.create(
        customerName: _name.text.trim(),
        customerMobile: _mobile.text.trim(),
        registrationNumber: _reg.text.trim().toUpperCase(),
        customerEmail: _email.text.trim(),
        vehicleType: _type!,
      );
      if (!mounted) return;
      for (final t in [_name, _mobile, _reg, _email]) {
        t.clear();
      }
      setState(() {
        _busy = false;
        _open = false;
        _type = null;
      });
      showNote(
        context,
        'Inspection created for ${created.registrationNumber}.',
      );
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder:
              (_) => InspectionDetailScreen(
                repository: widget.controller.repo,
                id: created.id,
                title: created.registrationNumber,
              ),
        ),
      );
    } on ApiException catch (e) {
      setState(() {
        _busy = false;
        _fieldErrors = e.fieldErrors;
        _error = e.fieldErrors.isEmpty ? e.message : null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final c = widget.controller;
    String? required(String? v, String what) =>
        (v ?? '').trim().isEmpty ? '$what is required.' : null;
    return WorkCard(
      radius: 20,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 14, 18),
              child: Row(
                children: [
                  Icon(Icons.add, color: colors.textMain, size: 22),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'New inspection',
                      style: TextStyle(
                        color: colors.textMain,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Icon(
                    _open ? Icons.expand_less : Icons.expand_more,
                    color: colors.textMain,
                  ),
                ],
              ),
            ),
          ),
          if (_open)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (c.linkCreationClosed)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          c.cutoffMessage,
                          style: TextStyle(color: colors.danger),
                        ),
                      ),
                    TextFormField(
                      controller: _name,
                      decoration: InputDecoration(
                        labelText: 'Customer name *',
                        errorText: _fieldErrors['customer_name'],
                      ),
                      textCapitalization: TextCapitalization.words,
                      validator: (v) => required(v, 'Customer name'),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _mobile,
                      decoration: InputDecoration(
                        labelText: 'Mobile *',
                        errorText: _fieldErrors['customer_mobile'],
                      ),
                      keyboardType: TextInputType.phone,
                      validator: (v) => required(v, 'Mobile'),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _reg,
                      decoration: InputDecoration(
                        labelText: 'Vehicle number *',
                        hintText: 'KL07AB1234',
                        errorText: _fieldErrors['registration_number'],
                      ),
                      textCapitalization: TextCapitalization.characters,
                      validator: (v) => required(v, 'Vehicle number'),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _email,
                      decoration: InputDecoration(
                        labelText: 'Customer email (for the report)',
                        errorText: _fieldErrors['customer_email'],
                      ),
                      keyboardType: TextInputType.emailAddress,
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: _type,
                      decoration: InputDecoration(
                        labelText: 'Vehicle type *',
                        errorText: _fieldErrors['vehicle_type'],
                      ),
                      items: [
                        for (final t in c.vehicleTypes)
                          DropdownMenuItem(
                            value: t.value,
                            child: Text(t.label),
                          ),
                      ],
                      onChanged: (v) => setState(() => _type = v),
                      validator:
                          (v) => v == null ? 'Choose the vehicle type.' : null,
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(_error!, style: TextStyle(color: colors.danger)),
                    ],
                    const SizedBox(height: 16),
                    CoralButton(
                      label: 'Create inspection',
                      expand: true,
                      busy: _busy,
                      onPressed: c.linkCreationClosed ? null : _submit,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class InspectionCard extends StatelessWidget {
  const InspectionCard({super.key, required this.inspection, this.onTap});

  final Inspection inspection;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final i = inspection;
    return WorkCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: inspectionStatusColor(i.status).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              Icons.directions_car_outlined,
              color: inspectionStatusColor(i.status),
              size: 21,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  i.registrationNumber,
                  style: TextStyle(
                    color: colors.textMain,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.3,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${i.customerName} · ${formatDay(i.createdAt)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: colors.textMuted, fontSize: 12.5),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              StatusPill(
                label: i.statusLabel,
                color: inspectionStatusColor(i.status),
              ),
              const SizedBox(height: 5),
              Text(
                '${i.photoCount} photos',
                style: TextStyle(color: colors.textMuted, fontSize: 11.5),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
