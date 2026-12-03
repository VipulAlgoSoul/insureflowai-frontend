import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/format/money.dart';
import '../../../../core/theme/app_colors.dart';
import '../../data/calculator_repository.dart';
import '../../presentation/widgets/calc_fields.dart';
import '../../presentation/widgets/customer_save_section.dart';
import '../domain/sanjeevani_form.dart';
import 'sanjeevani_controller.dart';

/// The Arogya Sanjeevani calculator: the web page's single scroll on a phone.
///
/// 01 Policy details -> 02 Who is covered -> 03 Notes -> 04 Customer details.
/// The server prices the quote as the form changes; the bar at the bottom
/// shows its instalment (the web's mobile bar) and opens the live estimate
/// and the full breakup.
class SanjeevaniScreen extends StatelessWidget {
  const SanjeevaniScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create:
          (context) => SanjeevaniController(
            repository: context.read<CalculatorRepository>(),
          ),
      child: const _SanjeevaniView(),
    );
  }
}

class _SanjeevaniView extends StatelessWidget {
  const _SanjeevaniView();

  @override
  Widget build(BuildContext context) {
    final c = context.watch<SanjeevaniController>();
    final colors = context.colors;
    return Scaffold(
      backgroundColor: colors.bgMain,
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Arogya Sanjeevani'),
            Text(
              'Individual or Floater. Each member is priced at their age on '
              'the policy start date.',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w400),
            ),
          ],
        ),
      ),
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            _PolicySection(c: c),
            _MembersSection(c: c),
            _NotesSection(c: c),
            CustomerSaveSection(
              title: '04 Customer details',
              saving: c.saving,
              onSave: (details) async {
                final outcome = await c.save(details);
                if (!context.mounted) return null;
                switch (outcome) {
                  case SanjeevaniSaved(:final quote):
                    await _showSavedDialog(context, quote);
                    return null;
                  case SanjeevaniSaveFailed(:final message):
                    return message;
                  case null:
                    return null;
                }
              },
            ),
          ],
        ),
      ),
      bottomNavigationBar: CalcBottomBar(child: _PremiumBar(c: c)),
    );
  }
}

// =============================================================================
// 01 Policy details
// =============================================================================

class _PolicySection extends StatelessWidget {
  const _PolicySection({required this.c});
  final SanjeevaniController c;

  @override
  Widget build(BuildContext context) {
    final f = c.form;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return CalcSection(
      title: '01 Policy details',
      children: [
        FieldBlock(
          label: 'Cover',
          child: CalcDropdown(
            options: sanjeevaniModes,
            value: f.mode,
            onChanged: (v) => c.edit((f) => f.mode = v),
          ),
        ),
        if (f.isFloater)
          FieldBlock(
            label: 'Sum insured (shared by all members)',
            notes: const [
              FieldNote(
                'Floater discount: 5% for 2 members, 10% for 3, 15% for 4 or '
                'more.',
              ),
            ],
            child: _SumInsuredDropdown(
              value: f.sumInsured,
              onChanged: (v) => c.edit((f) => f.sumInsured = v),
            ),
          ),
        FieldBlock(
          label: 'Payment term',
          child: CalcDropdown(
            options: sanjeevaniPaymentTerms,
            value: f.paymentTerm,
            onChanged: (v) => c.edit((f) => f.setPaymentTerm(v)),
          ),
        ),
        FieldBlock(
          label: 'Policy start date',
          child: CalcDateField(
            value: f.policyStartDate,
            first: DateTime(today.year - 5),
            last: today.add(const Duration(days: 365)),
            onChanged: (v) => c.edit((f) => f.setPolicyStartDate(v)),
          ),
        ),
        _Tick(
          value: f.isRenewal,
          label: 'Renewing an existing Arogya Sanjeevani policy',
          onChanged: (v) => c.edit((f) => f.isRenewal = v),
        ),
        const FieldNote(
          'A new policy covers adults aged 18 to 65 and children aged 3 '
          'months to 25 years. There is no age limit on renewal.',
        ),
        const SizedBox(height: 6),
        _Tick(
          value: f.outsideMetro,
          label: '$sanjeevaniLocationLabel ($sanjeevaniLocationPct% discount)',
          onChanged: (v) => c.edit((f) => f.outsideMetro = v),
        ),
        const FieldNote(
          'The places, as the prospectus gives them: '
          '$sanjeevaniLocationPlaces',
        ),
      ],
    );
  }
}

class _Tick extends StatelessWidget {
  const _Tick({
    required this.value,
    required this.label,
    required this.onChanged,
    this.enabled = true,
    this.trailing,
  });
  final bool value;
  final String label;
  final ValueChanged<bool> onChanged;
  final bool enabled;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return CheckboxListTile(
      value: value,
      dense: true,
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      title: Text(
        label,
        style: TextStyle(
          color: enabled ? colors.textSecondary : colors.textMuted,
          fontSize: 14,
        ),
      ),
      secondary: trailing,
      onChanged: enabled ? (v) => onChanged(v ?? false) : null,
    );
  }
}

class _SumInsuredDropdown extends StatelessWidget {
  const _SumInsuredDropdown({required this.value, required this.onChanged});
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => CalcDropdown(
    options: [
      for (final (v, label) in sanjeevaniSumInsuredOptions) ('$v', label),
    ],
    value: '$value',
    onChanged: (v) => onChanged(int.parse(v)),
  );
}

// =============================================================================
// 02 Who is covered
// =============================================================================

class _MembersSection extends StatelessWidget {
  const _MembersSection({required this.c});
  final SanjeevaniController c;

  @override
  Widget build(BuildContext context) {
    final f = c.form;
    return CalcSection(
      title: '02 Who is covered',
      subtitle:
          'The Proposer, Spouse, up to 4 children, 2 parents and 2 '
          'parents-in-law. A child is covered only with the Proposer or '
          "Spouse on the policy. Riders are priced on each member's base "
          'premium, before the loading and any discount.',
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Chip(
            label: Text(f.memberCountLabel),
            visualDensity: VisualDensity.compact,
          ),
        ),
        const SizedBox(height: 8),
        for (final m in f.members) _MemberCard(c: c, m: m),
        OutlinedButton.icon(
          onPressed: f.canAddMember ? c.addMember : null,
          icon: const Icon(Icons.add, size: 18),
          label: const Text('Add another member'),
        ),
        const FieldNote('Up to $sanjeevaniMaxMembers people in total.'),
        if (!f.canAddMember)
          const FieldNote(sanjeevaniMaxMembersMessage, warn: true),
      ],
    );
  }
}

class _MemberCard extends StatelessWidget {
  const _MemberCard({required this.c, required this.m});
  final SanjeevaniController c;
  final SanjeevaniMember m;

  @override
  Widget build(BuildContext context) {
    final f = c.form;
    final colors = context.colors;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final title = f.memberTitle(m);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
      decoration: BoxDecoration(
        color: colors.bgSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.border),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      title,
                      style: TextStyle(
                        color: colors.textMain,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                if (!m.isProposer)
                  IconButton(
                    tooltip: 'Remove ${title.toLowerCase()}',
                    icon: Icon(Icons.close, color: colors.danger),
                    onPressed: () => c.removeMember(m),
                  ),
              ],
            ),
            FieldBlock(
              label: 'Relationship',
              child:
                  m.isProposer
                      ? Text(
                        'Proposer',
                        style: TextStyle(
                          color: colors.textSecondary,
                          fontSize: 15,
                        ),
                      )
                      : _RelationshipDropdown(c: c, m: m),
            ),
            FieldBlock(
              label: 'Name (optional)',
              child: CalcTextField(
                key: ValueKey('${m.uid}-name'),
                value: m.name,
                textCapitalization: TextCapitalization.words,
                onChanged: (v) => c.edit((f) => f.setName(m, v)),
              ),
            ),
            FieldRow(
              children: [
                FieldBlock(
                  label: 'Date of birth',
                  child: CalcDateField(
                    key: ValueKey('${m.uid}-dob'),
                    value: m.dob,
                    first: DateTime(1900),
                    last: today,
                    onChanged: (v) => c.edit((f) => f.setDob(m, v)),
                  ),
                ),
                FieldBlock(
                  label: 'Age on policy start',
                  child: CalcTextField(
                    key: ValueKey('${m.uid}-age'),
                    value: m.age,
                    numeric: true,
                    decimal: false,
                    onChanged: (v) => c.edit((f) => f.setAge(m, v)),
                  ),
                ),
              ],
            ),
            FieldBlock(
              label: 'Gender',
              child: CalcDropdown(
                options: sanjeevaniGenders,
                value: m.gender,
                onChanged: (v) => c.edit((_) => m.gender = v),
              ),
            ),
            if (!f.isFloater)
              FieldBlock(
                label: 'Sum insured',
                child: _SumInsuredDropdown(
                  value: m.sumInsured,
                  onChanged: (v) => c.edit((_) => m.sumInsured = v),
                ),
              ),
            _Tick(
              value: m.loading,
              label: '$sanjeevaniLoadingLabel (+$sanjeevaniLoadingPct%)',
              onChanged: (v) => c.edit((_) => m.loading = v),
            ),
            if (f.showsRiders(m)) _riders(context, f),
          ],
        ),
      ),
    );
  }

  Widget _riders(BuildContext context, SanjeevaniForm f) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 6),
        Text.rich(
          TextSpan(
            text: 'Riders',
            children: [
              if (f.isAnnual && m.riderOptions.isNotEmpty)
                TextSpan(
                  text: '  · amounts for 1 year',
                  style: TextStyle(
                    color: colors.textMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                  ),
                ),
            ],
          ),
          style: TextStyle(
            color: colors.textMain,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
        for (final option in m.riderOptions) ...[
          _Tick(
            value: m.riders.contains(option['code']),
            label: '${option['label']}',
            enabled: f.isAnnual,
            trailing: Text(
              formatRupees(option['amount'] as num? ?? 0, decimals: 0),
              style: TextStyle(
                color: f.isAnnual ? colors.textMain : colors.textMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
            onChanged:
                (v) => c.edit((f) => f.setRider(m, '${option['code']}', v)),
          ),
          if ('${option['note'] ?? ''}'.isNotEmpty)
            FieldNote('${option['note']}'),
        ],
        if (!f.isAnnual) const FieldNote(sanjeevaniRidersAnnualOnly),
        if (m.riderNote.isNotEmpty) FieldNote(m.riderNote, warn: true),
      ],
    );
  }
}

/// The relationship select: a relationship that is full is not offered on
/// the other cards (`syncRelationshipOptions`).
class _RelationshipDropdown extends StatelessWidget {
  const _RelationshipDropdown({required this.c, required this.m});
  final SanjeevaniController c;
  final SanjeevaniMember m;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return DropdownButtonFormField<String>(
      key: ValueKey('${m.uid}-relationship-${m.relationship}'),
      value: m.relationship,
      isExpanded: true,
      dropdownColor: colors.bgCard,
      style: TextStyle(color: colors.textMain, fontSize: 15),
      decoration: const InputDecoration(isDense: true),
      items: [
        for (final (v, label) in sanjeevaniRelationships)
          DropdownMenuItem(
            value: v,
            enabled: c.form.relationshipOffered(m, v),
            child: Text(
              label,
              style: TextStyle(
                color:
                    c.form.relationshipOffered(m, v)
                        ? colors.textMain
                        : colors.textMuted,
              ),
            ),
          ),
      ],
      onChanged:
          (v) => v == null ? null : c.edit((f) => f.setRelationship(m, v)),
    );
  }
}

// =============================================================================
// 03 Notes
// =============================================================================

class _NotesSection extends StatelessWidget {
  const _NotesSection({required this.c});
  final SanjeevaniController c;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return CalcSection(
      title: '03 Notes',
      children: [
        for (final note in c.notes)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '${note['title']}: ',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  TextSpan(text: '${note['text']}'),
                  if (note['members'] is List &&
                      (note['members'] as List).isNotEmpty)
                    TextSpan(
                      text:
                          ' Applies to: '
                          '${(note['members'] as List).join(', ')}.',
                    ),
                ],
              ),
              style: TextStyle(color: colors.textSecondary, fontSize: 13),
            ),
          ),
      ],
    );
  }
}

// =============================================================================
// Premium bar, live estimate and breakup
// =============================================================================

/// `fmt`: whole rupees, Indian grouping.
String _fmt(Object? n) => formatRupees(n is num ? n : 0, decimals: 0);

/// `estimateCaption`
String estimateCaption(Map<String, dynamic> r) {
  final count = (r['member_count'] as num?)?.toInt() ?? 0;
  return 'Total premium · ${r['mode_label']} · ${r['payment_term_label']} · '
      '$count member${count == 1 ? '' : 's'}';
}

/// `estimateYear`: shown only when paid in instalments.
String? estimateYear(Map<String, dynamic> r) {
  final per = (r['instalments_per_year'] as num?)?.toInt() ?? 1;
  if (per == 1) return null;
  return '${_fmt(r['yearly_total'])} over the year ($per instalments)';
}

/// `renderEstimate`'s lines: the members' premium, the discounts and the
/// riders, then GST, adding up to the total. (label, amount, isDiscount).
List<(String, String, bool)> estimateLines(Map<String, dynamic> r) {
  final lines = <(String, String, bool)>[
    ("Members' premium", _fmt(r['members_premium']), false),
  ];
  for (final line in (r['breakup'] as List? ?? const [])) {
    if (line is! Map) continue;
    final discount = line['kind'] == 'discount';
    if (discount || '${line['code']}'.startsWith('member_')) {
      lines.add((
        '${line['label']}',
        '${discount ? '− ' : ''}${_fmt(line['amount'])}',
        discount,
      ));
    }
  }
  lines.add(('GST (nil)', _fmt(r['gst']), false));
  return lines;
}

/// `renderBreakup`: every line of the server's breakup. (label, amount, kind)
List<(String, String, String)> breakupLines(Map<String, dynamic> r) => [
  for (final line in (r['breakup'] as List? ?? const []))
    if (line is Map)
      (
        '${line['label']}',
        '${line['kind'] == 'discount' ? '− ' : ''}${_fmt(line['amount'])}'
            '${line['code'] == 'total' ? ' ${r['premium_period']}' : ''}',
        line['kind'] == 'year' ? 'subtotal' : '${line['kind']}',
      ),
];

class _PremiumBar extends StatelessWidget {
  const _PremiumBar({required this.c});
  final SanjeevaniController c;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final r = c.result;
    final status =
        c.flashMessage ??
        (c.updating
            ? 'Updating…'
            : c.error.isNotEmpty
            ? c.error
            : 'Total premium');
    final statusColor =
        c.flashMessage != null
            ? colors.warning
            : !c.updating && c.error.isNotEmpty
            ? colors.danger
            : colors.textMuted;

    return Material(
      color: colors.bgCard,
      child: InkWell(
        onTap: r == null ? null : () => _showEstimate(context, c),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      status,
                      style: TextStyle(
                        color: statusColor,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      r == null ? '—' : '${r['instalment_label']}',
                      style: TextStyle(
                        color: colors.textMain,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (r != null && estimateYear(r) != null)
                      Text(
                        estimateYear(r)!,
                        style: TextStyle(
                          color: colors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                  ],
                ),
              ),
              if (c.updating)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else if (r != null)
                TextButton(
                  onPressed: () => _showEstimate(context, c),
                  child: const Text('Breakup'),
                )
              else if (c.error.isNotEmpty)
                TextButton(onPressed: c.retry, child: const Text('Try again')),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> _showEstimate(BuildContext context, SanjeevaniController c) {
  final colors = context.colors;
  final r = c.result!;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: colors.bgCard,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder:
        (_) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.75,
          maxChildSize: 0.95,
          builder:
              (_, scroll) => ListView(
                controller: scroll,
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: colors.border,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  ...estimatePanel(r, colors),
                ],
              ),
        ),
  );
}

/// The web's estimate panel: the instalment, its caption, the year's total,
/// the lines that add up to it, then the full breakup.
List<Widget> estimatePanel(Map<String, dynamic> r, AppColors colors) {
  Widget row(String label, String value, {String kind = ''}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color:
                  kind == 'total' || kind == 'subtotal'
                      ? colors.textMain
                      : colors.textSecondary,
              fontSize: 13.5,
              fontWeight:
                  kind == 'total' || kind == 'subtotal'
                      ? FontWeight.w700
                      : FontWeight.w400,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Text(
          value,
          style: TextStyle(
            color: kind == 'discount' ? colors.success : colors.textMain,
            fontSize: kind == 'total' ? 15 : 13.5,
            fontWeight: kind == 'total' ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
      ],
    ),
  );

  final year = estimateYear(r);
  return [
    Text(
      'Live estimate',
      style: TextStyle(
        color: colors.textMain,
        fontSize: 18,
        fontWeight: FontWeight.w700,
      ),
    ),
    const SizedBox(height: 8),
    Text(
      '${r['instalment_label']}',
      style: TextStyle(
        color: colors.textMain,
        fontSize: 26,
        fontWeight: FontWeight.w800,
      ),
    ),
    Text(
      estimateCaption(r),
      style: TextStyle(color: colors.textSecondary, fontSize: 12.5),
    ),
    if (year != null)
      Text(year, style: TextStyle(color: colors.textSecondary, fontSize: 12.5)),
    const SizedBox(height: 10),
    for (final (label, amount, discount) in estimateLines(r))
      row(label, amount, kind: discount ? 'discount' : ''),
    Divider(color: colors.border, height: 28),
    Text(
      'Full breakup',
      style: TextStyle(
        color: colors.textMain,
        fontSize: 15,
        fontWeight: FontWeight.w700,
      ),
    ),
    const SizedBox(height: 6),
    for (final (label, amount, kind) in breakupLines(r))
      row(label, amount, kind: kind),
  ];
}

/// [showQuoteSavedDialog], but with the server's own message: a Sanjeevani
/// total is the instalment, and the message says what it is per ("Total:
/// ₹2,762 per month"), where the shared dialog would print a bare ₹2,762.
/// Then back to where the calculator was opened from.
Future<void> _showSavedDialog(BuildContext context, SavedQuote quote) async {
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
            'Quote #${quote.id}\n${quote.message}'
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
