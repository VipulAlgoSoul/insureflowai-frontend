import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/format/money.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../auth/presentation/auth_controller.dart';
import '../../../quotes/data/quotes_repository.dart';
import '../../../quotes/domain/quote.dart';
import '../../../quotes/presentation/quote_detail_screen.dart';
import '../../../quotes/presentation/quotes_controller.dart';
import '../../../renewals/data/renewal_register.dart';
import '../../../renewals/domain/renewal.dart';
import '../../domain/lashwana_models.dart';
import '../lashwana_controller.dart';
import 'lashwana_brand.dart';
import 'lashwana_quote_form.dart';

/// One card under an assistant message. [onSend] puts a message in the
/// composer's place ("Save as quote"), so a card action is an ordinary turn
/// the model sees.
class LashwanaCardView extends StatelessWidget {
  const LashwanaCardView({
    super.key,
    required this.card,
    required this.onSend,
    this.onSubmitForm,
  });

  final LashwanaCard card;
  final ValueChanged<String> onSend;

  /// Sends a filled quote form; null where forms cannot be sent.
  final FormSubmit? onSubmitForm;

  @override
  Widget build(BuildContext context) => switch (card) {
    DocumentCard c => _DocumentCardView(c),
    PremiumCard c => _PremiumCardView(c, onSend: onSend),
    QuoteSavedCard c => _QuoteSavedView(c),
    QuoteFormCard c => LashwanaQuoteForm(
      key: ObjectKey(c),
      card: c,
      onSubmit: onSubmitForm,
      onChat: onSend,
    ),
  };
}

class _Shell extends StatelessWidget {
  const _Shell({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: LashwanaBrand.bubble(context),
      border: Border.all(color: context.colors.border),
      borderRadius: const BorderRadius.only(
        topLeft: Radius.circular(4),
        topRight: Radius.circular(16),
        bottomLeft: Radius.circular(16),
        bottomRight: Radius.circular(16),
      ),
    ),
    child: child,
  );
}

class _Tag extends StatelessWidget {
  const _Tag(this.tag);
  final LashwanaTag tag;

  @override
  Widget build(BuildContext context) {
    final t = LashwanaBrand.tone(context, tag.tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: t.bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        tag.label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: t.fg,
        ),
      ),
    );
  }
}

/// Label above a bold value, two to a row: the mock's identification grid.
class _FactGrid extends StatelessWidget {
  const _FactGrid(this.rows);
  final List<LabelValue> rows;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: LashwanaBrand.inset(context),
        borderRadius: BorderRadius.circular(12),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final w = (box.maxWidth - 12) / 2;
          return Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              for (final r in rows)
                SizedBox(
                  width: w,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        r.label,
                        style: TextStyle(fontSize: 11, color: colors.textMuted),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        r.value,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: colors.textMain,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// The agent's own register entry for [card]'s policy, read on the phone;
/// null for non-agents, when nothing matches, or if the register can't be
/// opened (the card simply shows no register line).
Future<RenewalRow?> _registerMatch(
  BuildContext context,
  DocumentCard card,
) async {
  if (card.policyNumber.isEmpty && card.registrationNumber.isEmpty) return null;
  final user = context.read<AuthController?>()?.user;
  final register = context.read<RenewalRegister?>();
  if (user == null || !user.role.isAgent || register == null) return null;
  try {
    final store = await register.storeFor(user.id);
    return findInRegister(
      store.all(),
      policyNumber: card.policyNumber,
      registrationNo: card.registrationNumber,
    );
  } catch (_) {
    return null;
  }
}

class _DocumentCardView extends StatefulWidget {
  const _DocumentCardView(this.card);
  final DocumentCard card;

  @override
  State<_DocumentCardView> createState() => _DocumentCardViewState();
}

class _DocumentCardViewState extends State<_DocumentCardView> {
  late final Future<RenewalRow?> _match;

  @override
  void initState() {
    super.initState();
    _match = _registerMatch(context, widget.card);
  }

  @override
  Widget build(BuildContext context) {
    final card = widget.card;
    final colors = context.colors;
    final s = context.select((LashwanaController c) => c.strings);
    return _Shell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (card.tags.isNotEmpty)
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [for (final t in card.tags) _Tag(t)],
            ),
          if (card.summary.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              card.summary,
              style: TextStyle(fontSize: 12, color: colors.textSecondary),
            ),
          ],
          if (card.rows.isNotEmpty) ...[
            const SizedBox(height: 10),
            _FactGrid(card.rows),
          ],
          FutureBuilder<RenewalRow?>(
            future: _match,
            builder: (context, snap) {
              final row = snap.data;
              if (row == null) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    const Icon(
                      Icons.autorenew,
                      size: 14,
                      color: LashwanaBrand.online,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        s.inRegister(
                          row.clientName,
                          RenewalStatus.label(row.status),
                        ),
                        style: TextStyle(fontSize: 11, color: colors.textMuted),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _MoneyRow extends StatelessWidget {
  const _MoneyRow(this.label, this.amount, {this.indent = false});

  final String label;
  final double amount;
  final bool indent;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final style = TextStyle(
      fontSize: indent ? 11.5 : 12.5,
      fontWeight: FontWeight.w500,
      color: indent ? colors.textMuted : colors.textMain,
    );
    return Padding(
      padding: EdgeInsets.only(top: 6, left: indent ? 12 : 0),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(formatRupees(amount), style: style),
        ],
      ),
    );
  }
}

class _PremiumCardView extends StatelessWidget {
  const _PremiumCardView(this.card, {required this.onSend});
  final PremiumCard card;
  final ValueChanged<String> onSend;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final s = context.select((LashwanaController c) => c.strings);
    return _Shell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                card.group == 'health'
                    ? Icons.health_and_safety_outlined
                    : Icons.directions_car_outlined,
                size: 18,
                color: LashwanaBrand.indigo,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  s.productPremium(card.product),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: colors.textMain,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _FactGrid(card.facts),
          const SizedBox(height: 6),
          for (final l in card.lines) ...[
            _MoneyRow(l.label, l.amount),
            // Add-ons are part of the own-damage line, shown as its detail.
            if (l.includesAddons)
              for (final a in card.addons)
                _MoneyRow(a.label, a.amount, indent: true),
          ],
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Divider(height: 1, color: colors.border),
          ),
          _MoneyRow(s.netPremium, card.netPremium),
          _MoneyRow('GST', card.gst),
          const SizedBox(height: 4),
          Container(
            margin: const EdgeInsets.only(top: 6),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: LashwanaBrand.soft(context),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    s.totalPremium,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: LashwanaBrand.softInk(context),
                    ),
                  ),
                ),
                Text(
                  formatRupees(card.totalPremium),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: LashwanaBrand.softInk(context),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: LashwanaBrand.indigo,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(44),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(22),
                ),
              ),
              onPressed: () => onSend(s.saveAsQuoteMessage),
              icon: const Icon(Icons.bookmark_add_outlined, size: 18),
              label: Text(s.saveAsQuote),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuoteSavedView extends StatelessWidget {
  const _QuoteSavedView(this.card);
  final QuoteSavedCard card;

  void _open(BuildContext context) {
    final name = card.customerName.trim();
    final initials =
        name.isEmpty
            ? '?'
            : name
                .split(RegExp(r'\s+'))
                .take(2)
                .map((p) => p[0].toUpperCase())
                .join();
    final row = QuoteRow(
      pk: card.quoteId,
      kind: card.kind,
      name: name,
      mobile: card.mobile,
      product: card.product,
      premium: card.totalPremium,
      premiumPeriod: '',
      status: 'saved',
      createdAt: DateTime.now(),
      initials: initials,
      iconKind: card.iconKind,
      agentName: '',
    );
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder:
            (ctx) => QuoteDetailScreen(
              controller: QuotesController(ctx.read<QuotesRepository>()),
              row: row,
            ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final t = LashwanaBrand.tone(context, 'success');
    final s = context.select((LashwanaController c) => c.strings);
    return _Shell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(color: t.bg, shape: BoxShape.circle),
                child: Icon(Icons.check, size: 18, color: t.fg),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.quoteSaved(card.quoteNumber),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: colors.textMain,
                      ),
                    ),
                    Text(
                      '${card.customerName} · ${formatRupees(card.totalPremium)}',
                      style: TextStyle(fontSize: 12, color: colors.textMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: LashwanaBrand.softInk(context),
                side: BorderSide(color: LashwanaBrand.softBorder(context)),
                minimumSize: const Size.fromHeight(44),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(22),
                ),
              ),
              onPressed: () => _open(context),
              icon: const Icon(Icons.open_in_new, size: 16),
              label: Text(s.openQuote),
            ),
          ),
        ],
      ),
    );
  }
}
