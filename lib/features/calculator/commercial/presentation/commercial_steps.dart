import 'package:flutter/material.dart';

import '../../../../core/format/money.dart';
import '../../../../core/theme/app_colors.dart';
import '../../presentation/widgets/calc_fields.dart';
import '../domain/commercial_form.dart';
import '../domain/commercial_rules.dart';
import 'commercial_controller.dart';

/// The six wizard steps. Each mirrors the HTML the web's
/// `renderDynamicInterfaceElements()` builds for it (wizCard1, s2..s6): the
/// same fields, gated on the same sub-type and cover columns.
class CommercialStep extends StatelessWidget {
  const CommercialStep({super.key, required this.controller});

  final CommercialController controller;

  @override
  Widget build(BuildContext context) {
    return switch (controller.step) {
      1 => _CoverStep(controller),
      2 => _VehicleStep(controller),
      3 => _PolicyStep(controller),
      4 => _IdvStep(controller),
      5 => _AddonsStep(controller),
      _ => _LiabilityStep(controller),
    };
  }
}

const _yesNo = [('No', 'No'), ('Yes', 'Yes')];

/// `createSelect`
Widget _select(
  String label,
  List<String> options,
  String value,
  ValueChanged<String> onChanged, {
  Key? key,
}) => FieldBlock(
  key: key,
  label: label,
  child: CalcDropdown(
    options: [for (final o in options) (o, o)],
    value: value,
    onChanged: onChanged,
  ),
);

/// `createInput(..., 'number')`; a box that means 0 when empty shows a 0
/// placeholder (`ZERO_PLACEHOLDER_FIELDS`).
Widget _number(
  String label,
  String fieldKey,
  String value,
  ValueChanged<String> onChanged, {
  bool decimal = true,
  String? hint,
  List<Widget> notes = const [],
  ValueChanged<String>? onFocusLost,
}) => FieldBlock(
  key: ValueKey('cv-$fieldKey'),
  label: label,
  notes: notes,
  child: CalcTextField(
    value: value,
    numeric: true,
    decimal: decimal,
    hint:
        hint ??
        (CommercialForm.zeroPlaceholderFields.contains(fieldKey) ? '0' : null),
    onChanged: onChanged,
    onFocusLost: onFocusLost,
  ),
);

// =============================================================================
// Step 1 - Coverage
// =============================================================================

class _CoverStep extends StatelessWidget {
  const _CoverStep(this.c);
  final CommercialController c;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final form = c.form;
    final banner = form.coverAgeBanner;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CalcSection(
          title: 'Detail level',
          subtitle:
              'Advanced adds bi-fuel and CNG kit, accessories, geographical '
              'extension, electrical fittings, towing and PA to paid driver.',
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SegmentedChoice(
                options: const ['basic', 'advanced'],
                labels: const {'basic': 'Basic', 'advanced': 'Advanced'},
                value: form.advanced ? 'advanced' : 'basic',
                onChanged: (v) => c.setAdvanced(v == 'advanced'),
              ),
            ),
          ],
        ),
        if (c.advancedNotice != null)
          NoticeBanner(
            text: c.advancedNotice!,
            color: colors.warning,
            icon: Icons.info_outline,
            onDismiss: c.dismissAdvancedNotice,
          ),
        Padding(
          padding: const EdgeInsets.only(bottom: 10, left: 2),
          child: Text(
            'Select Coverage Type',
            style: TextStyle(
              color: colors.textSecondary,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        for (final cover in form.config.covers)
          _CoverCard(
            cover: cover,
            selected: form.cover == cover.code,
            blockedReason: form.coverBlockedReason(cover.code),
            onTap: () => c.selectCover(cover.code),
          ),
        if (banner != null)
          NoticeBanner(
            text: banner,
            color: colors.danger,
            icon: Icons.warning_amber_rounded,
          ),
        if (c.coverNotice != null)
          NoticeBanner(
            text: c.coverNotice!,
            color: colors.warning,
            icon: Icons.swap_horiz,
            onDismiss: c.dismissCoverNotice,
          ),
      ],
    );
  }
}

class _CoverCard extends StatelessWidget {
  const _CoverCard({
    required this.cover,
    required this.selected,
    required this.blockedReason,
    required this.onTap,
  });

  final CoverRule cover;
  final bool selected;
  final String? blockedReason;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final enabled = blockedReason == null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Opacity(
        opacity: enabled ? 1 : 0.5,
        child: Material(
          color:
              selected ? colors.primary.withValues(alpha: 0.12) : colors.bgCard,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: selected ? colors.primary : colors.border,
              width: selected ? 1.6 : 1,
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: enabled ? onTap : null,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
              child: Row(
                children: [
                  Icon(
                    selected
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    color: selected ? colors.primary : colors.textMuted,
                    size: 21,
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
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          cover.carries,
                          style: TextStyle(
                            color: colors.textMuted,
                            fontSize: 12,
                          ),
                        ),
                        if (blockedReason != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            blockedReason!,
                            style: TextStyle(
                              color: colors.warning,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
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
// Step 2 - Vehicle (the cascade)
// =============================================================================

class _VehicleStep extends StatelessWidget {
  const _VehicleStep(this.c);
  final CommercialController c;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final form = c.form;
    final rule = form.rule;
    final isEv = form.fuelType == 'EV';
    return CalcSection(
      title: 'Vehicle Information',
      children: [
        FieldBlock(
          key: const ValueKey('cv-group'),
          label: 'Vehicle Category',
          child: CalcDropdown(
            options: const [
              ('', 'Select'),
              ('Goods', 'Goods'),
              ('Passenger', 'Passenger'),
            ],
            value: form.group,
            onChanged: (v) => c.edit((f) => f.setGroup(v)),
          ),
        ),
        FieldBlock(
          key: const ValueKey('cv-subtype'),
          label: 'Vehicle Sub-Type',
          child: CalcDropdown(
            options: [
              ('', 'Select'),
              for (final r in form.config.inGroup(form.group.toLowerCase()))
                (r.code, r.label),
            ],
            value: form.subtype,
            onChanged: (v) => c.edit((f) => f.setSubtype(v)),
          ),
        ),
        if (rule == null)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Text(
              'Choose a category and sub-type — goods and passenger vehicles '
              'are rated on different bases and share no rate table.',
              style: TextStyle(color: colors.textMuted, fontSize: 13),
            ),
          )
        else ...[
          _select(
            'Zone',
            ['Zone A', 'Zone B', if (rule.allowsZoneC) 'Zone C'],
            form.zone,
            (v) => c.edit((f) => f.zone = v),
          ),
          _select(
            'Fuel Type',
            CommercialForm.fuelOptions,
            form.fuelType,
            (v) => c.edit((f) => f.fuelType = v),
          ),
          if (rule.requiresGvw)
            _number(
              'Gross Vehicle Weight (kg)',
              'gvw',
              form.gvw,
              (v) => c.edit((f) => f.gvw = v, delayMs: 400),
            ),
          if (rule.requiresSeating)
            _number(
              'Total Seating (incl. driver)',
              'seatingCapacity',
              form.seatingCapacity,
              decimal: false,
              (v) => c.edit((f) => f.seatingCapacity = v, delayMs: 400),
            ),
          if (rule.requiresCc)
            _number(
              'Engine CC / Motor kW',
              'engineCc',
              form.engineCc,
              (v) => c.edit((f) => f.engineCc = v, delayMs: 400),
            ),
          // An EV has no fuel to convert: no bi-fuel or kit.
          if (form.advanced) ...[
            if (!isEv)
              _select(
                'Inbuilt CNG/LPG',
                const ['No', 'Yes'],
                form.biFuel,
                (v) => c.edit((f) => f.biFuel = v),
              ),
            if (!isEv)
              _number(
                'External CNG/LPG Kit',
                'cngKit',
                form.cngKit,
                (v) => c.edit((f) => f.cngKit = v, delayMs: 400),
              ),
            _number(
              'Non-Electrical Accessories SI',
              'nonElecAccessories',
              form.nonElecAccessories,
              (v) => c.edit((f) => f.nonElecAccessories = v, delayMs: 400),
            ),
          ],
        ],
      ],
    );
  }
}

// =============================================================================
// Step 3 - Policy
// =============================================================================

class _PolicyStep extends StatelessWidget {
  const _PolicyStep(this.c);
  final CommercialController c;

  @override
  Widget build(BuildContext context) {
    final form = c.form;
    final ranges = form.dateRanges();
    final errors = form.dateErrors();
    DateTime d(String iso) => CommercialForm.parseIso(iso) ?? DateTime.now();

    Widget date(String key, String label, String value) {
      final range = ranges[key]!;
      return FieldBlock(
        key: ValueKey('cv-$key'),
        label: label,
        notes: [if (errors[key] != null) FieldNote(errors[key]!, error: true)],
        child: CalcDateField(
          value: value,
          first: d(range.min),
          last: d(range.max),
          error: errors[key] != null,
          onChanged: (v) => c.setDate(key, v),
        ),
      );
    }

    final readback = form.vehicleAgeReadback;
    return CalcSection(
      title: 'Policy Information',
      children: [
        date('purchDate', 'Purchase Date', form.purchDate),
        date('startDate', 'Policy Start Date', form.startDate),
        FieldBlock(
          key: const ValueKey('cv-vehicleAge'),
          label: 'Vehicle Age (completed years)',
          notes: [
            const FieldNote(
              'Count only full years. A vehicle bought 5 years 8 months ago '
              'is 5.',
            ),
            if (readback.isNotEmpty) FieldNote(readback),
          ],
          child: CalcTextField(
            value: form.vehicleAgeDisplay,
            hint: 'e.g. 5',
            keyboardType: TextInputType.number,
            onChanged: (v) => form.vehicleAgeDisplay = v,
            onSubmitted: c.setManualAge,
            onFocusLost: c.setManualAge,
          ),
        ),
        if (form.advanced)
          _select(
            'Geographical Extension',
            const ['None', 'Bhutan', 'Nepal'],
            form.geoExt,
            (v) => c.edit((f) => f.geoExt = v),
          ),
      ],
    );
  }
}

// =============================================================================
// Step 4 - IDV & discounts
// =============================================================================

class _IdvStep extends StatelessWidget {
  const _IdvStep(this.c);
  final CommercialController c;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final form = c.form;
    final rule = form.rule;
    final towMax = form.towingMax;
    return CalcSection(
      title: 'IDV & Discounts',
      children: [
        _number(
          'Old IDV',
          'oldIdv',
          form.oldIdv,
          (v) => c.edit((f) => f.setOldIdv(v), delayMs: 400),
        ),
        _number(
          'Depreciation %',
          'depreciation',
          form.depreciation,
          (v) => c.edit((f) => f.setDepreciation(v), delayMs: 400),
        ),
        _number(
          'New IDV',
          'newIdv',
          form.newIdv,
          (v) => c.edit((f) => f.setNewIdv(v), delayMs: 400),
        ),
        _number(
          'OD Discount %',
          'odDiscount',
          form.odDiscount,
          (v) => c.edit((f) => f.odDiscount = v, delayMs: 400),
          notes: [if (c.odLimitHint.isNotEmpty) FieldNote(c.odLimitHint)],
        ),
        FieldBlock(
          label: 'NCB %',
          child: SegmentedChoice(
            options: CommercialForm.ncbOptions,
            value: form.ncb,
            onChanged: (v) => c.edit((f) => f.ncb = v, delayMs: 100),
          ),
        ),
        if (rule != null && rule.imt23Available)
          form.imt23Compulsory
              ? FieldBlock(
                label: 'IMT 23',
                notes: [
                  FieldNote('Compulsory with ${form.coverRule?.label ?? ''}'),
                ],
                child: const CalcDropdown(
                  options: [('Yes', 'Yes')],
                  value: 'Yes',
                  enabled: false,
                  onChanged: _ignore,
                ),
              )
              : _select(
                'IMT 23',
                const ['No', 'Yes'],
                form.imt23,
                (v) => c.edit((f) => f.imt23 = v),
              ),
        if (rule != null && rule.antiTheftAvailable)
          _select(
            'Anti-Theft Device',
            const ['No', 'Yes'],
            form.antiTheft,
            (v) => c.edit((f) => f.antiTheft = v),
          ),
        if (form.advanced) ...[
          _number(
            'Electrical Fittings',
            'elecFittings',
            form.elecFittings,
            (v) => c.edit((f) => f.elecFittings = v, delayMs: 400),
          ),
          _number(
            'Additional Towing Charge',
            'additionalTowing',
            form.additionalTowing,
            hint: 'Max ${_whole(towMax)}',
            (v) => c.edit((f) => f.additionalTowing = v, delayMs: 600),
            onFocusLost: (_) => c.clampTowing(),
            notes: [
              if (form.towingOverMax)
                FieldNote(
                  'Maximum amount allowed is '
                  '${formatRupees(towMax, decimals: 0)}',
                  error: true,
                ),
            ],
          ),
        ],
        if (rule == null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              'Choose the vehicle sub-type in step 2 for its IMT 23 and '
              'anti-theft options.',
              style: TextStyle(color: colors.textMuted, fontSize: 12),
            ),
          ),
      ],
    );
  }
}

void _ignore(String _) {}

String _whole(num n) => n == n.roundToDouble() ? '${n.toInt()}' : '$n';

// =============================================================================
// Step 5 - Add-ons
// =============================================================================

class _AddonsStep extends StatelessWidget {
  const _AddonsStep(this.c);
  final CommercialController c;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final form = c.form;
    final offer = form.currentAddonOffer;
    final offered = form.offeredAddons;

    Widget note(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Text(
        text,
        style: TextStyle(color: colors.textMuted, fontSize: 13),
      ),
    );

    final children = <Widget>[];
    if (!form.coverAllowsAddons) {
      children.add(
        note(
          'Add-on covers are not available for this policy type. Add-ons are '
          'only available on Enhancement cover. Select it in Step 1 to '
          'access add-on options.',
        ),
      );
    } else if (offer == null) {
      children.add(
        note(
          form.addonProbeReady
              ? 'Checking which add-ons apply to this vehicle…'
              : 'Enter the vehicle details above to see the add-ons for this '
                  'vehicle.',
        ),
      );
    } else if (offered.isEmpty) {
      children.add(
        note(
          offer.message.isNotEmpty
              ? offer.message
              : 'No add-on cover is available for this vehicle.',
        ),
      );
    } else {
      for (final code in offered) {
        children.add(_AddonTile(c: c, code: code));
      }
    }
    if (form.coverAllowsAddons &&
        offer != null &&
        (offer.warRisk ||
            (offer.wallCharger && form.addons.contains('battery_protect')))) {
      if (offer.warRisk) {
        children.add(
          _select(
            'War Risk',
            const ['No', 'Yes'],
            form.warRisk,
            (v) => c.edit((f) => f.warRisk = v),
          ),
        );
      }
      if (offer.wallCharger && form.addons.contains('battery_protect')) {
        children.add(
          _select(
            'Wall Charger',
            const ['No', 'Yes'],
            form.wallCharger,
            (v) => c.edit((f) => f.wallCharger = v),
          ),
        );
      }
    }
    return CalcSection(title: 'Add-On Covers', children: children);
  }
}

class _AddonTile extends StatelessWidget {
  const _AddonTile({required this.c, required this.code});
  final CommercialController c;
  final String code;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final form = c.form;
    final on = form.addons.contains(code);
    final label = addonLabel(code);
    final note = c.discountNote;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: on ? colors.primary.withValues(alpha: 0.10) : colors.inputBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: on ? colors.primary : colors.border),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 2, 12, 2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CheckboxListTile(
                key: ValueKey('cv-addon-$code'),
                value: on,
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(
                  label,
                  style: TextStyle(
                    color: colors.textMain,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onChanged:
                    (v) => c.edit(
                      (f) => f.setAddon(code, v ?? false),
                      delayMs: 100,
                    ),
              ),
              if (on && discountAddonCodes.contains(code))
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 0, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const FieldLabel('Discount %'),
                      CalcTextField(
                        key: const ValueKey('cv-nilDepDiscount'),
                        value: form.nilDepDiscountPct,
                        numeric: true,
                        hint: form.nilDepDiscountPlaceholder,
                        onChanged: c.setNilDepDiscount,
                        onFocusLost: (_) => c.restoreNilDepDiscount(),
                      ),
                      if (note != null)
                        FieldNote(
                          note.text,
                          error: !note.reduced,
                          warn: note.reduced,
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// Step 6 - Liability & PA
// =============================================================================

class _LiabilityStep extends StatelessWidget {
  const _LiabilityStep(this.c);
  final CommercialController c;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final form = c.form;
    final rule = form.rule;
    if (rule == null) {
      return CalcSection(
        title: 'Liability & PA',
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Text(
              'Choose the vehicle sub-type in step 2 to see its liability '
              'and PA covers.',
              style: TextStyle(color: colors.textMuted, fontSize: 13),
            ),
          ),
        ],
      );
    }
    return CalcSection(
      title: 'Liability & PA',
      children: [
        if (rule.cpaAvailable)
          FieldBlock(
            label: 'CPA Owner Driver',
            child: CalcDropdown(
              options: const [('Yes', 'Yes'), ('No', 'No')],
              value: form.cpaOwner,
              onChanged: (v) => c.edit((f) => f.cpaOwner = v),
            ),
          ),
        FieldBlock(
          label: 'Restrict TPPD',
          child: CalcDropdown(
            options: _yesNo,
            value: form.restrictTppd,
            onChanged: (v) => c.edit((f) => f.restrictTppd = v),
          ),
        ),
        if (rule.llPaidDriverMode == 'count')
          _number(
            'LL to Paid Driver / Cleaner (persons)',
            'llPaidDriverCount',
            form.llPaidDriverCount,
            decimal: false,
            (v) => c.edit((f) => f.llPaidDriverCount = v, delayMs: 400),
          )
        else if (rule.llPaidDriverMode == 'flag')
          FieldBlock(
            label: 'LL to Paid Driver',
            child: CalcDropdown(
              options: _yesNo,
              value: form.llPaidDriver,
              onChanged: (v) => c.edit((f) => f.llPaidDriver = v),
            ),
          ),
        if (rule.group == 'goods')
          _number(
            'LL to Non-Fare-Paying Passengers (persons)',
            'llNfppCount',
            form.llNfppCount,
            decimal: false,
            (v) => c.edit((f) => f.llNfppCount = v, delayMs: 400),
          ),
        if (rule.code == 'contract_carriage')
          FieldBlock(
            label: 'LL to Conductor',
            child: CalcDropdown(
              options: _yesNo,
              value: form.llConductor,
              onChanged: (v) => c.edit((f) => f.llConductor = v),
            ),
          ),
        if (rule.llPaidDriverMode == 'fixed_one')
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: FieldNote(
              'LL to one paid driver is included on ${rule.label}.',
            ),
          ),
        if (form.advanced) ...[
          _number(
            'PA Paid Driver / Cleaner (persons)',
            'paPaidDriverCount',
            form.paPaidDriverCount,
            decimal: false,
            (v) => c.edit((f) => f.paPaidDriverCount = v, delayMs: 400),
          ),
          _number(
            'PA Paid Driver Sum Insured',
            'paPaidSi',
            form.paPaidSi,
            (v) => c.edit((f) => f.paPaidSi = v, delayMs: 400),
          ),
        ],
      ],
    );
  }
}
