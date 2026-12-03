import 'package:flutter/material.dart';

import '../../../core/data/paged.dart';
import '../../../core/format/money.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/work_ui.dart';
import '../domain/quote.dart';
import 'quotes_controller.dart';

/// One quote: who it is for, the premium, its status (changeable on your own
/// quotes) and the figures the web detail page shows.
class QuoteDetailScreen extends StatefulWidget {
  const QuoteDetailScreen({
    super.key,
    required this.controller,
    required this.row,
  });

  final QuotesController controller;
  final QuoteRow row;

  @override
  State<QuoteDetailScreen> createState() => _QuoteDetailScreenState();
}

class _QuoteDetailScreenState extends State<QuoteDetailScreen> {
  QuoteDetail? _detail;
  String? _error;
  late String _status = widget.row.status;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final d = await widget.controller.detail(widget.row);
      if (mounted) {
        setState(() {
          _detail = d;
          _status = d.status;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _setStatus(String s) async {
    setState(() => _busy = true);
    final ok = await runAction(
      context,
      () => widget.controller.setStatus(widget.row, s),
      done: 'Marked as ${quoteStatusLabel(s)}.',
    );
    if (mounted) {
      setState(() {
        _busy = false;
        if (ok) _status = s;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final d = _detail;
    final row = widget.row;
    final premium = d?.totalPremium ?? row.premium;

    return Scaffold(
      backgroundColor: colors.bgMain,
      appBar: AppBar(title: Text(row.product.isEmpty ? 'Quote' : row.product)),
      body: RefreshIndicator(
        color: coral,
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
          children: [
            WorkCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          row.name.isEmpty ? 'Unnamed customer' : row.name,
                          style: TextStyle(
                            color: colors.textMain,
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      StatusPill(
                        label: quoteStatusLabel(_status),
                        color: quoteStatusColor(_status),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    [
                      if (row.mobile.isNotEmpty) row.mobile,
                      formatDay(row.createdAt),
                    ].join(' · '),
                    style: TextStyle(color: colors.textMuted, fontSize: 13),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Total premium',
                    style: TextStyle(color: colors.textMuted, fontSize: 12.5),
                  ),
                  Text(
                    premium == null ? '—' : formatRupees(premium),
                    style: TextStyle(
                      color: colors.textMain,
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (d?.canEdit ?? false) ...[
              Text(
                'Status',
                style: TextStyle(
                  color: colors.textMain,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              FilterPills(
                choices: widget.controller.summary.statusChoices,
                selected: _status,
                allLabel: null,
                onSelected: (s) {
                  if (!_busy && s != _status) _setStatus(s);
                },
              ),
              const SizedBox(height: 12),
            ],
            if (d != null && d.publicUrl.isNotEmpty) ...[
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => openLink(context, d.publicUrl),
                      icon: const Icon(Icons.open_in_new, size: 18),
                      label: const Text('Customer page'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: CoralButton(
                      label: 'Share',
                      icon: Icons.share_outlined,
                      onPressed:
                          () => openLink(
                            context,
                            'https://wa.me/'
                            '${row.mobile.length == 10 ? '91${row.mobile}' : row.mobile}'
                            '?text=${Uri.encodeComponent('Your insurance quote: ${d.publicUrl}')}',
                          ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],
            if (_error != null)
              EmptyStateCard(
                icon: Icons.cloud_off_outlined,
                title: 'Could not load the quote',
                message: _error!,
                action: CoralButton(label: 'Try again', onPressed: _load),
              )
            else if (d == null)
              const Padding(
                padding: EdgeInsets.all(40),
                child: Center(child: CircularProgressIndicator(color: coral)),
              )
            else
              for (final (title, rows) in d.sections)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: WorkCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            color: colors.textMain,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        for (final (label, value) in rows)
                          DetailRow(label: label, value: value),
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
