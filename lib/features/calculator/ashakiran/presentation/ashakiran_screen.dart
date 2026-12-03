import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/app_colors.dart';
import '../../data/calculator_repository.dart';
import '../../presentation/widgets/calc_fields.dart';
import '../../presentation/widgets/customer_save_section.dart';
import '../domain/ashakiran_form.dart';
import '../domain/ashakiran_result.dart';
import 'ashakiran_controller.dart';

/// New India Asha Kiran: the web page's single scroll on a phone.
///
/// 01 Policy details -> 02 Who is covered (with each member's riders, as the
/// server offers them) -> 03 Policy riders -> 04 Customer details. The
/// estimate is the server's, shown in the bar at the bottom (the page's
/// mobile bar); tapping it opens the live estimate and the full breakup.
class AshakiranScreen extends StatelessWidget {
  const AshakiranScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create:
          (context) => AshakiranController(
            repository: context.read<CalculatorRepository>(),
          ),
      child: const _AshakiranView(),
    );
  }
}

class _AshakiranView extends StatelessWidget {
  const _AshakiranView();

  @override
  Widget build(BuildContext context) {
    final c = context.watch<AshakiranController>();
    final colors = context.colors;
    return Scaffold(
      backgroundColor: colors.bgMain,
      appBar: AppBar(title: const Text('New India Asha Kiran')),
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                'For families with a girl child: one zone and sum insured for '
                'everyone. The proposer is priced from the primary member '
                'table, everyone else from the additional member table, each '
                'at their age on the policy start date.',
                style: TextStyle(color: colors.textMuted, fontSize: 12.5),
              ),
            ),
            _PolicySection(c: c),
            _MembersSection(c: c),
            _PolicyRidersSection(c: c),
            CustomerSaveSection(
              title: '04 Customer details',
              saving: c.saving,
              onSave: (details) async {
                final outcome = await c.save(details);
                if (!context.mounted) return null;
                switch (outcome) {
                  case AshakiranSaved(:final quote):
                    await showQuoteSavedDialog(context, quote);
                    return null;
                  case AshakiranSaveFailed(:final message):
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
  final AshakiranController c;

  @override
  Widget build(BuildContext context) {
    final f = c.form;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return CalcSection(
      title: '01 Policy details',
      children: [
        FieldBlock(
          label: 'Zone',
          child: CalcDropdown(
            options: AshakiranConfig.zones,
            value: f.zone,
            onChanged: (v) => c.edit((f) => f.zone = v),
          ),
        ),
        FieldBlock(
          label: 'Sum insured (shared by all members)',
          child: CalcDropdown(
            options: AshakiranConfig.sumInsuredOptions,
            value: f.sumInsured,
            onChanged: (v) => c.edit((f) => f.sumInsured = v),
          ),
        ),
        FieldBlock(
          label: 'Policy start date',
          child: CalcDateField(
            value: f.policyStartDate,
            first: today.subtract(const Duration(days: 365)),
            last: today.add(const Duration(days: 365)),
            onChanged: (v) => c.edit((f) => f.setPolicyStartDate(v)),
          ),
        ),
        const FieldBlock(label: 'Policy term', child: Text('1 year')),
      ],
    );
  }
}

// =============================================================================
// 02 Who is covered
// =============================================================================

class _Badge extends StatelessWidget {
  const _Badge(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: colors.primary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: colors.primary,
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _MembersSection extends StatelessWidget {
  const _MembersSection({required this.c});
  final AshakiranController c;

  @override
  Widget build(BuildContext context) {
    final f = c.form;
    return CalcSection(
      title: '02 Who is covered',
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: _Badge(f.memberCountText),
        ),
        FieldNote(
          'Asha Kiran needs at least one girl child (a Daughter, gender '
          'Female). The two eldest girl children get 50% off their own '
          "premium. Riders are priced on each member's premium before that "
          'discount. Ages up to 65.',
        ),
        const SizedBox(height: 12),
        for (final m in f.members) _MemberCard(c: c, m: m),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: f.isFull ? null : c.addMember,
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Add another member'),
          ),
        ),
        FieldNote(f.memberLimitText),
        const FieldNote(
          'The oldest member is priced on the primary member rate.',
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

/// A drop-down whose options can be greyed out (the relationship list's
/// disabled Spouse / Daughter). The shared [CalcDropdown] has no such option.
class _RelationshipDropdown extends StatelessWidget {
  const _RelationshipDropdown({required this.c, required this.m});
  final AshakiranController c;
  final AshakiranMember m;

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
        for (final (value, label) in AshakiranConfig.relationships)
          DropdownMenuItem(
            value: value,
            enabled: c.form.relationshipEnabled(m, value),
            child: Text(
              label,
              style: TextStyle(
                color:
                    c.form.relationshipEnabled(m, value)
                        ? colors.textMain
                        : colors.textMuted,
              ),
            ),
          ),
      ],
      onChanged: (v) {
        if (v != null) c.edit((f) => f.setRelationship(m, v));
      },
    );
  }
}

class _MemberCard extends StatelessWidget {
  const _MemberCard({required this.c, required this.m});
  final AshakiranController c;
  final AshakiranMember m;

  @override
  Widget build(BuildContext context) {
    final f = c.form;
    final colors = context.colors;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final title = f.memberTitle(m);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 6, 6, 4),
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
                Flexible(
                  child: Text(
                    title,
                    style: TextStyle(
                      color: colors.textMain,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (c.primaryUid == m.uid) ...[
                  const SizedBox(width: 8),
                  const _Badge('Primary member rate'),
                ],
                const Spacer(),
                if (!m.isProposer)
                  IconButton(
                    tooltip: 'Remove ${title.toLowerCase()}',
                    icon: Icon(Icons.close, color: colors.danger),
                    onPressed: () => c.removeMember(m),
                  )
                else
                  const SizedBox(height: 48),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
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
                            : _RelationshipDropdown(c: c, m: m),
                  ),
                  FieldBlock(
                    label: 'Name (optional)',
                    child: CalcTextField(
                      key: ValueKey('${m.uid}-name'),
                      value: m.name,
                      textCapitalization: TextCapitalization.words,
                      onChanged: (v) => c.edit((_) => m.name = v),
                    ),
                  ),
                  FieldBlock(
                    label: 'Date of birth',
                    child: CalcDateField(
                      key: ValueKey('${m.uid}-dob'),
                      value: m.dob,
                      first: DateTime(today.year - 100),
                      last: today,
                      onChanged: (v) => c.edit((f) => f.setDob(m, v)),
                    ),
                  ),
                  FieldBlock(
                    label: 'Age on policy start',
                    child: CalcTextField(
                      key: ValueKey('${m.uid}-age'),
                      value: m.age,
                      hint: '0 to 65',
                      numeric: true,
                      decimal: false,
                      onChanged: (v) => c.edit((f) => f.setAge(m, v)),
                    ),
                  ),
                  FieldBlock(
                    label: 'Gender',
                    child: CalcDropdown(
                      key: ValueKey('${m.uid}-gender'),
                      options: ashakiranGenders,
                      value: m.gender,
                      onChanged: (v) => c.edit((_) => m.gender = v),
                    ),
                  ),
                  if (c.showsRiders(m)) _RidersBox(c: c, m: m),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The member's riders: only those the server says this member can take,
/// each with its amount for the year (`renderRiders` / `fillRiderList`).
class _RidersBox extends StatelessWidget {
  const _RidersBox({required this.c, required this.m});
  final AshakiranController c;
  final AshakiranMember m;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final options = c.riderOptions[m.uid] ?? const [];
    final note = c.riderNotes[m.uid];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text.rich(
            TextSpan(
              text: 'Riders',
              children: [
                TextSpan(
                  text: ' · amounts for 1 year',
                  style: TextStyle(
                    color: colors.textMuted,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ],
            ),
            style: TextStyle(
              color: colors.textSecondary,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          for (final o in options)
            CheckboxListTile(
              key: ValueKey('${m.uid}-rider-${o['code']}'),
              value: m.riders.contains(o['code']),
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(
                '${o['label']}',
                style: TextStyle(color: colors.textMain, fontSize: 14),
              ),
              subtitle:
                  '${o['note'] ?? ''}'.isEmpty
                      ? null
                      : Text(
                        '${o['note']}',
                        style: TextStyle(color: colors.textMuted),
                      ),
              secondary: Text(
                ashakiranMoney(o['amount']),
                style: TextStyle(
                  color: colors.textMain,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onChanged: (v) => c.setRider(m, '${o['code']}', v ?? false),
            ),
          if (note != null) FieldNote(note, warn: true),
        ],
      ),
    );
  }
}

// =============================================================================
// 03 Policy riders
// =============================================================================

class _PolicyRidersSection extends StatelessWidget {
  const _PolicyRidersSection({required this.c});
  final AshakiranController c;

  @override
  Widget build(BuildContext context) {
    final f = c.form;
    return CalcSection(
      title: '03 Policy riders',
      children: [
        FieldBlock(
          label: 'Cataract cover (Optional Cover I)',
          notes: [
            if (!f.cataractOffered) FieldNote(f.cataractReason),
            if (c.cataractAmount != null) FieldNote(c.cataractAmount!),
            if (c.cataractNote.isNotEmpty)
              FieldNote(c.cataractNote, warn: true),
          ],
          child: CalcDropdown(
            options: const [('no', 'No'), ('yes', 'Yes')],
            value: f.cataractCover,
            enabled: f.cataractOffered,
            onChanged: c.setCataract,
          ),
        ),
        const FieldNote(
          'One choice for the whole family: every member is priced at their '
          'own age, and the amounts are added up. No girl child discount on '
          'it.',
        ),
        const SizedBox(height: 10),
      ],
    );
  }
}

// =============================================================================
// The estimate: the page's mobile bar, and its estimate panel as a sheet
// =============================================================================

class _PremiumBar extends StatelessWidget {
  const _PremiumBar({required this.c});
  final AshakiranController c;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final r = c.result;
    final status =
        c.flash ??
        (c.pending
            ? 'Updating…'
            : c.error.isNotEmpty
            ? c.error
            : r != null
            ? estimateCaption(r)
            : 'Total premium');
    final statusColor =
        c.flash != null
            ? colors.warning
            : !c.pending && c.error.isNotEmpty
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
                      r == null ? '—' : ashakiranMoney(r['total_premium']),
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
              else if (c.error.isNotEmpty && c.form.blockingProblem == null)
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

Future<void> _showEstimate(BuildContext context, AshakiranController c) {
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
          initialChildSize: 0.7,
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
                  const SizedBox(height: 8),
                  Text(
                    ashakiranMoney(r['total_premium']),
                    style: TextStyle(
                      color: colors.textMain,
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    estimateCaption(r),
                    style: TextStyle(color: colors.textMuted, fontSize: 12.5),
                  ),
                  const SizedBox(height: 10),
                  for (final line in estimateLines(r)) _lineRow(line, colors),
                  const SizedBox(height: 6),
                  Theme(
                    data: Theme.of(
                      context,
                    ).copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      childrenPadding: EdgeInsets.zero,
                      title: Text(
                        'Full breakup',
                        style: TextStyle(
                          color: colors.textMain,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      children: [
                        for (final line in breakupLines(r))
                          _lineRow(line, colors),
                      ],
                    ),
                  ),
                ],
              ),
        ),
  );
}

Widget _lineRow(AshakiranLine line, AppColors colors) {
  final strong = line.kind == 'subtotal' || line.kind == 'total';
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            line.label,
            style: TextStyle(
              color: strong ? colors.textMain : colors.textSecondary,
              fontSize: 13.5,
              fontWeight: strong ? FontWeight.w700 : FontWeight.w400,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Text(
          line.amount,
          style: TextStyle(
            color: line.isDiscount ? colors.success : colors.textMain,
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );
}
