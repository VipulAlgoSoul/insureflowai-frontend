import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/format/money.dart';
import '../../../../core/theme/app_colors.dart';
import '../../data/calculator_repository.dart';
import '../../presentation/widgets/calc_fields.dart';
import '../../presentation/widgets/customer_save_section.dart';
import '../domain/nb_floater_form.dart';
import 'nb_floater_controller.dart';

/// New India Floater Mediclaim: the web page's numbered sections in one
/// scroll on a phone.
///
/// 01 Policy details -> 02 Who is covered -> 03 Optional cover -> 04 Customer
/// details. The live estimate is in the bar at the bottom (the web's mobile
/// bar); tapping it opens the estimate lines and the year-by-year breakup.
class NbFloaterScreen extends StatelessWidget {
  const NbFloaterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create:
          (context) => NbFloaterController(
            repository: context.read<CalculatorRepository>(),
          ),
      child: const _NbFloaterView(),
    );
  }
}

class _NbFloaterView extends StatelessWidget {
  const _NbFloaterView();

  @override
  Widget build(BuildContext context) {
    final c = context.watch<NbFloaterController>();
    final colors = context.colors;
    return Scaffold(
      backgroundColor: colors.bgMain,
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('New India Floater Mediclaim'),
            Text(
              'Covers 2 to 6 members sharing one zone and sum insured.',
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
            _OptionalCoverSection(c: c),
            CustomerSaveSection(
              title: '04 Customer details',
              saving: c.saving,
              onSave: (details) async {
                final outcome = await c.save(details);
                if (!context.mounted) return null;
                switch (outcome) {
                  case NbFloaterSaved(:final quote):
                    await showQuoteSavedDialog(context, quote);
                    return null;
                  case NbFloaterSaveFailed(:final message):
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
  final NbFloaterController c;

  @override
  Widget build(BuildContext context) {
    final f = c.form;
    final today = f.today();
    return CalcSection(
      title: '01 Policy details',
      children: [
        FieldBlock(
          label: 'Zone',
          child: CalcDropdown(
            options: nbFloaterZones,
            value: f.zone,
            onChanged: (v) => c.edit((f) => f.zone = v),
          ),
        ),
        FieldBlock(
          label: 'Sum insured (shared by all members)',
          child: _GroupedSumInsured(
            value: f.sumInsured,
            onChanged: (v) => c.edit((f) => f.setSumInsured(v)),
          ),
        ),
        FieldBlock(
          label: 'Policy term',
          child: CalcDropdown(
            options: [
              for (final (years, label) in NbFloaterConfig.termOptions)
                ('$years', label),
            ],
            value: '${f.termYears}',
            onChanged: (v) => c.edit((f) => f.termYears = int.parse(v)),
          ),
        ),
        FieldBlock(
          label: 'Policy start date',
          child: CalcDateField(
            value: f.startDate,
            first: DateTime(today.year - 5),
            last: DateTime(today.year + 5, 12, 31),
            onChanged: (v) {
              if (v.isNotEmpty) c.edit((f) => f.setStartDate(v));
            },
          ),
        ),
      ],
    );
  }
}

/// The sum insured select with its two `<optgroup>`s.
class _GroupedSumInsured extends StatelessWidget {
  const _GroupedSumInsured({required this.value, required this.onChanged});
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return DropdownButtonFormField<int>(
      // `value`, not `initialValue`: Flutter 3.29.
      key: ValueKey(value),
      value: value,
      isExpanded: true,
      dropdownColor: colors.bgCard,
      style: TextStyle(color: colors.textMain, fontSize: 15),
      decoration: const InputDecoration(isDense: true),
      selectedItemBuilder:
          (_) => [
            for (final (group, options)
                in NbFloaterConfig.sumInsuredGroups) ...[
              Text(group),
              for (final (_, label) in options) Text(label),
            ],
          ],
      items: [
        for (final (i, (group, options))
            in NbFloaterConfig.sumInsuredGroups.indexed) ...[
          // An <optgroup> heading: not a choice.
          DropdownMenuItem<int>(
            enabled: false,
            value: -1 - i,
            child: Text(
              group,
              style: TextStyle(
                color: colors.textMuted,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          for (final (v, label) in options)
            DropdownMenuItem<int>(
              value: v,
              child: Padding(
                padding: const EdgeInsets.only(left: 12),
                child: Text(label),
              ),
            ),
        ],
      ],
      onChanged: (v) {
        if (v != null && v > 0) onChanged(v);
      },
    );
  }
}

// =============================================================================
// 02 Who is covered
// =============================================================================

class _MembersSection extends StatelessWidget {
  const _MembersSection({required this.c});
  final NbFloaterController c;

  @override
  Widget build(BuildContext context) {
    final f = c.form;
    final colors = context.colors;
    return CalcSection(
      title: '02 Who is covered',
      subtitle: f.memberCountText,
      children: [
        if (NbFloaterConfig.familyDiscountNote.isNotEmpty)
          const FieldNote(NbFloaterConfig.familyDiscountNote),
        const SizedBox(height: 8),
        for (final m in f.members) _MemberCard(c: c, m: m),
        OutlinedButton.icon(
          onPressed: f.canAddMember ? () => c.edit((f) => f.addMember()) : null,
          icon: const Icon(Icons.add, size: 18),
          label: const Text('Add another member'),
        ),
        const SizedBox(height: 4),
        Text(
          NbFloaterForm.memberLimitNote,
          style: TextStyle(color: colors.textMuted, fontSize: 12.5),
        ),
      ],
    );
  }
}

class _MemberCard extends StatelessWidget {
  const _MemberCard({required this.c, required this.m});
  final NbFloaterController c;
  final NbMember m;

  @override
  Widget build(BuildContext context) {
    final f = c.form;
    final colors = context.colors;
    final today = f.today();
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 4, 6, 12),
      decoration: BoxDecoration(
        color: colors.bgSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.border),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        f.memberTitle(m),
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
                      tooltip: 'Remove family member ${f.members.indexOf(m)}',
                      icon: Icon(Icons.close, color: colors.danger),
                      onPressed: () => c.edit((f) => f.removeMember(m)),
                    ),
                ],
              ),
              FieldBlock(
                label: 'Relationship',
                child:
                    m.isProposer
                        ? Text(
                          'Self',
                          style: TextStyle(
                            color: colors.textMain,
                            fontSize: 15,
                          ),
                        )
                        : CalcDropdown(
                          key: ValueKey('${m.uid}-rel'),
                          options: NbFloaterConfig.relationships,
                          value: m.relationship,
                          onChanged: (v) => c.edit((_) => m.relationship = v),
                        ),
              ),
              FieldBlock(
                label: 'Name (optional)',
                child: CalcTextField(
                  key: ValueKey('${m.uid}-name'),
                  value: m.name,
                  textCapitalization: TextCapitalization.words,
                  // maxlength="100"
                  onChanged:
                      (v) => c.edit(
                        (_) =>
                            m.name = v.length > 100 ? v.substring(0, 100) : v,
                      ),
                ),
              ),
              FieldRow(
                children: [
                  FieldBlock(
                    label: 'Date of birth',
                    child: CalcDateField(
                      key: ValueKey('${m.uid}-dob'),
                      value: m.dob,
                      first: DateTime(today.year - 120),
                      last: DateTime(today.year + 5, 12, 31),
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
                  key: ValueKey('${m.uid}-gender'),
                  options: nbFloaterGenders,
                  value: m.gender,
                  onChanged: (v) => c.edit((_) => m.gender = v),
                ),
              ),
              if (f.showMemberRiders(m))
                _RiderList(
                  title: 'Riders ${f.ridersTermText}',
                  options: f.memberOptions[m.uid] ?? const [],
                  chosen: m.riders,
                  note: m.riderNote,
                  onChanged:
                      (code, on) =>
                          c.edit((f) => f.setMemberRider(m, code, on)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// `fillRiderList`: one checkbox per rider the server offers, with its
/// amount for the term, and the "removed" note below.
class _RiderList extends StatelessWidget {
  const _RiderList({
    required this.title,
    required this.options,
    required this.chosen,
    required this.note,
    required this.onChanged,
    this.emptyText,
    this.trailing = const [],
  });

  final String title;
  final List<RiderOption> options;
  final Set<String> chosen;
  final String note;
  final void Function(String code, bool on) onChanged;
  final String? emptyText;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: TextStyle(
              color: colors.textMain,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (emptyText != null) FieldNote(emptyText!),
          for (final o in options)
            if (o.code != 'deductible') ...[
              CheckboxListTile(
                value: chosen.contains(o.code),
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
                        : Text(
                          o.note,
                          style: TextStyle(color: colors.textMuted),
                        ),
                secondary: Text(
                  formatRupees(o.amount ?? 0, decimals: 0),
                  style: TextStyle(
                    color: colors.textMain,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onChanged: (v) => onChanged(o.code, v ?? false),
              ),
            ],
          ...trailing,
          if (note.isNotEmpty) FieldNote(note, warn: true),
        ],
      ),
    );
  }
}

// =============================================================================
// 03 Optional cover
// =============================================================================

class _OptionalCoverSection extends StatelessWidget {
  const _OptionalCoverSection({required this.c});
  final NbFloaterController c;

  @override
  Widget build(BuildContext context) {
    final f = c.form;
    final policyOptions = f.policyOptions;
    final deductible = f.deductibleOption;
    return CalcSection(
      title: '03 Optional cover',
      children: [
        FieldBlock(
          label: 'Cataract cover (Optional Cover I)',
          notes: [
            if (!f.cataractOffered)
              const FieldNote(NbFloaterForm.cataractReason),
          ],
          child: CalcDropdown(
            options: const [('no', 'No'), ('yes', 'Yes')],
            value: f.cataractCover,
            enabled: f.cataractOffered,
            onChanged: (v) => c.edit((f) => f.cataractCover = v),
          ),
        ),
        _RiderList(
          title: 'Policy riders · all members ${f.ridersTermText}',
          options: f.policyCheckboxes,
          chosen: f.policyRiders,
          note: f.policyRiderNote,
          emptyText:
              policyOptions != null && policyOptions.isEmpty
                  ? 'No policy rider can be taken at this sum insured.'
                  : null,
          onChanged: (code, on) => c.edit((f) => f.setPolicyRider(code, on)),
          trailing: [
            if (deductible != null)
              FieldBlock(
                label: 'Deductible Rider (a discount)',
                child: CalcDropdown(
                  key: const ValueKey('nb-deductible'),
                  options: [
                    ('', 'None'),
                    for (final (d, amount) in deductible.levels)
                      (
                        '$d',
                        '${formatRupees(d, decimals: 0)} deductible '
                            '(− ${formatRupees(amount, decimals: 0)})',
                      ),
                  ],
                  value: f.deductible,
                  onChanged: (v) => c.edit((f) => f.setDeductible(v)),
                ),
              ),
          ],
        ),
        const FieldNote(
          'Riders are priced on the base premium before the family and '
          "long-term discounts. Each member's own riders are on their card "
          'above.',
        ),
      ],
    );
  }
}

// =============================================================================
// The live estimate: bar and sheet
// =============================================================================

class _PremiumBar extends StatelessWidget {
  const _PremiumBar({required this.c});
  final NbFloaterController c;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final r = c.result;
    final String status;
    final Color statusColor;
    if (c.status.isNotEmpty) {
      status = c.status;
      statusColor = colors.textMuted;
    } else if (r == null && c.notice.isNotEmpty) {
      status = c.notice;
      statusColor = colors.danger;
    } else if (r != null) {
      status = estimateCaption(r);
      statusColor = colors.textMuted;
    } else {
      status = 'Total premium';
      statusColor = colors.textMuted;
    }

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
                  onPressed: () => _showEstimate(context, c),
                  child: const Text('Breakup'),
                )
              else if (c.notice == nbFloaterNetworkError)
                TextButton(
                  onPressed: c.calculatePremium,
                  child: const Text('Try again'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> _showEstimate(BuildContext context, NbFloaterController c) {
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
                  ...estimateWidgets(r, colors),
                ],
              ),
        ),
  );
}

/// `renderEstimate` and `renderBreakup`: the total, the lines that add up to
/// it, then every line of the server's breakup.
List<Widget> estimateWidgets(Map<String, dynamic> r, AppColors colors) {
  Widget row(
    String label,
    String value, {
    bool minus = false,
    bool bold = false,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: bold ? colors.textMain : colors.textSecondary,
              fontSize: 13.5,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Text(
          value,
          style: TextStyle(
            color: minus ? colors.success : colors.textMain,
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );

  String money(Object? v) => formatRupees((v as num?) ?? 0, decimals: 0);

  return [
    Text(
      'Live estimate',
      style: TextStyle(
        color: colors.textMain,
        fontSize: 18,
        fontWeight: FontWeight.w700,
      ),
    ),
    const SizedBox(height: 6),
    Text(
      money(r['total_premium']),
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
    const SizedBox(height: 10),
    for (final line in estimateLines(r))
      row(
        line.label,
        '${line.discount ? '− ' : ''}${money(line.amount)}',
        minus: line.discount,
      ),
    Divider(color: colors.border, height: 28),
    Text(
      'Year-by-year breakup',
      style: TextStyle(
        color: colors.textMain,
        fontSize: 15,
        fontWeight: FontWeight.w700,
      ),
    ),
    const SizedBox(height: 4),
    for (final line in (r['breakup'] as List? ?? const []))
      if (line is Map)
        row(
          '${line['label']}',
          '${line['kind'] == 'discount' ? '− ' : ''}${money(line['amount'])}',
          minus: line['kind'] == 'discount',
          bold: line['kind'] == 'subtotal' || line['kind'] == 'total',
        ),
  ];
}
