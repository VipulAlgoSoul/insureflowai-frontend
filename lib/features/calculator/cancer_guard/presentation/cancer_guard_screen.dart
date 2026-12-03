import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/format/money.dart';
import '../../../../core/theme/app_colors.dart';
import '../../data/calculator_repository.dart';
import '../../presentation/widgets/calc_fields.dart';
import '../../presentation/widgets/customer_save_section.dart';
import '../domain/cancer_guard_form.dart';
import 'cancer_guard_controller.dart';

/// New India Cancer Guard: the web page's single card on a phone.
///
/// 01 Policy -> Riders (once priced) -> 02 Customer. The premium is fetched
/// from the server as the form changes and shown in the bar at the bottom;
/// tapping it opens the server's breakup.
class CancerGuardScreen extends StatelessWidget {
  const CancerGuardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create:
          (context) => CancerGuardController(
            repository: context.read<CalculatorRepository>(),
          ),
      child: const _CancerGuardView(),
    );
  }
}

class _CancerGuardView extends StatelessWidget {
  const _CancerGuardView();

  @override
  Widget build(BuildContext context) {
    final c = context.watch<CancerGuardController>();
    final colors = context.colors;
    final options = c.result?['rider_options'];
    final riderOptions =
        options is List ? options.whereType<Map>().toList() : const <Map>[];
    return Scaffold(
      backgroundColor: colors.bgMain,
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Cancer Guard'),
            Text(
              'New India Cancer Guard — Premium Calculator',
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
            if (riderOptions.isNotEmpty)
              _RidersSection(c: c, options: riderOptions),
            // `calcNotice`: a rider the server unticked, or why it refused.
            if (c.ridersNote.isNotEmpty)
              NoticeBanner(
                text: c.ridersNote,
                color: colors.warning,
                icon: Icons.warning_amber_rounded,
              ),
            if (c.error.isNotEmpty && !c.pending)
              NoticeBanner(
                text: c.error,
                color: colors.danger,
                icon: Icons.error_outline,
              ),
            CustomerSaveSection(
              title: '02 Customer Information',
              saving: c.saving,
              enabled: c.result != null,
              disabledReason: 'Calculate the premium first.',
              onSave: (details) async {
                final outcome = await c.save(details);
                if (!context.mounted) return null;
                switch (outcome) {
                  case CancerGuardSaved(:final quote):
                    await showQuoteSavedDialog(context, quote);
                    return null;
                  case CancerGuardSaveFailed(:final message):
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
// 01 Policy
// =============================================================================

class _PolicySection extends StatelessWidget {
  const _PolicySection({required this.c});
  final CancerGuardController c;

  @override
  Widget build(BuildContext context) {
    final f = c.form;
    final colors = context.colors;
    final today = f.today();
    return CalcSection(
      title: '01 Policy',
      children: [
        FieldBlock(
          label: 'Policy Start Date',
          required: true,
          child: CalcDateField(
            key: const ValueKey('cg-start'),
            value: f.policyStartDate,
            first: DateTime(today.year - 1, today.month, today.day),
            last: DateTime(today.year + 1, today.month, today.day),
            onChanged: (v) => c.edit((f) => f.policyStartDate = v),
          ),
        ),
        FieldBlock(
          label: 'Date of Birth',
          required: true,
          notes: [if (f.ageText.isNotEmpty) FieldNote(f.ageText)],
          child: CalcDateField(
            key: const ValueKey('cg-dob'),
            value: f.dob,
            first: DateTime(1900),
            last: today,
            onChanged: (v) => c.edit((f) => f.dob = v),
          ),
        ),
        FieldBlock(
          label: 'Gender',
          required: true,
          child: SegmentedChoice(
            options: [for (final (v, _) in cancerGuardGenders) v],
            labels: {for (final (v, l) in cancerGuardGenders) v: l},
            value: f.gender,
            onChanged: (v) => c.edit((f) => f.gender = v),
          ),
        ),
        FieldBlock(
          label: 'Tobacco use',
          required: true,
          child: CalcDropdown(
            options: cancerGuardCategories,
            value: f.category,
            onChanged: (v) => c.edit((f) => f.category = v),
          ),
        ),
        FieldBlock(
          label: 'Sum Insured',
          required: true,
          notes: [if (f.siNotice.isNotEmpty) FieldNote(f.siNotice, warn: true)],
          child: _SumInsuredSelect(
            options: f.sumInsuredOptions,
            value: f.sumInsured,
            onChanged: (v) => c.edit((f) => f.chooseSumInsured(v)),
          ),
        ),
        CheckboxListTile(
          key: const ValueKey('cg-renewal'),
          value: f.isRenewal,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(
            'Renewing an existing Cancer Guard policy',
            style: TextStyle(color: colors.textMain, fontSize: 14),
          ),
          onChanged: (v) => c.edit((f) => f.isRenewal = v ?? false),
        ),
        const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: FieldNote(
            "A renewal keeps the policy's sum insured; the entry-age and sum "
            'insured limits for new policies do not apply.',
          ),
        ),
      ],
    );
  }
}

/// The page's sum insured select: "Choose a sum insured", then each sum
/// insured, greyed out (and unselectable) when the entry age does not allow
/// it. [CalcDropdown] cannot disable single items, hence this.
class _SumInsuredSelect extends StatelessWidget {
  const _SumInsuredSelect({
    required this.options,
    required this.value,
    required this.onChanged,
  });

  final List<SumInsuredOption> options;
  final int? value;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final selected = value == null ? '' : '$value';
    return DropdownButtonFormField<String>(
      key: ValueKey('cg-si-$selected'),
      value: selected,
      isExpanded: true,
      dropdownColor: colors.bgCard,
      style: TextStyle(color: colors.textMain, fontSize: 15),
      decoration: const InputDecoration(isDense: true),
      items: [
        DropdownMenuItem(
          value: '',
          child: Text(
            'Choose a sum insured',
            style: TextStyle(color: colors.textMuted),
          ),
        ),
        for (final o in options)
          DropdownMenuItem(
            value: '${o.value}',
            enabled: !o.disabled,
            child: Text(
              o.label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: o.disabled ? colors.textMuted : colors.textMain,
              ),
            ),
          ),
      ],
      onChanged: (v) {
        if (v == null) return;
        onChanged(v.isEmpty ? null : int.parse(v));
      },
    );
  }
}

// =============================================================================
// Riders (`renderRiders`)
// =============================================================================

class _RidersSection extends StatelessWidget {
  const _RidersSection({required this.c, required this.options});
  final CancerGuardController c;
  final List<Map> options;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return CalcSection(
      title: 'Riders',
      children: [
        for (final o in options)
          CheckboxListTile(
            key: ValueKey('cg-rider-${o['code']}'),
            value: c.form.chosenRiders.contains(o['code']),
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
              formatRupees(o['amount'] as num? ?? 0, decimals: 0),
              style: TextStyle(
                color: colors.textMain,
                fontWeight: FontWeight.w600,
              ),
            ),
            onChanged: (v) => c.setRider('${o['code']}', v ?? false),
          ),
        const SizedBox(height: 6),
      ],
    );
  }
}

// =============================================================================
// Premium bar and breakup (`renderBreakup`)
// =============================================================================

class _PremiumBar extends StatelessWidget {
  const _PremiumBar({required this.c});
  final CancerGuardController c;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final r = c.result;
    final status =
        c.pending
            ? 'Calculating…'
            : r != null
            ? 'Total premium (one year)'
            : c.error.isNotEmpty
            ? c.error
            : c.message.isNotEmpty
            ? c.message
            : 'Enter details to see the premium';

    return Material(
      color: colors.bgCard,
      child: InkWell(
        onTap: r == null ? null : () => _showBreakup(context, r),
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
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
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
                  onPressed: () => _showBreakup(context, r),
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

Future<void> _showBreakup(BuildContext context, Map<String, dynamic> r) {
  final colors = context.colors;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: colors.bgCard,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder:
        (_) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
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
                ...breakupLines(r, colors),
              ],
            ),
          ),
        ),
  );
}

/// `renderBreakup`: the server's lines in its order, the total in bold.
List<Widget> breakupLines(Map<String, dynamic> r, AppColors colors) {
  final lines = r['breakup'];
  if (lines is! List) return const [];
  final out = <Widget>[];
  for (final line in lines.whereType<Map>()) {
    final total = line['kind'] == 'total';
    if (total) out.add(Divider(color: colors.border, height: 16));
    out.add(
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            Expanded(
              child: Text(
                '${line['label']}',
                style: TextStyle(
                  color: total ? colors.textMain : colors.textSecondary,
                  fontSize: total ? 15 : 13.5,
                  fontWeight: total ? FontWeight.w700 : FontWeight.w400,
                ),
              ),
            ),
            Text(
              formatRupees(line['amount'] as num? ?? 0, decimals: 0),
              style: TextStyle(
                color: colors.textMain,
                fontSize: total ? 18 : 13.5,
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
