import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/data/paged.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/work_ui.dart';
import '../../auth/presentation/auth_controller.dart';
import '../data/renewal_register.dart';
import '../data/xlsx_reader.dart';
import '../domain/register_parser.dart';
import '../domain/renewal.dart';
import 'renewals_controller.dart';

/// A register file chosen by the agent.
typedef PickedRegister = ({String name, Uint8List bytes});

/// The largest register file accepted: a month's report is far smaller.
const int maxRegisterFileBytes = 10 * 1024 * 1024;

/// Opens the system file picker for an .xlsx; null when cancelled.
Future<PickedRegister?> pickRegisterFile() async {
  final result = await FilePicker.pickFiles(
    type: FileType.custom,
    allowedExtensions: const ['xlsx'],
    withData: true,
  );
  final file = result?.files.singleOrNull;
  final bytes = file?.bytes;
  if (file == null || bytes == null) return null;
  return (name: file.name, bytes: bytes);
}

/// The agent's Renewal Register, kept on this phone only: the privacy line,
/// Import Excel, the Total tracked card, month tabs with Expired, then the
/// register with search and a status filter.
class RenewalsScreen extends StatelessWidget {
  const RenewalsScreen({
    super.key,
    this.asTab = false,
    this.pickFile = pickRegisterFile,
    this.clock = DateTime.now,
  });

  final bool asTab;
  final Future<PickedRegister?> Function() pickFile;

  /// "Today" for expiry countdowns and the month tabs; fixed in tests.
  final DateTime Function() clock;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthController>().user;
    if (user == null || !user.role.isAgent) {
      return WorkScaffold(
        asTab: asTab,
        title: 'Renewal Register',
        onRefresh: () async {},
        children: const [
          PageHeading(title: 'Renewal Register'),
          SizedBox(height: 12),
          EmptyStateCard(
            icon: Icons.description_outlined,
            tint: Color(0xFFEEF4FD),
            title: 'For agents',
            message:
                'Renewals in the app are for agents, from their own New India expiry report.',
          ),
        ],
      );
    }
    return ChangeNotifierProvider(
      key: ValueKey(user.id),
      create:
          (c) => RenewalsController(
            openStore: () => c.read<RenewalRegister>().storeFor(user.id),
            agentCode: user.agentCode ?? '',
            clock: clock,
          )..load(),
      child: _RenewalsView(asTab: asTab, pickFile: pickFile),
    );
  }
}

class _RenewalsView extends StatelessWidget {
  const _RenewalsView({required this.asTab, required this.pickFile});

  final bool asTab;
  final Future<PickedRegister?> Function() pickFile;

  Future<void> _import(BuildContext context, RenewalsController c) async {
    final PickedRegister? file;
    try {
      file = await pickFile();
    } catch (_) {
      if (context.mounted) {
        showNote(context, 'Files could not be opened on this phone.', error: true);
      }
      return;
    }
    if (file == null || !context.mounted) return;
    if (file.bytes.length > maxRegisterFileBytes) {
      showNote(context, 'That file is over 10 MB. Choose the monthly expiry report.', error: true);
      return;
    }
    try {
      final s = await c.importRegister(file.name, file.bytes);
      if (!context.mounted) return;
      final changes = [
        if (s.added > 0) '${s.added} new',
        if (s.updated > 0) '${s.updated} updated',
        if (s.removed > 0) '${s.removed} removed',
      ];
      showNote(
        context,
        '${monthLabel(s.month)} register imported: ${s.total} '
        '${s.total == 1 ? 'policy' : 'policies'}'
        '${changes.isEmpty ? '' : ' (${changes.join(', ')})'}.',
      );
    } on RegisterRejected catch (e) {
      if (context.mounted) showNote(context, e.message, error: true);
    } on XlsxReadError catch (e) {
      if (context.mounted) showNote(context, e.message, error: true);
    } on RegisterUnavailable catch (e) {
      if (context.mounted) showNote(context, e.message, error: true);
    } catch (_) {
      if (context.mounted) {
        showNote(context, 'That file could not be imported. Nothing was changed.', error: true);
      }
    }
  }

  Future<void> _confirmDelete(BuildContext context, RenewalsController c) async {
    final yes = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Delete register?'),
            content: const Text(
              'Every imported register, status and note is removed from this phone. '
              'You can import the reports again.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Delete'),
              ),
            ],
          ),
    );
    if (yes != true || !context.mounted) return;
    await c.deleteAll();
    if (context.mounted) showNote(context, 'Register deleted from this phone.');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<RenewalsController>();
    final colors = context.colors;
    final k = c.kpis;
    final today = c.today;

    return WorkScaffold(
      asTab: asTab,
      title: 'Renewal Register',
      onRefresh: () => c.load(silent: true),
      children: [
        const PageHeading(title: 'Renewal Register'),
        const SizedBox(height: 12),
        _PrivacyLine(source: c.sourceLabel),
        const SizedBox(height: 10),
        CoralButton(
          label: c.importing ? 'Importing…' : 'Import Excel register',
          icon: Icons.upload_file_outlined,
          expand: true,
          busy: c.importing,
          onPressed: c.importing ? null : () => _import(context, c),
        ),
        const SizedBox(height: 12),
        SummaryCard(
          icon: Icons.description_outlined,
          iconColor: colors.textMain,
          label: 'Total tracked',
          caption:
              c.months.isEmpty
                  ? null
                  : '${c.months.first.label} register · includes expired',
          value: '${k['total'] ?? 0}',
          cells: [
            ('Critical', '${k['critical'] ?? 0}'),
            ('Nearing expiry', '${k['nearing'] ?? 0}'),
            ('Contacted', '${k['sent'] ?? 0}'),
          ],
        ),
        const SizedBox(height: 12),
        _MonthTabs(controller: c),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: Text(
                'Your policy register',
                style: TextStyle(
                  color: colors.textMain,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Text(
              '${c.count} results',
              style: TextStyle(color: colors.textSecondary, fontSize: 13),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SearchBox(
          hint: 'Search client, policy or mobile…',
          initial: c.query,
          onSearch: c.search,
        ),
        const SizedBox(height: 10),
        FilterPills(
          choices: c.statusChoices,
          selected: c.status,
          allLabel: 'All statuses',
          onSelected: c.filterStatus,
        ),
        const SizedBox(height: 14),
        if (c.phase == LoadPhase.ready && c.items.isEmpty)
          EmptyStateCard(
            icon: Icons.description_outlined,
            tint: const Color(0xFFEEF4FD),
            title: 'No renewals to show',
            message: c.emptyMessage,
          )
        else
          for (final r in c.items)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: RenewalCard(
                renewal: r,
                today: today,
                onTap: () => _showRenewal(context, c, r),
                onWhatsApp: () => c.markContacted(r),
              ),
            ),
        ListStatus(controller: c, onRetry: c.load),
        if (c.phase == LoadPhase.ready) ...[
          const SizedBox(height: 6),
          Text(
            'Stored only on this phone, encrypted. Import the month\'s New India '
            'Policy Expiry Register Report (.xlsx); importing it again keeps your '
            'statuses and notes.',
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.textMuted, fontSize: 12),
          ),
          if (c.registers.isNotEmpty)
            Center(
              child: TextButton(
                onPressed: () => _confirmDelete(context, c),
                child: Text(
                  'Delete register from this phone',
                  style: TextStyle(color: colors.textSecondary, fontSize: 12.5),
                ),
              ),
            ),
        ],
      ],
    );
  }

  Future<void> _showRenewal(
    BuildContext context,
    RenewalsController c,
    RenewalRow r,
  ) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: context.colors.bgCard,
    builder: (_) => _RenewalSheet(controller: c, renewal: r),
  );
}

/// "🔒 On this phone only | Imported 11 Dec · 24 policies".
class _PrivacyLine extends StatelessWidget {
  const _PrivacyLine({required this.source});

  final String source;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color: colors.bgCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        children: [
          Icon(Icons.lock_outline, size: 17, color: colors.textMain),
          const SizedBox(width: 8),
          Text(
            'On this phone only',
            style: TextStyle(color: colors.textMain, fontSize: 13.5),
          ),
          Container(
            width: 1,
            height: 18,
            margin: const EdgeInsets.symmetric(horizontal: 10),
            color: colors.border,
          ),
          Expanded(
            child: Text(
              source.isEmpty ? 'No register imported' : source,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: colors.textSecondary, fontSize: 13.5),
            ),
          ),
        ],
      ),
    );
  }
}

/// Dec '26 · Jan '27 · Feb '27 · Expired: the active tab on a coral tint
/// with a coral underline.
class _MonthTabs extends StatelessWidget {
  const _MonthTabs({required this.controller});

  final RenewalsController controller;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final c = controller;
    final tabs = [
      for (final m in c.months)
        (m.label, !c.expired && m.value == c.month, () => c.pickMonth(m.value)),
      ('Expired', c.expired, c.pickExpired),
    ];
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.bgCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        children: [
          for (final (label, on, tap) in tabs)
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: on ? null : tap,
                child: Container(
                  height: 42,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: on ? coral.withValues(alpha: 0.14) : null,
                    borderRadius: BorderRadius.circular(10),
                    border:
                        on
                            ? const Border(
                              bottom: BorderSide(color: coral, width: 2.5),
                            )
                            : null,
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      color: on ? colors.textMain : colors.textSecondary,
                      fontSize: 13.5,
                      fontWeight: on ? FontWeight.w800 : FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// One policy: client and policy number, expiry with its countdown in the
/// urgency colour, sum insured, status, call/WhatsApp.
class RenewalCard extends StatelessWidget {
  const RenewalCard({
    super.key,
    required this.renewal,
    required this.today,
    this.onTap,
    this.onWhatsApp,
  });

  final RenewalRow renewal;
  final DateTime today;
  final VoidCallback? onTap;
  final VoidCallback? onWhatsApp;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final r = renewal;
    final urgent = urgencyColor(r.urgency(today));
    return WorkCard(
      onTap: onTap,
      padding: EdgeInsets.zero,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 4, color: urgent),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            r.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: colors.textMain,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        StatusPill(
                          label: r.statusLabel,
                          color: renewalStatusColor(r.status),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        r.policyNumber,
                        if (r.registrationNo.isNotEmpty) r.registrationNo,
                        if (r.productName.isNotEmpty) r.productName,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: colors.textMuted, fontSize: 12.5),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                formatDay(r.expiryDate),
                                style: TextStyle(
                                  color: colors.textMain,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                r.countdown(today),
                                style: TextStyle(
                                  color: urgent,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (r.sumInsuredDisplay.isNotEmpty)
                                Text(
                                  'SI ₹${r.sumInsuredDisplay}',
                                  style: TextStyle(
                                    color: colors.textMuted,
                                    fontSize: 12,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        ContactButtons(
                          callLink: r.callLink,
                          whatsappLink: r.whatsappLink,
                          onWhatsApp: onWhatsApp,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RenewalSheet extends StatefulWidget {
  const _RenewalSheet({required this.controller, required this.renewal});

  final RenewalsController controller;
  final RenewalRow renewal;

  @override
  State<_RenewalSheet> createState() => _RenewalSheetState();
}

class _RenewalSheetState extends State<_RenewalSheet> {
  late RenewalRow _r = widget.renewal;
  late final TextEditingController _notes = TextEditingController(
    text: widget.renewal.notes,
  );

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  void _set(String s) {
    final message = widget.controller.setStatus(_r, s);
    showNote(context, message);
    setState(() => _r = _latest());
  }

  void _saveNotes() {
    final saved = widget.controller.saveNotes(_r, _notes.text);
    if (saved == null) return;
    FocusScope.of(context).unfocus();
    showNote(context, 'Notes saved.');
    setState(() => _r = saved);
  }

  Future<void> _remind() async {
    await openLink(context, _r.whatsappLink);
    final saved = widget.controller.markContacted(_r);
    if (mounted && saved != null) setState(() => _r = saved);
  }

  RenewalRow _latest() => widget.controller.items.firstWhere(
    (i) => i.id == _r.id,
    orElse: () => _r,
  );

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final today = widget.controller.today;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        28 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _r.displayName,
                  style: TextStyle(
                    color: colors.textMain,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              ContactButtons(
                callLink: _r.callLink,
                whatsappLink: _r.whatsappLink,
                onWhatsApp: () {
                  final saved = widget.controller.markContacted(_r);
                  if (mounted && saved != null) setState(() => _r = saved);
                },
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'Status',
            style: TextStyle(
              color: colors.textMain,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          FilterPills(
            choices: widget.controller.statusChoices,
            selected: _r.status,
            allLabel: null,
            onSelected: (s) {
              if (s != _r.status) _set(s);
            },
          ),
          const SizedBox(height: 12),
          DetailRow(label: 'Policy no.', value: _r.policyNumber),
          DetailRow(label: 'Product', value: _r.productName),
          DetailRow(label: 'Registration', value: _r.registrationNo),
          DetailRow(
            label: 'Expiry',
            value: '${formatDay(_r.expiryDate)} · ${_r.countdown(today)}',
          ),
          DetailRow(label: 'Mobile', value: _r.contactNumber),
          DetailRow(
            label: 'Sum insured',
            value:
                _r.sumInsuredDisplay.isEmpty ? '' : '₹${_r.sumInsuredDisplay}',
          ),
          DetailRow(
            label: 'Net premium',
            value:
                _r.netPremiumDisplay.isEmpty ? '' : '₹${_r.netPremiumDisplay}',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _notes,
            minLines: 2,
            maxLines: 5,
            maxLength: 2000,
            decoration: InputDecoration(
              labelText: 'Notes',
              suffixIcon: IconButton(
                tooltip: 'Save notes',
                icon: const Icon(Icons.check),
                onPressed: _saveNotes,
              ),
            ),
          ),
          const SizedBox(height: 8),
          CoralButton(
            label: 'Send renewal reminder',
            icon: Icons.chat_outlined,
            expand: true,
            onPressed: _r.whatsappLink.isEmpty ? null : _remind,
          ),
        ],
      ),
    );
  }
}
