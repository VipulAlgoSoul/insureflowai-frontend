import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/format/money.dart';
import '../../../../core/theme/app_colors.dart';
import '../../data/calculator_repository.dart';
import '../../presentation/widgets/calc_fields.dart';
import '../../presentation/widgets/customer_save_section.dart';
import '../domain/misc_config.dart';
import '../domain/misc_form.dart';
import 'misc_controller.dart';

/// The Miscellaneous Vehicle calculator: the web page's wizard on a phone.
///
/// Six steps (the ones the cover skips are left out), then the customer panel
/// with the premium ledger and Save. The server prices every change; the bar
/// at the bottom shows the total and opens the detailed breakup.
class MiscVehicleScreen extends StatelessWidget {
  const MiscVehicleScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create:
          (context) =>
              MiscController(repository: context.read<CalculatorRepository>()),
      child: const _MiscView(),
    );
  }
}

class _MiscView extends StatelessWidget {
  const _MiscView();

  @override
  Widget build(BuildContext context) {
    final c = context.watch<MiscController>();
    final colors = context.colors;
    final steps = c.activeSteps;
    final subtitle =
        c.view == MiscView.finish
            ? 'Customer & save'
            : 'Step ${c.stepPlace} of ${steps.length} · '
                '${miscStepTitles[c.step - 1]}';

    return PopScope(
      canPop: !c.saving && !c.canGoBack,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !c.saving && c.canGoBack) c.back();
      },
      child: Scaffold(
        backgroundColor: colors.bgMain,
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Miscellaneous Vehicle',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
              Text(
                subtitle,
                style: TextStyle(fontSize: 12, color: colors.textMuted),
              ),
            ],
          ),
        ),
        body: Column(
          children: [
            if (c.view == MiscView.inputs) _StepTracker(c: c),
            Expanded(
              child: GestureDetector(
                onTap: () => FocusScope.of(context).unfocus(),
                behavior: HitTestBehavior.translucent,
                child: ListView(
                  key: ValueKey('${c.view}-${c.step}'),
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  children: [
                    _ComplexityToggle(c: c),
                    if (c.advancedNotice != null)
                      NoticeBanner(
                        text: c.advancedNotice!,
                        color: colors.warning,
                        onDismiss: c.dismissAdvancedNotice,
                      ),
                    if (c.view == MiscView.inputs)
                      _MiscStep(c: c)
                    else
                      _FinishView(c: c),
                  ],
                ),
              ),
            ),
            CalcBottomBar(inline: true, child: _PremiumBar(c: c)),
            if (c.view == MiscView.inputs) _WizardActions(c: c),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// Chrome: Basic/Advanced, step dots, Back/Next
// =============================================================================

class _ComplexityToggle extends StatelessWidget {
  const _ComplexityToggle({required this.c});
  final MiscController c;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SegmentedChoice(
        options: const ['basic', 'advanced'],
        labels: const {'basic': 'Basic', 'advanced': 'Advanced'},
        icons: const {'basic': Icons.bolt, 'advanced': Icons.tune},
        value: c.form.advanced ? 'advanced' : 'basic',
        onChanged: (v) => c.setAdvanced(v == 'advanced'),
      ),
    );
  }
}

class _StepTracker extends StatelessWidget {
  const _StepTracker({required this.c});
  final MiscController c;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final steps = c.activeSteps;
    return Container(
      color: colors.bgNav,
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      child: Row(
        children: [
          for (var i = 0; i < steps.length; i++) ...[
            if (i > 0)
              Expanded(
                child: Container(
                  height: 2,
                  color: steps[i] <= c.step ? colors.primary : colors.border,
                ),
              ),
            _StepDot(
              place: i + 1,
              title: miscStepTitles[steps[i] - 1],
              active: steps[i] == c.step,
              done: steps[i] < c.step,
              onTap: () => c.jumpTo(steps[i]),
            ),
          ],
        ],
      ),
    );
  }
}

class _StepDot extends StatelessWidget {
  const _StepDot({
    required this.place,
    required this.title,
    required this.active,
    required this.done,
    required this.onTap,
  });

  final int place;
  final String title;
  final bool active;
  final bool done;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      button: true,
      label: 'Step $place, $title',
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: 30,
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active || done ? colors.primary : colors.bgControl,
            shape: BoxShape.circle,
            border: Border.all(
              color: active ? colors.accentCyan : colors.border,
              width: active ? 2 : 1,
            ),
          ),
          child:
              done
                  ? const Icon(Icons.check, size: 15, color: Colors.white)
                  : Text(
                    '$place',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: active ? Colors.white : colors.textSecondary,
                    ),
                  ),
        ),
      ),
    );
  }
}

class _WizardActions extends StatelessWidget {
  const _WizardActions({required this.c});
  final MiscController c;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      color: colors.bgNav,
      padding: EdgeInsets.fromLTRB(
        16,
        8,
        16,
        8 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Row(
        children: [
          if (c.step != 1) ...[
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  foregroundColor: colors.textMain,
                  side: BorderSide(color: colors.border),
                ),
                onPressed: c.back,
                icon: const Icon(Icons.chevron_left),
                label: const Text('Back'),
              ),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            flex: 2,
            child: ElevatedButton(
              onPressed: () {
                FocusScope.of(context).unfocus();
                c.next();
              },
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(c.isLastStep ? 'Bind Quote' : 'Next'),
                  const SizedBox(width: 4),
                  Icon(
                    c.isLastStep ? Icons.shield_outlined : Icons.chevron_right,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Steps (`renderDynamicInterfaceElements`)
// =============================================================================

const _yesNo = [('No', 'No'), ('Yes', 'Yes')];

class _MiscStep extends StatelessWidget {
  const _MiscStep({required this.c});
  final MiscController c;

  @override
  Widget build(BuildContext context) {
    return switch (c.step) {
      1 => _coverStep(context),
      2 => _vehicleStep(context),
      3 => _policyStep(context),
      4 => _idvStep(context),
      5 => _addonStep(context),
      _ => _liabilityStep(context),
    };
  }

  MiscForm get f => c.form;

  Widget _coverStep(BuildContext context) {
    final colors = context.colors;
    return CalcSection(
      title: 'Select Coverage Type',
      children: [
        for (final cover in f.config.covers)
          _CoverCard(
            cover: cover,
            selected: f.cover == cover.code,
            blockedTitle: f.coverBlockedTitle(cover.code),
            onTap: () => c.selectCover(cover.code),
          ),
        if (f.coverBlockedBanner.isNotEmpty)
          NoticeBanner(
            text: f.coverBlockedBanner,
            color: colors.danger,
            icon: Icons.warning_amber_rounded,
          ),
        if (c.coverNotice != null)
          NoticeBanner(
            text: c.coverNotice!,
            color: colors.warning,
            onDismiss: c.dismissCoverNotice,
          ),
      ],
    );
  }

  Widget _vehicleStep(BuildContext context) {
    final rule = f.rule;
    return CalcSection(
      title: 'Vehicle Information',
      children: [
        FieldBlock(
          label: 'Vehicle Sub-Type',
          child: CalcDropdown(
            options: [
              ('', 'Select sub-type…'),
              for (final r in f.config.subtypes) (r.code, r.label),
            ],
            value: f.miscSubtype,
            onChanged: c.setSubtype,
          ),
        ),
        FieldBlock(
          label: 'Zone',
          child: SegmentedChoice(
            options: miscZones,
            value: f.zone,
            onChanged: (v) => c.edit((f) => f.zone = v),
          ),
        ),
        FieldBlock(
          label: 'Fuel Type',
          child: SegmentedChoice(
            options: miscFuelTypes,
            value: f.fuelType,
            onChanged: (v) => c.edit((f) => f.fuelType = v),
          ),
        ),
        if (rule != null && rule.requiresSeating)
          FieldBlock(
            label: 'Seating Capacity (incl. driver)',
            notes: [
              FieldNote(
                'Legal Liability to Passengers is charged per seat '
                '(₹${_plain(rule.llPassengersPerSeat)}).',
              ),
            ],
            child: _NumberBox(
              value: f.seatingCapacity,
              decimal: false,
              onChanged:
                  (v) => c.edit((f) => f.seatingCapacity = v, delayMs: 400),
            ),
          ),
        if (f.advanced && f.fuelType != 'EV')
          FieldRow(
            children: [
              FieldBlock(
                label: 'Inbuilt Bi-Fuel (CNG/LPG)',
                child: CalcDropdown(
                  options: _yesNo,
                  value: f.biFuel,
                  onChanged: (v) => c.edit((f) => f.biFuel = v),
                ),
              ),
              FieldBlock(
                label: 'External CNG/LPG Kit',
                child: _NumberBox(
                  value: f.cngKit,
                  hint: '0',
                  onChanged: (v) => c.edit((f) => f.cngKit = v, delayMs: 400),
                ),
              ),
            ],
          ),
      ],
    );
  }

  Widget _policyStep(BuildContext context) {
    final ranges = f.dateRanges;
    final errors = f.dateErrors;
    DateTime d(String iso) => MiscForm.parseIso(iso)!;
    final readback = f.vehicleAgeReadback;
    return CalcSection(
      title: 'Policy Information',
      children: [
        FieldBlock(
          label: 'Purchase Date',
          notes: [
            if (errors['purchDate'] != null)
              FieldNote(errors['purchDate']!, error: true),
          ],
          child: CalcDateField(
            value: f.purchDate,
            first: d(ranges['purchDate']!.min),
            last: d(ranges['purchDate']!.max),
            error: errors['purchDate'] != null,
            onChanged: (v) => c.setDate('purchDate', v),
          ),
        ),
        FieldBlock(
          label: 'Policy Start Date',
          notes: [
            if (errors['startDate'] != null)
              FieldNote(errors['startDate']!, error: true),
          ],
          child: CalcDateField(
            value: f.startDate,
            first: d(ranges['startDate']!.min),
            last: d(ranges['startDate']!.max),
            error: errors['startDate'] != null,
            onChanged: (v) => c.setDate('startDate', v),
          ),
        ),
        FieldBlock(
          label: 'Vehicle Age (completed years)',
          notes: [
            const FieldNote(
              'Count only full years. A vehicle bought 5 years 8 months ago '
              'is 5.',
            ),
            if (readback.isNotEmpty) FieldNote(readback),
          ],
          child: CalcTextField(
            value: f.vehicleAgeDisplay,
            hint: 'e.g. 5',
            numeric: true,
            decimal: false,
            onChanged: (v) => f.vehicleAgeDisplay = v,
            onFocusLost: c.setManualAge,
            onSubmitted: c.setManualAge,
          ),
        ),
        if (f.advanced)
          FieldBlock(
            label: 'Geographical Extension',
            child: CalcDropdown(
              options: _yesNo,
              value: f.geoExt,
              onChanged: (v) => c.edit((f) => f.geoExt = v),
            ),
          ),
      ],
    );
  }

  Widget _idvStep(BuildContext context) {
    final colors = context.colors;
    final rule = f.rule;
    return CalcSection(
      title: 'IDV & Discounts',
      children: [
        FieldBlock(
          label: 'Old IDV',
          child: _NumberBox(
            value: f.oldIdv,
            onChanged: (v) => c.edit((f) => f.setOldIdv(v), delayMs: 400),
          ),
        ),
        FieldRow(
          children: [
            FieldBlock(
              label: 'Depreciation %',
              child: _NumberBox(
                value: f.depreciation,
                hint: '0',
                onChanged:
                    (v) => c.edit((f) => f.setDepreciation(v), delayMs: 400),
              ),
            ),
            FieldBlock(
              label: 'New IDV',
              child: _NumberBox(
                value: f.newIdv,
                onChanged: (v) => c.edit((f) => f.setNewIdv(v), delayMs: 400),
              ),
            ),
          ],
        ),
        FieldBlock(
          label: 'OD Discount %',
          notes: [if (c.odLimitHint.isNotEmpty) FieldNote(c.odLimitHint)],
          child: _NumberBox(
            value: f.odDiscount,
            hint: '0',
            onChanged: (v) => c.edit((f) => f.odDiscount = v, delayMs: 400),
          ),
        ),
        FieldBlock(
          label: 'NCB %',
          child: SegmentedChoice(
            options: miscNcbOptions,
            value: f.ncb,
            onChanged: (v) => c.edit((f) => f.ncb = v, delayMs: 100),
          ),
        ),
        if (f.includesOd) ...[
          FieldRow(
            children: [
              FieldBlock(
                label: 'IMT 23',
                notes: [
                  if (f.imt23Compulsory)
                    FieldNote('Compulsory with ${f.coverRule!.label}'),
                ],
                child:
                    f.imt23Compulsory
                        ? const CalcDropdown(
                          options: [('Yes', 'Yes')],
                          value: 'Yes',
                          onChanged: _ignore,
                          enabled: false,
                        )
                        : CalcDropdown(
                          options: _yesNo,
                          value: f.imt23,
                          onChanged: (v) => c.edit((f) => f.imt23 = v),
                        ),
              ),
              FieldBlock(
                label: 'Anti-Theft Device',
                child: CalcDropdown(
                  options: _yesNo,
                  value: f.antiTheft,
                  onChanged: (v) => c.edit((f) => f.antiTheft = v),
                ),
              ),
            ],
          ),
          if (rule != null && rule.imt47Available)
            FieldBlock(
              label: 'Overturning Cover (IMT 47)',
              child: CalcDropdown(
                options: _yesNo,
                value: f.overturningCover,
                onChanged: (v) => c.edit((f) => f.overturningCover = v),
              ),
            ),
        ],
        if (f.advanced) ...[
          FieldBlock(
            label: 'Electrical Fittings',
            child: _NumberBox(
              value: f.elecFittings,
              hint: '0',
              onChanged: (v) => c.edit((f) => f.elecFittings = v, delayMs: 400),
            ),
          ),
          FieldBlock(
            label: 'Additional Towing Charge',
            notes: [
              if (f.towingOverMax)
                FieldNote(
                  'Maximum amount allowed is '
                  '${formatRupees(miscTowingMax, decimals: 0)}',
                  error: true,
                ),
            ],
            child: CalcTextField(
              value: f.additionalTowing,
              hint: 'Max $miscTowingMax',
              numeric: true,
              onChanged:
                  (v) => c.edit((f) => f.additionalTowing = v, delayMs: 400),
              onFocusLost: (_) => c.clampTowing(),
            ),
          ),
        ],
        if (!f.includesOd)
          Text(
            'Own Damage covers do not apply to this cover.',
            style: TextStyle(color: colors.textMuted),
          ),
      ],
    );
  }

  Widget _addonStep(BuildContext context) {
    final colors = context.colors;
    final children = <Widget>[];
    if (!f.addonsAllowed) {
      children.add(
        Text(
          'Add-on covers are not available for this policy type. Add-ons are '
          'only available on Enhancement cover. Select it in Step 1 to access '
          'add-on options.',
          style: TextStyle(color: colors.textMuted, fontSize: 13),
        ),
      );
    } else {
      final offered = f.offeredAddonCodes;
      if (offered == null) {
        children.add(
          FieldNote('Checking which add-ons apply to this vehicle…'),
        );
      } else if (offered.isEmpty) {
        final message = f.addonOffer?.message ?? '';
        children.add(
          FieldNote(
            message.isNotEmpty
                ? message
                : 'No add-on cover is available for a vehicle this age.',
          ),
        );
      } else {
        for (final code in offered) {
          children.add(_addonCard(context, code));
        }
      }
      if (f.addonOn('nil_dep')) {
        children.add(
          FieldBlock(
            label: 'Gross Vehicle Weight (kg)',
            notes: const [
              FieldNote('Nil Depreciation is banded on vehicle weight.'),
            ],
            child: _NumberBox(
              value: f.gvw,
              hint: 'e.g. 8000',
              onChanged: (v) => c.edit((f) => f.gvw = v, delayMs: 400),
            ),
          ),
        );
      }
    }
    if (f.warRiskOffered) {
      children.add(
        FieldBlock(
          label: 'War Risk',
          child: CalcDropdown(
            options: _yesNo,
            value: f.warRisk,
            onChanged: (v) => c.edit((f) => f.warRisk = v),
          ),
        ),
      );
    }
    return CalcSection(title: 'Add-On Covers', children: children);
  }

  Widget _addonCard(BuildContext context, String code) {
    final colors = context.colors;
    final on = f.addonOn(code);
    final label = f.config.addonLabel(code);
    final note = c.discountNote;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: on ? colors.primary.withValues(alpha: 0.08) : colors.inputBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: on ? colors.primary : colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CheckboxListTile(
            value: on,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(label, style: TextStyle(color: colors.textMain)),
            onChanged: (v) => c.setAddon(code, v ?? false),
          ),
          if (MiscForm.discountAddons.contains(code) && on)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: FieldBlock(
                label: 'Discount %',
                notes: [
                  if (note != null)
                    FieldNote(
                      note.text,
                      error: !note.reduced,
                      warn: note.reduced,
                    ),
                ],
                child: CalcTextField(
                  value: f.nilDepDiscountPct,
                  hint: f.discountPlaceholder(code),
                  numeric: true,
                  onChanged: c.setNilDepDiscount,
                  onFocusLost: (_) => c.restoreNilDepDiscount(),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _liabilityStep(BuildContext context) {
    return CalcSection(
      title: 'Liability & PA',
      children: [
        FieldRow(
          children: [
            FieldBlock(
              label: 'CPA Owner Driver (₹15 Lakhs)',
              child: CalcDropdown(
                options: const [('Yes', 'Yes'), ('No', 'No')],
                value: f.cpaOwner,
                onChanged: (v) => c.edit((f) => f.cpaOwner = v),
              ),
            ),
            FieldBlock(
              label: 'Restrict TPPD to ₹6,000',
              child: CalcDropdown(
                options: _yesNo,
                value: f.restrictTppd,
                onChanged: (v) => c.edit((f) => f.restrictTppd = v),
              ),
            ),
          ],
        ),
        FieldBlock(
          label: 'LL Paid Driver / Cleaner (persons)',
          child: _NumberBox(
            value: f.llPaidDriverCount,
            decimal: false,
            onChanged:
                (v) => c.edit((f) => f.llPaidDriverCount = v, delayMs: 400),
          ),
        ),
        FieldBlock(
          label: 'LL to Non-Fare-Paying Passengers (persons)',
          child: _NumberBox(
            value: f.llNfppCount,
            hint: '0',
            decimal: false,
            onChanged: (v) => c.edit((f) => f.llNfppCount = v, delayMs: 400),
          ),
        ),
        if (f.advanced) ...[
          FieldBlock(
            label: 'PA Paid Driver / Cleaner (persons)',
            child: _NumberBox(
              value: f.paPaidDriverCount,
              hint: '0',
              decimal: false,
              onChanged:
                  (v) => c.edit((f) => f.paPaidDriverCount = v, delayMs: 400),
            ),
          ),
          FieldBlock(
            label: 'PA Paid Driver Sum Insured',
            child: _NumberBox(
              value: f.paPaidSi,
              hint: '0',
              onChanged: (v) => c.edit((f) => f.paPaidSi = v, delayMs: 400),
            ),
          ),
        ],
      ],
    );
  }
}

void _ignore(String _) {}

String _plain(num v) => v == v.roundToDouble() ? '${v.toInt()}' : v.toString();

class _NumberBox extends StatelessWidget {
  const _NumberBox({
    required this.value,
    required this.onChanged,
    this.hint,
    this.decimal = true,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final String? hint;
  final bool decimal;

  @override
  Widget build(BuildContext context) => CalcTextField(
    value: value,
    hint: hint,
    numeric: true,
    decimal: decimal,
    onChanged: onChanged,
  );
}

class _CoverCard extends StatelessWidget {
  const _CoverCard({
    required this.cover,
    required this.selected,
    required this.blockedTitle,
    required this.onTap,
  });

  final MiscCoverType cover;
  final bool selected;
  final String blockedTitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final blocked = blockedTitle.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Opacity(
        opacity: blocked ? 0.45 : 1,
        child: Material(
          color:
              selected ? colors.primary.withValues(alpha: 0.1) : colors.inputBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: selected ? colors.primary : colors.border,
              width: selected ? 2 : 1,
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: blocked ? null : onTap,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Icon(
                    selected
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    color: selected ? colors.primary : colors.textMuted,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          cover.label,
                          style: TextStyle(
                            color: colors.textMain,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          blocked ? blockedTitle : cover.blurb,
                          style: TextStyle(
                            color: colors.textMuted,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// Premium bar, ledger, breakup
// =============================================================================

String _money(num v) => formatRupees(v, decimals: 0);

class _PremiumBar extends StatelessWidget {
  const _PremiumBar({required this.c});
  final MiscController c;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final state = c.premiumState;
    final r = c.result;
    final failed = {
      MiscPremiumState.refused,
      MiscPremiumState.date,
      MiscPremiumState.offline,
    }.contains(state);
    final status = switch (state) {
      MiscPremiumState.current => 'Total premium incl. GST',
      MiscPremiumState.pending => 'Calculating…',
      MiscPremiumState.stale => 'Updating…',
      MiscPremiumState.unpriced => 'Enter details to see the premium',
      MiscPremiumState.offline => "Couldn't reach the server",
      _ => c.hasResult ? 'Last price, no longer valid' : 'Not priced yet',
    };
    final total = r?['total_premium'];

    return Material(
      color: colors.bgCard,
      child: InkWell(
        onTap: r == null ? null : () => _showBreakup(context, c),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          status,
                          style: TextStyle(
                            color:
                                state == MiscPremiumState.offline
                                    ? colors.danger
                                    : failed
                                    ? colors.warning
                                    : colors.textMuted,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          total is num ? _money(total) : '₹ —',
                          style: TextStyle(
                            color:
                                state == MiscPremiumState.current
                                    ? colors.textMain
                                    : colors.textMuted,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            decoration:
                                c.hasResult && failed
                                    ? TextDecoration.lineThrough
                                    : null,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (state == MiscPremiumState.pending ||
                      state == MiscPremiumState.stale)
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else if (state == MiscPremiumState.offline)
                    TextButton(
                      onPressed: c.calculate,
                      child: const Text('Try again'),
                    )
                  else if (r != null)
                    TextButton(
                      onPressed: () => _showBreakup(context, c),
                      child: const Text('Breakup'),
                    ),
                ],
              ),
              // `showCalcNotice`: the engine's reason, naming the field.
              if (failed && c.calcMessage.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  c.calcMessage,
                  style: TextStyle(
                    color: colors.warning,
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
              ],
              // `showCalcWarnings`
              if (state == MiscPremiumState.current &&
                  c.warnings.isNotEmpty) ...[
                const SizedBox(height: 4),
                for (final w in c.warnings)
                  Text(
                    w,
                    style: TextStyle(color: colors.warning, fontSize: 12),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// One ledger line.
class _Line extends StatelessWidget {
  const _Line(
    this.label,
    this.value, {
    this.deduct = false,
    this.detail = false,
    this.bold = false,
  });

  final String label;
  final num value;
  final bool deduct;
  final bool detail;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final size = detail ? 12.5 : 13.5;
    return Padding(
      padding: EdgeInsets.fromLTRB(detail ? 12 : 0, 5, 0, 5),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color:
                    bold
                        ? colors.textMain
                        : detail
                        ? colors.textMuted
                        : colors.textSecondary,
                fontSize: size,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ),
          Text(
            '${deduct ? '- ' : ''}${_money(value.abs())}',
            style: TextStyle(
              color: deduct ? colors.success : colors.textMain,
              fontSize: bold ? 15 : size,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// The page's "Live Premium" sidebar (`updatePremiumPanel`): each summed row
/// is a section subtotal of the View Breakup spec.
List<Widget> _ledger(Map<String, dynamic> r) {
  num n(String key) => r[key] is num ? r[key] as num : 0;
  num section(String title) =>
      miscBreakupSection(title).subtotal.valueIn(r) ?? 0;
  final od = miscBreakupSection('Own Damage');
  final basic = od.rows.firstWhere((row) => row.always).valueIn(r) ?? 0;
  final tp = miscBreakupSection('Liability / PA Covers');
  final geo = section('Geographical Extension');
  return [
    _Line('Own Damage (OD)', section('Own Damage')),
    _Line('Basic OD', basic, detail: true),
    _Line('OD Discount', n('od_disc_amt'), deduct: true, detail: true),
    _Line('IMT 23', n('imt23_premium'), detail: true),
    _Line('NCB Discount', n('ncb_amt'), deduct: true, detail: true),
    _Line('Additional Towing', n('towing_premium'), detail: true),
    _Line('Third Party (TP)', section('Liability / PA Covers')),
    // `renderTpDetails`
    for (final row in tp.rows)
      if ((row.valueIn(r)?.abs() ?? 0) >= 0.005)
        _Line(row.label, row.valueIn(r)!, deduct: row.deduct, detail: true),
    _Line('Add-On Covers', n('addon_total')),
    if (geo.abs() >= 0.005) _Line('Geographical Extension', geo),
    _Line('GST (18%)', n('gst')),
    _Line('Total Premium', n('total_premium'), bold: true),
  ];
}

Future<void> _showBreakup(BuildContext context, MiscController c) {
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
              (sheetContext, scroll) => ListView(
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
                    'Premium Schedule',
                    style: TextStyle(
                      color: colors.textMain,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (!c.isCurrent)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        'The inputs changed after this price. It is no longer '
                        'valid.',
                        style: TextStyle(color: colors.warning, fontSize: 12),
                      ),
                    ),
                  const SizedBox(height: 8),
                  ..._breakupLines(c, colors),
                ],
              ),
        ),
  );
}

/// `renderMiscBreakup` over [miscBreakupSections], then the final premium.
List<Widget> _breakupLines(MiscController c, AppColors colors) {
  final r = c.result!;
  num n(String key) => r[key] is num ? r[key] as num : 0;

  Widget header(String text) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 6),
    child: Text(
      text.toUpperCase(),
      style: TextStyle(
        color: colors.textMuted,
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.6,
      ),
    ),
  );

  final out = <Widget>[];
  for (final section in miscBreakupSections) {
    final subtotal = section.subtotal.valueIn(r);
    if (subtotal == null) continue;
    final rows = <Widget>[];
    if (section.addons) {
      final breakdown =
          r['addon_breakdown'] is Map ? r['addon_breakdown'] as Map : const {};
      final codes = <String>{
        ...(c.form.buildPayload()['addons'] as Map).keys.cast<String>(),
        ...breakdown.keys.map((k) => '$k'),
      };
      if (codes.isEmpty && !c.form.addonsAllowed) continue;
      for (final code in codes) {
        final entry = breakdown[code];
        final premium =
            entry is Map && entry['premium'] is num
                ? entry['premium'] as num
                : 0;
        rows.add(_Line(c.form.config.addonLabel(code), premium));
      }
      if (codes.isEmpty) {
        rows.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Text(
              'No add-ons selected',
              style: TextStyle(color: colors.textMuted, fontSize: 13),
            ),
          ),
        );
      }
    } else {
      for (final row in section.rows) {
        final value = row.valueIn(r);
        if (value == null || (!row.always && value.abs() < 0.005)) continue;
        rows.add(_Line(row.label, value, deduct: row.deduct));
      }
      if (subtotal.abs() < 0.005 &&
          section.rows.every((row) => (row.valueIn(r) ?? 0) == 0)) {
        continue;
      }
    }
    out.addAll([
      header(section.title),
      ...rows,
      _Line(section.subtotalLabel, subtotal, bold: true),
    ]);
  }
  out.addAll([
    header('Final Premium'),
    _Line('Net Premium', n('net_premium')),
    _Line('GST (18%)', n('gst')),
    _Line('Total Premium', n('total_premium'), bold: true),
  ]);
  return out;
}

// =============================================================================
// Customer panel (`handleFinalStep`, `handleSaveQuote`)
// =============================================================================

class _FinishView extends StatelessWidget {
  const _FinishView({required this.c});
  final MiscController c;

  Future<String?> _save(BuildContext context, CustomerDetails details) async {
    final problem = await c.ensurePriced();
    if (problem != null) return problem;
    // Shown once, before the quote is saved with them; the save goes ahead.
    if (c.warnings.isNotEmpty && context.mounted) {
      await showDialog<void>(
        context: context,
        builder:
            (context) => AlertDialog(
              title: const Text('This quote is saved with these notes'),
              content: Text(c.warnings.map((w) => '- $w').join('\n')),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('OK'),
                ),
              ],
            ),
      );
    }
    final outcome = await c.save(details);
    if (!context.mounted || outcome == null) return null;
    switch (outcome) {
      case MiscSaveFailed(:final message):
        return message;
      case MiscSaved(:final quote):
        await showQuoteSavedDialog(context, quote);
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = c.result;
    final state = c.premiumState;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CalcSection(
          title: 'Live Premium',
          subtitle:
              state == MiscPremiumState.current
                  ? 'Priced by the server for exactly these details.'
                  : state == MiscPremiumState.pending ||
                      state == MiscPremiumState.stale
                  ? 'Calculating…'
                  : c.calcMessage.isNotEmpty
                  ? c.calcMessage
                  : 'Not priced yet.',
          children: [
            if (r != null) ...[
              ..._ledger(r),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => _showBreakup(context, c),
                  icon: const Icon(Icons.receipt_long_outlined, size: 18),
                  label: const Text('View Breakup'),
                ),
              ),
            ],
            if (state == MiscPremiumState.offline ||
                state == MiscPremiumState.refused)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: OutlinedButton(
                  onPressed: c.calculate,
                  child: const Text('Try again'),
                ),
              ),
          ],
        ),
        CustomerSaveSection(
          title: 'Customer Information',
          askRegNo: true,
          saving: c.saving,
          onSave: (details) => _save(context, details),
        ),
        OutlinedButton(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(50),
          ),
          onPressed: c.saving ? null : c.back,
          child: const Text('Back to details'),
        ),
      ],
    );
  }
}
