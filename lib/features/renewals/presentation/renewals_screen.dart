import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/data/paged.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/work_ui.dart';
import '../data/renewals_repository.dart';
import '../domain/renewal.dart';
import 'renewals_controller.dart';

/// The web's agent Renewal Register (`renewals/agent/`) on a phone: the
/// privacy line, the Total tracked card, month tabs with Expired, then the
/// register with search and a status filter.
class RenewalsScreen extends StatelessWidget {
  const RenewalsScreen({super.key, this.asTab = false});

  final bool asTab;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => RenewalsController(c.read<RenewalsRepository>())..load(),
      child: _RenewalsView(asTab: asTab),
    );
  }
}

class _RenewalsView extends StatelessWidget {
  const _RenewalsView({required this.asTab});

  final bool asTab;

  @override
  Widget build(BuildContext context) {
    final c = context.watch<RenewalsController>();
    final colors = context.colors;
    final k = c.kpis;

    return WorkScaffold(
      asTab: asTab,
      title: 'Renewal Register',
      onRefresh: () => c.load(silent: true),
      onEndReached: c.loadMore,
      children: [
        const PageHeading(title: 'Renewal Register'),
        const SizedBox(height: 12),
        _PrivacyLine(source: c.sourceLabel),
        const SizedBox(height: 12),
        SummaryCard(
          icon: Icons.description_outlined,
          iconColor: colors.textMain,
          label: 'Total tracked',
          caption:
              c.monthLabel.isEmpty
                  ? null
                  : '${c.monthLabel} register · includes expired',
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
            message:
                c.emptyMessage.isEmpty
                    ? 'No renewals to show for this month.'
                    : c.emptyMessage,
          )
        else
          for (final r in c.items)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: RenewalCard(
                renewal: r,
                onTap: () => _showRenewal(context, c, r),
              ),
            ),
        ListStatus(controller: c, onRetry: c.load),
        if (c.phase == LoadPhase.ready)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Registers are uploaded on the website.',
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.textMuted, fontSize: 12),
            ),
          ),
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

/// "🔒 Private to you | Provided by Branch".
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
            'Private to you',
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
              source.isEmpty ? 'No register uploaded' : source,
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
/// urgency colour, sum insured and premium, status, call/WhatsApp.
class RenewalCard extends StatelessWidget {
  const RenewalCard({super.key, required this.renewal, this.onTap});

  final RenewalRow renewal;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final r = renewal;
    final urgent = urgencyColor(r.urgency);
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
                            r.clientName,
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
                                r.countdown,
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
  bool _busy = false;

  /// As on the web page: a move into Lost asks whether to add the customer
  /// to the agent's CRM for next year. Dismissing the question cancels.
  Future<bool?> _askAddToCrm() => showDialog<bool>(
    context: context,
    builder:
        (context) => AlertDialog(
          title: const Text('Marked as Lost'),
          content: Text(
            'Add ${_r.clientName} to CRM so you can follow up next year?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('No'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Yes, add to CRM'),
            ),
          ],
        ),
  );

  Future<void> _set(String s) async {
    var addToCrm = false;
    if (s == 'lost' && _r.status != 'lost') {
      final answer = await _askAddToCrm();
      if (answer == null || !mounted) return;
      addToCrm = answer;
    }
    setState(() => _busy = true);
    StatusResult? result;
    final ok = await runAction(
      context,
      () async =>
          result = await widget.controller.setStatus(
            _r,
            s,
            addToCrm: addToCrm,
          ),
    );
    if (!mounted) return;
    final res = result;
    if (ok && res != null) {
      showNote(
        context,
        res.message.isEmpty ? 'Status updated.' : res.message,
        error: res.crmFailed,
      );
    }
    setState(() {
      _busy = false;
      if (ok) {
        _r = widget.controller.items.firstWhere(
          (i) => i.id == _r.id,
          orElse: () => _r,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _r.clientName,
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
              if (!_busy && s != _r.status) _set(s);
            },
          ),
          const SizedBox(height: 12),
          DetailRow(label: 'Policy no.', value: _r.policyNumber),
          DetailRow(label: 'Product', value: _r.productName),
          DetailRow(label: 'Registration', value: _r.registrationNo),
          DetailRow(
            label: 'Expiry',
            value: '${formatDay(_r.expiryDate)} · ${_r.countdown}',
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
          if (_r.notes.isNotEmpty) DetailRow(label: 'Notes', value: _r.notes),
          const SizedBox(height: 16),
          CoralButton(
            label: 'Send renewal reminder',
            icon: Icons.chat_outlined,
            expand: true,
            onPressed:
                _r.whatsappLink.isEmpty
                    ? null
                    : () => openLink(context, _r.whatsappLink),
          ),
        ],
      ),
    );
  }
}
