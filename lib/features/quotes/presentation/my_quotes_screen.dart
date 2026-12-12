import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/data/paged.dart';
import '../../../core/format/money.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/work_ui.dart';
import '../../calculator/presentation/calculators_hub_screen.dart';
import '../../crm/presentation/crm_screen.dart';
import '../data/quotes_repository.dart';
import '../domain/quote.dart';
import 'quote_detail_screen.dart';
import 'quotes_controller.dart';

/// The web's My Quotes page (`quotes/`) on a phone: the heading with its
/// round "+", the Total Quotations card, search and filters, the ledger and
/// the pipeline bar.
class MyQuotesScreen extends StatelessWidget {
  const MyQuotesScreen({super.key, this.asTab = false});

  final bool asTab;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => QuotesController(c.read<QuotesRepository>())..load(),
      child: _QuotesView(asTab: asTab),
    );
  }
}

class _QuotesView extends StatelessWidget {
  const _QuotesView({required this.asTab});

  final bool asTab;

  void _openCalculators(BuildContext context) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const CalculatorsHubScreen()));

  @override
  Widget build(BuildContext context) {
    final c = context.watch<QuotesController>();
    final m = c.summary.metrics;
    final colors = context.colors;

    return WorkScaffold(
      asTab: asTab,
      title: 'My Quotes',
      onRefresh: () => c.load(silent: true),
      onEndReached: c.loadMore,
      children: [
        PageHeading(
          title: 'My Quotes',
          subtitle: 'Manage your insurance quotations in one place.',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              OutlinedButton.icon(
                onPressed:
                    () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const CrmScreen(),
                      ),
                    ),
                icon: const Icon(Icons.people_outline, size: 18),
                label: const Text('CRM'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 46),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
              ),
              const SizedBox(width: 8),
              Tooltip(
                message: 'New quote',
                child: Material(
                  color: coral,
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => _openCalculators(context),
                    child: const SizedBox(
                      width: 46,
                      height: 46,
                      child: Icon(Icons.add, color: coralInk, size: 26),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SummaryCard(
          icon: Icons.request_quote_outlined,
          label: 'Total Quotations',
          value: '${m['total'] ?? 0}',
          cells: [
            ('Saved', '${m['saved'] ?? 0}'),
            ('Sent', '${m['sent'] ?? 0}'),
            ('Converted', '${m['converted'] ?? 0}'),
            ('Lost', '${m['lost'] ?? 0}'),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: SearchBox(
                hint: 'Customer, mobile, registration...',
                initial: c.query,
                onSearch: c.search,
              ),
            ),
            const SizedBox(width: 10),
            OutlinedButton.icon(
              onPressed: () => _showFilters(context, c),
              icon: Icon(
                Icons.tune,
                size: 18,
                color: c.filtered ? coral : colors.textMain,
              ),
              label: Text('Filters', style: TextStyle(color: colors.textMain)),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 48),
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: Text(
                'Quotation Ledger',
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
        if (c.phase == LoadPhase.ready && c.items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 40),
            child: Column(
              children: [
                Text(
                  'No quotes found',
                  style: TextStyle(
                    color: colors.textMain,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  c.query.isNotEmpty || c.filtered
                      ? 'Try another search or clear your filters.'
                      : 'Create a quote from the calculator to begin.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colors.textMuted, fontSize: 14),
                ),
                const SizedBox(height: 14),
                CoralButton(
                  label: 'Open Calculator',
                  onPressed: () => _openCalculators(context),
                ),
              ],
            ),
          )
        else
          for (final q in c.items)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: QuoteCard(
                quote: q,
                onTap:
                    () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder:
                            (_) => QuoteDetailScreen(controller: c, row: q),
                      ),
                    ),
              ),
            ),
        ListStatus(controller: c, onRetry: c.load),
        const SizedBox(height: 20),
        PipelineBar(
          title: 'Quotation Pipeline',
          segments: [
            for (final p in c.summary.pipeline)
              (
                label: p.label,
                count: p.count,
                pct: p.pct,
                color: hexColor(p.color),
              ),
          ],
        ),
      ],
    );
  }

  Future<void> _showFilters(BuildContext context, QuotesController c) async {
    var status = c.status;
    var product = c.product;
    final apply = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      backgroundColor: context.colors.bgCard,
      builder:
          (sheet) => StatefulBuilder(
            builder: (sheet, setSheet) {
              final colors = sheet.colors;
              Widget label(String t) => Padding(
                padding: const EdgeInsets.only(bottom: 8, top: 4),
                child: Text(
                  t,
                  style: TextStyle(
                    color: colors.textMain,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              );
              return Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    label('Status'),
                    FilterPills(
                      choices: c.summary.statusChoices,
                      selected: status,
                      onSelected: (v) => setSheet(() => status = v),
                    ),
                    const SizedBox(height: 14),
                    label('Product'),
                    FilterPills(
                      choices: c.summary.productChoices,
                      selected: product,
                      onSelected: (v) => setSheet(() => product = v),
                    ),
                    const SizedBox(height: 20),
                    CoralButton(
                      label: 'Apply',
                      expand: true,
                      onPressed: () => Navigator.pop(sheet, true),
                    ),
                  ],
                ),
              );
            },
          ),
    );
    if (apply == true) c.setFilters(status: status, product: product);
  }
}

/// A ledger row: initials, customer and product, premium, status.
class QuoteCard extends StatelessWidget {
  const QuoteCard({super.key, required this.quote, this.onTap});

  final QuoteRow quote;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final health = quote.iconKind == 'health' || quote.kind == 'product';
    return WorkCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: (health ? const Color(0xFF10B981) : coral).withValues(
                alpha: 0.12,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              health ? Icons.favorite_outline : Icons.directions_car_outlined,
              size: 21,
              color: health ? const Color(0xFF10B981) : coral,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  quote.name.isEmpty ? 'Unnamed customer' : quote.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.textMain,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${quote.product} · ${formatDay(quote.createdAt)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: colors.textMuted, fontSize: 12.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                quote.premium == null
                    ? '—'
                    : formatRupees(quote.premium!, decimals: 0),
                style: TextStyle(
                  color: colors.textMain,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 5),
              StatusPill(
                label: quote.statusLabel,
                color: quoteStatusColor(quote.status),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
