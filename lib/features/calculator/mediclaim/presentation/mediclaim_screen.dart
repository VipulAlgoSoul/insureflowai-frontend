import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/format/money.dart';
import '../../../../core/theme/app_colors.dart';
import '../../data/calculator_repository.dart';
import '../../presentation/widgets/calc_fields.dart';
import '../../presentation/widgets/customer_save_section.dart';
import '../domain/mediclaim_form.dart';
import 'mediclaim_controller.dart';

/// New India Mediclaim (individual): the web page's single scroll on a phone.
///
/// 01 Policy period -> 02 Members -> 03 Customer details. Every member has
/// their own plan and sum insured. The premium is fetched from the server as
/// the form changes and shown in the bar at the bottom (the web's phone bar);
/// tapping it opens the web's estimate panel with the engine's breakup.
class MediclaimScreen extends StatelessWidget {
  const MediclaimScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create:
          (context) => MediclaimController(
            repository: context.read<CalculatorRepository>(),
          ),
      child: const _MediclaimView(),
    );
  }
}

class _MediclaimView extends StatelessWidget {
  const _MediclaimView();

  @override
  Widget build(BuildContext context) {
    final c = context.watch<MediclaimController>();
    final colors = context.colors;
    return Scaffold(
      backgroundColor: colors.bgMain,
      appBar: AppBar(title: const Text('New India Mediclaim')),
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            Text(
              'Covers 1 to $mediclaimMaxMembers members on one policy, each '
              'with their own sum insured. Each member is priced at their age '
              'on the policy start date, and a year older each year of the '
              'term.',
              style: TextStyle(color: colors.textSecondary, fontSize: 13.5),
            ),
            const SizedBox(height: 6),
            const FieldNote(
              '5% long-term discount on 2 years and 7% on 3 years (on the '
              'base premium only), no family discount, Nil GST. Riders are '
              'chosen per member; voluntary co-pay is not part of this '
              'calculator.',
            ),
            const SizedBox(height: 8),
            _PolicySection(c: c),
            _MembersSection(c: c),
            CustomerSaveSection(
              title: '03 Customer details',
              saving: c.saving,
              onSave: (details) async {
                final outcome = await c.save(details);
                if (!context.mounted) return null;
                switch (outcome) {
                  case MediclaimSaved(:final quote):
                    await showQuoteSavedDialog(context, quote);
                    return null;
                  case MediclaimSaveFailed(:final message):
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
// 01 Policy period
// =============================================================================

class _PolicySection extends StatelessWidget {
  const _PolicySection({required this.c});
  final MediclaimController c;

  @override
  Widget build(BuildContext context) {
    final f = c.form;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final r = c.result;
    // After a price, the server's end date (`renderEstimate`); before, the
    // page's own (`showEndDate`). They follow the same rule.
    final serverEnd =
        r == null || c.pricedKey != f.payloadKey()
            ? null
            : MediclaimForm.parse('${r['policy_end_date'] ?? ''}');
    return CalcSection(
      title: '01 Policy period',
      children: [
        FieldBlock(
          label: 'Zone',
          child: CalcDropdown(
            options: mediclaimZones,
            value: f.zone,
            onChanged: (v) => c.edit((f) => f.zone = v),
          ),
        ),
        FieldBlock(
          label: 'Policy start date',
          child: CalcDateField(
            value: f.startDate,
            first: DateTime(today.year - 5),
            last: DateTime(today.year + 5, 12, 31),
            onChanged: (v) => c.edit((f) => f.setStartDate(v)),
          ),
        ),
        FieldBlock(
          label: 'Policy term',
          child: CalcDropdown(
            options: [
              for (final y in mediclaimPolicyTerms)
                ('$y', '$y year${y == 1 ? '' : 's'}'),
            ],
            value: f.policyTerm,
            onChanged: (v) => c.edit((f) => f.policyTerm = v),
          ),
        ),
        FieldBlock(
          label: 'Policy end date',
          child: Text(
            serverEnd == null
                ? f.endDateText
                : MediclaimForm.dayText(serverEnd),
            style: TextStyle(
              color: context.colors.textMain,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// 02 Members
// =============================================================================

class _MembersSection extends StatelessWidget {
  const _MembersSection({required this.c});
  final MediclaimController c;

  @override
  Widget build(BuildContext context) {
    final f = c.form;
    final colors = context.colors;
    return CalcSection(
      title: '02 Members · ${f.memberCountText}',
      subtitle:
          'Each member has their own plan and sum insured: Basic 1 Lakh to 15 '
          'Lakh, Uplift 25 Lakh to 5 Crore. The first member is the Proposer; '
          'add at most one Spouse, and anyone else as a Member.',
      children: [
        for (final m in f.members)
          _MemberCard(key: ValueKey(m.uid), c: c, m: m),
        OutlinedButton.icon(
          onPressed: f.isFull ? null : c.addMember,
          icon: const Icon(Icons.add, size: 18),
          label: const Text('Add member'),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            'Up to $mediclaimMaxMembers members on one policy.',
            style: TextStyle(color: colors.textMuted, fontSize: 12.5),
          ),
        ),
      ],
    );
  }
}

class _MemberCard extends StatelessWidget {
  const _MemberCard({super.key, required this.c, required this.m});
  final MediclaimController c;
  final MediclaimMember m;

  @override
  Widget build(BuildContext context) {
    final f = c.form;
    final colors = context.colors;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final plan = mediclaimPlans[m.plan]!;
    final title = f.title(m);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
      decoration: BoxDecoration(
        color: colors.bgSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.border),
      ),
      // Transparent Material: the rider tiles' ink paints on this card.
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
                    tooltip: 'Remove $title',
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
                        style: TextStyle(color: colors.textMain, fontSize: 15),
                      )
                      : _RelationshipDropdown(
                        value: m.relationship,
                        spouseDisabled: f.spouseOptionDisabled(m),
                        onChanged: (v) => c.edit((_) => m.relationship = v),
                      ),
            ),
            FieldRow(
              children: [
                FieldBlock(
                  label: 'Plan type',
                  child: CalcDropdown(
                    options: [
                      for (final e in mediclaimPlans.entries)
                        (e.key, e.value.label),
                    ],
                    value: m.plan,
                    onChanged: (v) => c.edit((f) => f.setPlan(m, v)),
                  ),
                ),
                FieldBlock(
                  label: 'Sum insured',
                  child: CalcDropdown(
                    options: plan.sums,
                    value: m.sumInsured,
                    onChanged: (v) => c.edit((_) => m.sumInsured = v),
                  ),
                ),
              ],
            ),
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
            FieldRow(
              children: [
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
                FieldBlock(
                  label: 'Gender',
                  child: CalcDropdown(
                    options: mediclaimGenders,
                    value: m.gender,
                    onChanged: (v) => c.edit((_) => m.gender = v),
                  ),
                ),
              ],
            ),
            _Riders(c: c, m: m),
          ],
        ),
      ),
    );
  }
}

/// The relationship select, its Spouse option disabled while another card
/// is the Spouse (`renumberRows`).
class _RelationshipDropdown extends StatelessWidget {
  const _RelationshipDropdown({
    required this.value,
    required this.spouseDisabled,
    required this.onChanged,
  });
  final String value;
  final bool spouseDisabled;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return DropdownButtonFormField<String>(
      key: ValueKey(value),
      value: value,
      isExpanded: true,
      dropdownColor: colors.bgCard,
      style: TextStyle(color: colors.textMain, fontSize: 15),
      decoration: const InputDecoration(isDense: true),
      items: [
        for (final (v, label) in mediclaimRelationships)
          DropdownMenuItem(
            value: v,
            enabled: !(v == 'spouse' && spouseDisabled),
            child: Text(
              label,
              style:
                  v == 'spouse' && spouseDisabled
                      ? TextStyle(color: colors.textMuted)
                      : null,
            ),
          ),
      ],
      onChanged: (v) => v == null ? null : onChanged(v),
    );
  }
}

/// `renderRiders`: only the riders the server says this member can take,
/// each with its amount for the term; the Deductible Rider as a select.
class _Riders extends StatelessWidget {
  const _Riders({required this.c, required this.m});
  final MediclaimController c;
  final MediclaimMember m;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final options = m.riderOptions;
    if (options.isEmpty && m.riderNote.isEmpty) return const SizedBox.shrink();
    final years = (c.result?['term_years'] as num?)?.toInt();
    RiderOption? deductible;
    for (final o in options) {
      if (o.code == 'deductible') deductible = o;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        Text.rich(
          TextSpan(
            text: 'Riders',
            children: [
              if (years != null)
                TextSpan(
                  text: ' · amounts for $years year${years > 1 ? 's' : ''}',
                  style: TextStyle(
                    color: colors.textMuted,
                    fontWeight: FontWeight.w400,
                    fontSize: 12.5,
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
        for (final o in options)
          if (o.code != 'deductible') ...[
            CheckboxListTile(
              key: ValueKey('${m.uid}-rider-${o.code}'),
              value: m.riders.contains(o.code),
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(
                o.label,
                style: TextStyle(color: colors.textMain, fontSize: 14),
              ),
              subtitle:
                  o.note.isEmpty
                      ? null
                      : Text(o.note, style: TextStyle(color: colors.textMuted)),
              secondary: Text(
                formatRupees(o.amount ?? 0, decimals: 0),
                style: TextStyle(
                  color: colors.textMain,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onChanged:
                  (v) => c.edit((f) => f.setRider(m, o.code, v ?? false)),
            ),
          ],
        if (deductible != null)
          FieldBlock(
            label: 'Deductible Rider (a discount)',
            child: CalcDropdown(
              options: [
                ('', 'None'),
                for (final (level, amount) in deductible.levels)
                  (
                    '$level',
                    '${formatRupees(level, decimals: 0)} deductible '
                        '(− ${formatRupees(amount, decimals: 0)})',
                  ),
              ],
              value: m.deductible,
              onChanged: (v) => c.edit((f) => f.setDeductible(m, v)),
            ),
          ),
        if (m.riderNote.isNotEmpty) FieldNote(m.riderNote, warn: true),
      ],
    );
  }
}

// =============================================================================
// Premium bar and breakup
// =============================================================================

/// `estimateCaption`: "Total premium · 2 members · 3 years".
String estimateCaption(Map<String, dynamic> r) {
  final members = (r['member_count'] as num?)?.toInt() ?? 1;
  final years = (r['term_years'] as num?)?.toInt() ?? 1;
  return 'Total premium · $members member${members > 1 ? 's' : ''} · '
      '$years year${years > 1 ? 's' : ''}';
}

class _PremiumBar extends StatelessWidget {
  const _PremiumBar({required this.c});
  final MediclaimController c;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final r = c.result;
    final status =
        c.pending
            ? 'Updating…'
            : c.error.isNotEmpty
            ? c.error
            : r != null
            ? estimateCaption(r)
            : 'Total premium';

    return Material(
      color: colors.bgCard,
      child: InkWell(
        onTap: r == null ? null : () => _showBreakup(context, c),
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
                        color:
                            c.error.isNotEmpty && !c.pending
                                ? colors.danger
                                : colors.textMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      r == null
                          ? '—'
                          : formatRupees(
                            r['total_premium'] as num? ?? 0,
                            decimals: 0,
                          ),
                      style: TextStyle(
                        color: colors.textMain,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              if (c.pending)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else if (r != null)
                TextButton(
                  onPressed: () => _showBreakup(context, c),
                  child: const Text('Breakup'),
                )
              else if (c.error.isNotEmpty)
                TextButton(
                  onPressed: c.calculate,
                  child: const Text('Try again'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> _showBreakup(BuildContext context, MediclaimController c) {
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
                  Text(
                    'Live estimate',
                    style: TextStyle(
                      color: colors.textMain,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    formatRupees(r['total_premium'] as num? ?? 0, decimals: 0),
                    style: TextStyle(
                      color: colors.textMain,
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    estimateCaption(r),
                    style: TextStyle(color: colors.textSecondary, fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  ...breakupLines(r, colors),
                ],
              ),
        ),
  );
}

/// `renderEstimate`'s list: the engine's breakup as it comes. Each member's
/// premium, then (on 2-3 years) the years it is made of, the base premium
/// (with riders), the long-term discount, each deductible, each rider, GST
/// and the total. Year lines and the subtotal are not added again.
List<Widget> breakupLines(Map<String, dynamic> r, AppColors colors) {
  final out = <Widget>[];
  for (final line in (r['breakup'] as List? ?? const [])) {
    if (line is! Map) continue;
    final kind = '${line['kind']}';
    final amount = line['amount'] as num? ?? 0;
    final discount = kind == 'discount';
    final total = kind == 'total';
    final year = kind == 'year';
    if (total) out.add(Divider(color: colors.border, height: 16));
    out.add(
      Padding(
        padding: EdgeInsets.fromLTRB(year ? 14 : 0, 4, 0, 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                '${line['label']}',
                style: TextStyle(
                  color:
                      total
                          ? colors.textMain
                          : year
                          ? colors.textMuted
                          : colors.textSecondary,
                  fontSize: year ? 12.5 : (total ? 15 : 13.5),
                  fontWeight:
                      total || kind == 'subtotal'
                          ? FontWeight.w700
                          : FontWeight.w400,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              '${discount ? '− ' : ''}${formatRupees(amount, decimals: 0)}',
              style: TextStyle(
                color:
                    discount
                        ? colors.success
                        : year
                        ? colors.textMuted
                        : colors.textMain,
                fontSize: year ? 12.5 : (total ? 17 : 13.5),
                fontWeight: total ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
  return out;
}
