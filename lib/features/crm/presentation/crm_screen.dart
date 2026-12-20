import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/data/paged.dart';
import '../../../core/format/money.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/work_ui.dart';
import '../../auth/presentation/auth_controller.dart';
import '../data/crm_book.dart';
import '../domain/crm_lead.dart';
import 'crm_controller.dart';
import 'crm_lead_sheets.dart';

/// The web's CRM page (`quotes/crm/`) on a phone: heading with "Add New
/// Contact", four figure tiles, the renewals strip, then the contact ledger.
/// Every contact is kept on this phone only, encrypted, like the renewal
/// register: the server keeps no CRM.
class CrmScreen extends StatelessWidget {
  const CrmScreen({super.key, this.asTab = false, this.clock = DateTime.now});

  final bool asTab;

  /// "Today" for the renewal figures; fixed in tests.
  final DateTime Function() clock;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthController>().user;
    if (user == null) return const SizedBox.shrink();
    return ChangeNotifierProvider(
      key: ValueKey(user.id),
      create:
          (c) => CrmController(
            openStore: () => c.read<CrmBook>().storeFor(user.id),
            clock: clock,
          )..load(),
      child: _CrmView(asTab: asTab),
    );
  }
}

class _CrmView extends StatelessWidget {
  const _CrmView({required this.asTab});

  final bool asTab;

  Future<void> _add(BuildContext context) async {
    final c = context.read<CrmController>();
    final created = await showLeadFormSheet(context, onSubmit: c.add);
    if (created != null && context.mounted) {
      showNote(context, 'Lead "${created.clientName}" added.');
    }
  }

  Future<void> _confirmDeleteAll(BuildContext context, CrmController c) async {
    final yes = await showDialog<bool>(
      context: context,
      builder:
          (d) => AlertDialog(
            title: const Text('Delete all contacts?'),
            content: const Text(
              'Every contact, status and note in your CRM is removed from '
              'this phone. This cannot be undone.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(d, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(d, true),
                child: const Text('Delete'),
              ),
            ],
          ),
    );
    if (yes != true || !context.mounted) return;
    await c.deleteAll();
    if (context.mounted) showNote(context, 'CRM deleted from this phone.');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<CrmController>();
    final k = c.summary.kpis;
    final colors = context.colors;

    return WorkScaffold(
      asTab: asTab,
      title: 'CRM',
      onRefresh: () => c.load(silent: true),
      onEndReached: c.loadMore,
      children: [
        PageHeading(
          title: 'CRM',
          subtitle: 'Keep your leads close. Make the next conversation count.',
          trailing: CoralButton(
            label: 'Add New\nContact',
            icon: Icons.add,
            onPressed: () => _add(context),
          ),
        ),
        const SizedBox(height: 18),
        KpiGrid(
          tiles: [
            KpiTile(
              label: 'Total Contacts',
              value: '${k['total'] ?? 0}',
              icon: Icons.people_outline,
            ),
            KpiTile(
              label: 'New Contacts',
              value: '${k['new'] ?? 0}',
              icon: Icons.calendar_today_outlined,
              tint: const Color(0xFFFEF3E2),
            ),
            KpiTile(
              label: 'Contacted',
              value: '${k['contacted'] ?? 0}',
              icon: Icons.north_east,
            ),
            KpiTile(
              label: 'Quotes Sent',
              value: '${k['quote_sent'] ?? 0}',
              icon: Icons.send_outlined,
              tint: const Color(0xFFEAF2FE),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _RenewalStrip(
          count: c.summary.dueThisWeek,
          onTap: () => showFollowUpsSheet(context, c.summary),
        ),
        const SizedBox(height: 22),
        SectionHeader(title: 'Contact ledger', trailing: '${c.count} shown'),
        const SizedBox(height: 12),
        SearchBox(
          hint: 'Search name, phone, email, policy or vehicle',
          initial: c.query,
          onSearch: c.search,
        ),
        const SizedBox(height: 10),
        FilterPills(
          choices: c.summary.statusChoices,
          selected: c.status,
          allLabel: 'All statuses',
          onSelected: c.filterStatus,
        ),
        const SizedBox(height: 14),
        if (c.phase == LoadPhase.ready && c.items.isEmpty)
          EmptyStateCard(
            icon: Icons.search,
            title:
                c.query.isNotEmpty || c.status.isNotEmpty
                    ? 'No matching leads'
                    : 'Your CRM starts here',
            message:
                c.query.isNotEmpty || c.status.isNotEmpty
                    ? 'Try another search or clear your filters.'
                    : 'Add a contact to keep their policy details and renewal '
                        'dates together.',
            action:
                c.query.isEmpty && c.status.isEmpty
                    ? CoralButton(
                      label: 'Add New Contact',
                      icon: Icons.add,
                      onPressed: () => _add(context),
                    )
                    : null,
          )
        else
          for (final lead in c.items)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: LeadCard(
                lead: lead,
                onTap: () => showLeadSheet(context, c, lead),
              ),
            ),
        ListStatus(controller: c, onRetry: c.load),
        if (c.phase == LoadPhase.ready) ...[
          const SizedBox(height: 6),
          if (c.items.isNotEmpty)
            Text(
              'Showing ${c.items.length} of ${k['total'] ?? c.count} total leads',
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.textMuted, fontSize: 12),
            ),
          const SizedBox(height: 6),
          Text(
            'Your CRM is stored only on this phone, encrypted. It is not '
            'backed up: deleting the app deletes it.',
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.textMuted, fontSize: 12),
          ),
          if ((k['total'] ?? 0) > 0)
            Center(
              child: TextButton(
                onPressed: () => _confirmDeleteAll(context, c),
                child: Text(
                  'Delete all contacts from this phone',
                  style: TextStyle(color: colors.textSecondary, fontSize: 12.5),
                ),
              ),
            ),
        ],
      ],
    );
  }
}

/// "● N renewals within 7 days · Review alerts ↓" on a pink strip.
class _RenewalStrip extends StatelessWidget {
  const _RenewalStrip({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: dark ? coral.withValues(alpha: 0.12) : const Color(0xFFFCE9E7),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: coral.withValues(alpha: 0.25)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: colors.textMain,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '$count renewals',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const TextSpan(text: ' within 7 days'),
                    ],
                  ),
                  style: TextStyle(color: colors.textMain, fontSize: 13.5),
                ),
              ),
              Text(
                'Review alerts ↓',
                style: TextStyle(color: colors.textSecondary, fontSize: 12.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One row of the ledger (`.lead-row`): avatar and contact, policy and
/// premium, expiry with its countdown, status and the call/WhatsApp buttons.
class LeadCard extends StatelessWidget {
  const LeadCard({super.key, required this.lead, this.onTap});

  final CrmLead lead;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final policy =
        lead.vehicleReg.isNotEmpty ? lead.vehicleReg : lead.policyRef;
    return WorkCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: coral.withValues(alpha: 0.14),
                child: Text(
                  lead.initials,
                  style: const TextStyle(
                    color: coral,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      lead.clientName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.textMain,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      lead.phone,
                      style: TextStyle(color: colors.textMuted, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              StatusPill(
                label: lead.statusLabel,
                color: crmStatusColor(lead.status),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      lead.productLabel,
                      style: TextStyle(color: colors.textMuted, fontSize: 11.5),
                    ),
                    if (policy.isNotEmpty)
                      Text(
                        policy,
                        style: TextStyle(
                          color: colors.textMain,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    const SizedBox(height: 2),
                    Text(
                      lead.premium == null ? '—' : formatRupees(lead.premium!),
                      style: TextStyle(
                        color: colors.textMain,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    lead.expiryDate == null
                        ? 'No expiry date'
                        : formatDay(lead.expiryDate),
                    style: TextStyle(color: colors.textMain, fontSize: 12.5),
                  ),
                  if (lead.expiryDate != null)
                    Text(
                      lead.expiryCaption,
                      style: TextStyle(
                        color:
                            lead.expiryNeedsAttention
                                ? colors.danger
                                : colors.textMuted,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  const SizedBox(height: 8),
                  ContactButtons(
                    callLink: lead.callLink,
                    whatsappLink: lead.whatsappLink,
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}
