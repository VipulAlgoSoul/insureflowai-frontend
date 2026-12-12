import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/format/money.dart';
import '../../../../core/theme/app_colors.dart';
import '../../data/calculator_repository.dart';
import '../../presentation/widgets/calc_fields.dart';
import '../../presentation/widgets/customer_save_section.dart';
import '../domain/yuva_form.dart';
import 'yuva_controller.dart';

/// The Yuva Bharat calculator: the web page's single scroll on a phone.
///
/// 01 Policy -> 02 Members & riders -> 03 Customer. The premium is fetched
/// from the server as the form changes and shown in the bar at the bottom;
/// tapping it opens the web's ledger, member by member.
class YuvaScreen extends StatelessWidget {
  const YuvaScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create:
          (context) =>
              YuvaController(repository: context.read<CalculatorRepository>()),
      child: const _YuvaView(),
    );
  }
}

class _YuvaView extends StatelessWidget {
  const _YuvaView();

  @override
  Widget build(BuildContext context) {
    final c = context.watch<YuvaController>();
    final colors = context.colors;
    return Scaffold(
      backgroundColor: colors.bgMain,
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Yuva Bharat'),
            Text(
              'Fill top to bottom. The premium updates as you go.',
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
            NoticeBanner(
              text:
                  'Before you quote this premium: confirm it on the New India '
                  'portal. Premiums that carry a health loading have not been '
                  'checked against New India quotations, and the floater '
                  'discount is portal-verified only at the 10% band (three '
                  'members).',
              color: colors.warning,
              icon: Icons.warning_amber_rounded,
            ),
            _PolicySection(c: c),
            _MembersSection(c: c),
            CustomerSaveSection(
              title: '03 Customer',
              saving: c.saving,
              onSave: (details) async {
                final outcome = await c.save(details);
                if (!context.mounted) return null;
                switch (outcome) {
                  case YuvaSaved(:final quote):
                    await showQuoteSavedDialog(context, quote);
                    return null;
                  case YuvaSaveFailed(:final message):
                    return message;
                  case null:
                    return null;
                }
              },
            ),
          ],
        ),
      ),
      bottomNavigationBar: CalcBottomBar(child: _YuvaPremiumBar(c: c)),
    );
  }
}

// =============================================================================
// 01 Policy
// =============================================================================

class _PolicySection extends StatelessWidget {
  const _PolicySection({required this.c});
  final YuvaController c;

  @override
  Widget build(BuildContext context) {
    final f = c.form;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return CalcSection(
      title: '01 Policy',
      children: [
        FieldBlock(
          label: 'Cover',
          child: SegmentedChoice(
            options: yuvaCoverOptions.keys.toList(),
            labels: yuvaCoverOptions,
            value: f.coverType,
            onChanged: c.setCoverType,
          ),
        ),
        FieldBlock(
          label: 'Zone',
          notes: [FieldNote(yuvaZoneOptions[f.zoneType]!.$2)],
          child: SegmentedChoice(
            options: yuvaZoneOptions.keys.toList(),
            labels: {
              for (final e in yuvaZoneOptions.entries) e.key: e.value.$1,
            },
            value: f.zoneType,
            onChanged: (v) => c.edit((f) => f.zoneType = v, delayMs: 200),
          ),
        ),
        FieldBlock(
          label: 'Plan',
          notes: [
            FieldNote(
              f.planNote,
              warn: f.planType == 'platinum' && f.spouse == null,
            ),
          ],
          child: SegmentedChoice(
            options: yuvaPlanOptions.keys.toList(),
            labels: yuvaPlanOptions,
            value: f.planType,
            onChanged: c.setPlan,
          ),
        ),
        FieldBlock(
          label: 'Policy term',
          child: SegmentedChoice(
            options: yuvaTermOptions.keys.toList(),
            labels: yuvaTermOptions,
            value: f.term,
            onChanged: (v) => c.edit((f) => f.term = v),
          ),
        ),
        FieldBlock(
          label: 'Payment frequency',
          child: CalcDropdown(
            options:
                yuvaFrequencyOptions.entries
                    .map((e) => (e.key, e.value))
                    .toList(),
            value: f.paymentFrequency,
            onChanged: (v) => c.edit((f) => f.paymentFrequency = v),
          ),
        ),
        FieldBlock(
          label: 'Policy start date',
          notes: [
            if (f.endDateText.isNotEmpty) FieldNote('Ends ${f.endDateText}'),
          ],
          child: CalcDateField(
            value: f.startDate,
            first: today.subtract(const Duration(days: 365)),
            last: today.add(const Duration(days: 365)),
            onChanged: (v) => c.edit((f) => f.startDate = v),
          ),
        ),
        if (f.isFloater)
          FieldBlock(
            label: 'Sum insured (shared by all members)',
            child: _SumInsuredDropdown(
              value: f.sumInsured,
              onChanged: (v) => c.edit((f) => f.setSumInsured(v)),
            ),
          )
        else
          const FieldNote(
            "On individual cover each member's sum insured is chosen on "
            'their own card, under Members & riders.',
          ),
        if (f.maternityAvailable)
          FieldBlock(
            label: 'Enhanced maternity cover',
            notes: const [
              FieldNote(
                'Charged for BOTH husband and wife: the ledger shows the '
                'maternity premium twice, once on each, and the total '
                "includes both. The portal's own breakup prints it once. The "
                'doubled total is correct.',
                warn: true,
              ),
            ],
            child: CalcDropdown(
              options: [
                ('0', 'None'),
                for (final limit in yuvaMaternityLimits)
                  ('$limit', formatRupees(limit, decimals: 0)),
              ],
              value: '${f.maternityLimit}',
              onChanged: (v) => c.edit((f) => f.maternityLimit = int.parse(v)),
            ),
          ),
      ],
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
      for (final e in yuvaSumInsuredOptions.entries)
        ('${e.key}', formatRupees(e.key, decimals: 0)),
    ],
    value: '$value',
    onChanged: (v) => onChanged(int.parse(v)),
  );
}

// =============================================================================
// 02 Members & riders
// =============================================================================

class _MembersSection extends StatelessWidget {
  const _MembersSection({required this.c});
  final YuvaController c;

  @override
  Widget build(BuildContext context) {
    final f = c.form;
    final colors = context.colors;
    return CalcSection(
      title: '02 Members & riders',
      subtitle:
          'Riders are chosen per member. Everything starts off; tick what the '
          'customer asks for.',
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed:
                  f.canAddSpouse ? () => c.addMember(YuvaRole.spouse) : null,
              icon: const Icon(Icons.person_add_alt_1, size: 18),
              label: const Text('Add Spouse'),
            ),
            OutlinedButton.icon(
              onPressed:
                  f.canAddChild ? () => c.addMember(YuvaRole.child) : null,
              icon: const Icon(Icons.child_care, size: 18),
              label: const Text('Add Child'),
            ),
          ],
        ),
        FieldNote(f.memberNote),
        if (f.rosterError != null) FieldNote(f.rosterError!, error: true),
        if (c.toast != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              c.toast!,
              style: TextStyle(
                color: colors.success,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        const SizedBox(height: 12),
        if (f.members.length > 1) ...[
          FieldLabel('Tick for everyone'),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final (code, label) in yuvaRiders)
                _RiderColumnChip(c: c, code: code, label: label),
            ],
          ),
          const SizedBox(height: 12),
        ],
        for (final m in f.members) _MemberCard(c: c, m: m),
      ],
    );
  }
}

class _RiderColumnChip extends StatelessWidget {
  const _RiderColumnChip({
    required this.c,
    required this.code,
    required this.label,
  });
  final YuvaController c;
  final String code;
  final String label;

  @override
  Widget build(BuildContext context) {
    final state = c.form.columnState(code);
    final able = c.form.eligibleFor(code).isNotEmpty;
    return FilterChip(
      label: Text(state == 'partial' ? '$label (some)' : label),
      selected: state != 'off',
      onSelected: able ? (_) => c.edit((f) => f.toggleRiderColumn(code)) : null,
    );
  }
}

class _MemberCard extends StatelessWidget {
  const _MemberCard({required this.c, required this.m});
  final YuvaController c;
  final YuvaMember m;

  @override
  Widget build(BuildContext context) {
    final f = c.form;
    final colors = context.colors;
    final check = f.memberCheck(m);
    final folded = c.collapsed.contains(m.uid);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final header = Row(
      children: [
        Expanded(
          child: Text(
            f.memberTitle(m),
            style: TextStyle(
              color: colors.textMain,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (m.role != YuvaRole.proposer)
          IconButton(
            tooltip: 'Remove ${f.memberName(m)}',
            icon: Icon(Icons.delete_outline, color: colors.danger),
            onPressed: () => c.removeMember(m),
          ),
        IconButton(
          tooltip: folded ? 'Edit' : 'Fold',
          icon: Icon(folded ? Icons.expand_more : Icons.expand_less),
          onPressed: () => folded ? c.expandMember(m) : c.finishMember(m),
        ),
      ],
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 4, 6, 12),
      decoration: BoxDecoration(
        color: colors.bgSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: check.ok ? colors.border : colors.warning),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            if (folded)
              InkWell(
                onTap: () => c.expandMember(m),
                child: Padding(
                  padding: const EdgeInsets.only(right: 8, bottom: 4),
                  child: Text(
                    f.summary(m),
                    style: TextStyle(color: colors.textSecondary),
                  ),
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ..._entry(f, check, today),
                    if (!f.isFloater)
                      FieldBlock(
                        label: 'Sum insured',
                        child: _SumInsuredDropdown(
                          value: m.sumInsured,
                          onChanged:
                              (v) => c.edit((f) => f.setMemberSumInsured(m, v)),
                        ),
                      ),
                    if (f.hasHealthAnswers(m)) ..._health(f, check),
                    const SizedBox(height: 8),
                    const FieldLabel('Riders'),
                    for (final (code, label) in yuvaRiders)
                      _riderTile(context, f, code, label),
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: check.ok ? () => c.finishMember(m) : null,
                        child: const Text('Done'),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> _entry(YuvaForm f, MemberCheck check, DateTime today) => [
    FieldBlock(
      label: 'Enter by',
      child: SegmentedChoice(
        options: const ['age', 'dob'],
        labels: const {'age': 'Age', 'dob': 'Date of birth'},
        value: m.entryMode,
        onChanged: (v) => c.edit((_) => m.entryMode = v),
      ),
    ),
    FieldBlock(
      label: m.entryMode == 'age' ? 'Age (years)' : 'Date of birth',
      required: true,
      notes: [
        if (f.ageNote(m).isNotEmpty) FieldNote(f.ageNote(m)),
        if (check.ageError != null) FieldNote(check.ageError!, error: true),
      ],
      child:
          m.entryMode == 'age'
              ? CalcTextField(
                key: ValueKey('${m.uid}-age'),
                value: m.age,
                hint:
                    m.role == YuvaRole.child
                        ? '1 to $yuvaChildMaxAge'
                        : '${yuvaAdultAges.$1} to ${yuvaAdultAges.$2}',
                numeric: true,
                decimal: false,
                error: check.badAge && m.age.trim().isNotEmpty,
                onChanged: (v) => c.edit((_) => m.age = v, delayMs: 400),
              )
              : CalcDateField(
                key: ValueKey('${m.uid}-dob'),
                value: m.dob,
                first: DateTime(today.year - 60),
                last: today,
                error: check.badAge && m.dob.isNotEmpty,
                onChanged: (v) => c.edit((_) => m.dob = v),
              ),
    ),
  ];

  List<Widget> _health(YuvaForm f, MemberCheck check) => [
    FieldBlock(
      label: 'Blood pressure',
      child: SegmentedChoice(
        options: yuvaBpOptions.keys.toList(),
        labels: yuvaBpOptions,
        value: m.bpBand,
        onChanged: (v) => c.edit((_) => m.bpBand = v),
      ),
    ),
    FieldBlock(
      label: 'HbA1c',
      child: SegmentedChoice(
        options: yuvaHba1cOptions.keys.toList(),
        labels: yuvaHba1cOptions,
        value: m.hba1c,
        onChanged: (v) => c.edit((_) => m.hba1c = v),
      ),
    ),
    FieldRow(
      children: [
        FieldBlock(
          label: 'Height (cm)',
          child: CalcTextField(
            key: ValueKey('${m.uid}-height'),
            value: m.height?.toString() ?? '',
            numeric: true,
            decimal: false,
            error: check.badHeight,
            onChanged:
                (v) => c.edit((_) => m.height = int.tryParse(v), delayMs: 400),
          ),
        ),
        FieldBlock(
          label: 'Weight (kg)',
          child: CalcTextField(
            key: ValueKey('${m.uid}-weight'),
            value: m.weight?.toString() ?? '',
            numeric: true,
            decimal: false,
            error: check.badWeight,
            onChanged:
                (v) => c.edit((_) => m.weight = int.tryParse(v), delayMs: 400),
          ),
        ),
      ],
    ),
    FieldNote(
      check.sizeError ?? f.bmiText(m) ?? '',
      error: check.sizeError != null,
    ),
    FieldBlock(
      label: 'Hospitalised in the last 3 years?',
      child: SegmentedChoice(
        options: const ['no', 'yes'],
        labels: const {'no': 'No', 'yes': 'Yes'},
        value: m.hospitalised ? 'yes' : 'no',
        onChanged: (v) => c.edit((_) => m.hospitalised = v == 'yes'),
      ),
    ),
  ];

  Widget _riderTile(
    BuildContext context,
    YuvaForm f,
    String code,
    String label,
  ) {
    final colors = context.colors;
    final why = f.riderUnavailable(m, code);
    final price = c.riderPrice(m, code);
    return CheckboxListTile(
      value: m.riders.contains(code),
      dense: true,
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      title: Text(
        label,
        style: TextStyle(
          color: why == null ? colors.textMain : colors.textMuted,
          fontSize: 14,
        ),
      ),
      subtitle:
          why != null
              ? Text(why, style: TextStyle(color: colors.textMuted))
              : null,
      secondary:
          price.isEmpty
              ? null
              : Text(
                price,
                style: TextStyle(
                  color: colors.textMain,
                  fontWeight: FontWeight.w600,
                ),
              ),
      onChanged:
          why != null
              ? null
              : (v) => c.edit((f) => f.setRider(m, code, v ?? false)),
    );
  }
}

// =============================================================================
// Premium bar and ledger
// =============================================================================

/// `fmtInstalment`: rupees, rounded half-up to the paisa, paise shown only
/// when there are some. The server sends the instalment as a decimal string.
String formatInstalment(Object? value) {
  final parts = '$value'.trim().split('.');
  final rupeesPart = int.tryParse(parts[0].isEmpty ? '0' : parts[0]) ?? 0;
  final fraction = parts.length > 1 ? '${parts[1]}000' : '000';
  var paise = rupeesPart * 100 + int.parse(fraction.substring(0, 2));
  if (int.parse(fraction[2]) >= 5) paise += 1;
  final rest = paise % 100;
  final shown = formatRupees(paise ~/ 100, decimals: 0);
  return rest == 0 ? shown : '$shown.${rest.toString().padLeft(2, '0')}';
}

/// `paymentSentence`
String paymentSentence(Map<String, dynamic> r) {
  final count = (r['instalments_in_first_year'] as num?)?.toInt() ?? 1;
  final each = formatInstalment(r['first_year_instalment_amount']);
  final word =
      const {
        1: 'yearly',
        2: 'half-yearly',
        4: 'quarterly',
        12: 'monthly',
      }[count] ??
      'scheduled';
  if (count == 1 && r['term_years'] == 1) return 'One yearly payment of $each.';
  return '$count $word payment${count > 1 ? 's' : ''} of $each, all in the '
      'first year.';
}

class _YuvaPremiumBar extends StatelessWidget {
  const _YuvaPremiumBar({required this.c});
  final YuvaController c;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final r = c.result;
    final status =
        c.pending
            ? 'Calculating…'
            : r != null
            ? c.form.totalLabel
            : c.error.isNotEmpty
            ? c.error
            : c.message.isNotEmpty
            ? c.message
            : 'Enter details to see the premium';

    return Material(
      color: colors.bgCard,
      child: InkWell(
        onTap: r == null ? null : () => _showLedger(context, c),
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
                            c.error.isNotEmpty && r == null
                                ? colors.danger
                                : r == null && c.message.isNotEmpty
                                ? colors.warning
                                : colors.textMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      r == null
                          ? '₹ —'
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
                    if (r != null)
                      Text(
                        paymentSentence(r),
                        style: TextStyle(
                          color: colors.textSecondary,
                          fontSize: 12,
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
                  onPressed: () => _showLedger(context, c),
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

Future<void> _showLedger(BuildContext context, YuvaController c) {
  final colors = context.colors;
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
                    'Premium breakup',
                    style: TextStyle(
                      color: colors.textMain,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...ledgerLines(c.result!, c.form.term, colors),
                ],
              ),
        ),
  );
}

/// `ledgerHtml`: each member's lines grouped by policy year, the floater
/// discount pooled into one "Policy" line, GST exempt, then the total.
List<Widget> ledgerLines(
  Map<String, dynamic> r,
  String term,
  AppColors colors,
) {
  Widget heading(String text, {double top = 14}) => Padding(
    padding: EdgeInsets.only(top: top, bottom: 4),
    child: Text(
      text,
      style: TextStyle(
        color: colors.textMain,
        fontSize: 14,
        fontWeight: FontWeight.w700,
      ),
    ),
  );

  Widget year(String text) => Padding(
    padding: const EdgeInsets.only(top: 6, bottom: 2),
    child: Text(
      text.toUpperCase(),
      style: TextStyle(
        color: colors.textMuted,
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.5,
      ),
    ),
  );

  Widget row(String label, String value, {bool minus = false, String? tag}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(
              child: Text.rich(
                TextSpan(
                  text: label,
                  children: [
                    if (tag != null)
                      TextSpan(
                        text: '  $tag',
                        style: TextStyle(color: colors.textMuted, fontSize: 12),
                      ),
                  ],
                ),
                style: TextStyle(color: colors.textSecondary, fontSize: 13.5),
              ),
            ),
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

  String lineLabel(Map line) {
    if (line['code'] == 'long_term_discount' &&
        yuvaLongTermPercent[term] != null) {
      return 'Long-term discount (${yuvaLongTermPercent[term]} of basic, '
          'once a year)';
    }
    return '${line['label']}';
  }

  String yearHeading(Object? years) {
    if (years is! List || years.length != 2) return '';
    return years[0] == years[1]
        ? 'Year ${years[0]}'
        : 'Years ${years[0]}-${years[1]}';
  }

  final out = <Widget>[];
  final breakdown = (r['breakdown']?['members'] as List?) ?? const [];
  final labels = (r['members'] as List?) ?? const [];
  num floater = 0;
  var floaterLabel = '';

  for (var i = 0; i < breakdown.length; i++) {
    final member = breakdown[i] as Map;
    final label =
        i < labels.length && labels[i] is Map
            ? '${(labels[i] as Map)['label'] ?? member['role']}'
            : '${member['role']}';
    out.add(heading(label, top: i == 0 ? 4 : 14));
    String? lastYear;
    for (final line in (member['lines'] as List? ?? const [])) {
      if (line is! Map) continue;
      final amount = line['amount'] as num? ?? 0;
      final times = line['times'] as num? ?? 1;
      if (line['code'] == 'floater_discount') {
        floater += amount * times;
        floaterLabel = '${line['label']}';
        continue;
      }
      final y = yearHeading(line['policy_years']);
      if (y.isNotEmpty && y != lastYear) out.add(year(y));
      lastYear = y;
      final minus = line['kind'] == 'discount';
      out.add(
        row(
          lineLabel(line),
          '${minus ? '−' : ''}${formatRupees(amount, decimals: 0)}',
          minus: minus,
          tag: times > 1 ? 'x$times' : null,
        ),
      );
    }
  }
  if (floater != 0) {
    out
      ..add(heading('Policy'))
      ..add(
        row(
          floaterLabel,
          '−${formatRupees(floater, decimals: 0)}',
          minus: true,
          tag: 'whole term',
        ),
      );
  }
  out
    ..add(const SizedBox(height: 8))
    ..add(row('GST — Exempt', formatRupees(0, decimals: 0)))
    ..add(Divider(color: colors.border, height: 20))
    ..add(
      Row(
        children: [
          Expanded(
            child: Text(
              'Total premium',
              style: TextStyle(
                color: colors.textMain,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Text(
            formatRupees(r['total_premium'] as num? ?? 0, decimals: 0),
            style: TextStyle(
              color: colors.textMain,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    )
    ..add(const SizedBox(height: 6))
    ..add(
      Text(
        paymentSentence(r),
        style: TextStyle(color: colors.textSecondary, fontSize: 12.5),
      ),
    );
  return out;
}
