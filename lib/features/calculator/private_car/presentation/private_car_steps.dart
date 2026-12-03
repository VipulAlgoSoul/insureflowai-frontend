import 'package:flutter/material.dart';

import '../../../../core/format/money.dart';
import '../../../../core/theme/app_colors.dart';
import '../../presentation/widgets/calc_fields.dart';
import '../domain/private_car_form.dart';
import '../domain/private_car_rules.dart';
import 'private_car_controller.dart';

/// The six wizard steps of the Private Car calculator. Each mirrors the HTML
/// the web's `renderDynamicInterfaceElements()` builds for that step (s2..s6),
/// with the same fields, defaults and Basic/Advanced visibility.
class PrivateCarStep extends StatelessWidget {
  const PrivateCarStep({super.key, required this.controller});

  final PrivateCarController controller;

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

/// The wizard's validation message for [field], if it is the one at fault.
String? _issueFor(PrivateCarController c, String field) =>
    c.issue?.field == field ? c.issue!.message : null;

DateTime _date(String iso) => PrivateCarForm.parseIso(iso) ?? DateTime.now();

// =============================================================================
// Step 1 - Coverage
// =============================================================================

class _CoverStep extends StatelessWidget {
  const _CoverStep(this.c);
  final PrivateCarController c;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final form = c.form;
    final blocked = form.blockedCovers();
    final covers = CoverType.values;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (c.advancedNotice != null)
          NoticeBanner(
            text: c.advancedNotice!,
            color: colors.warning,
            icon: Icons.warning_amber_rounded,
            onDismiss: c.dismissAdvancedNotice,
          ),
        if (c.coverNotice != null)
          NoticeBanner(
            text: c.coverNotice!,
            color: colors.warning,
            icon: Icons.swap_horiz,
            onDismiss: c.dismissCoverNotice,
          ),
        // The web's step card: "1 Coverage" over a two-column grid.
        Container(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 12),
          decoration: BoxDecoration(
            color: colors.bgCard,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: colors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(0, 0, 0, 14),
                child: Row(
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: colors.shellAccent.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '1',
                        style: TextStyle(
                          color: colors.textMain,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'Coverage',
                      style: TextStyle(
                        color: colors.textSecondary,
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              for (var i = 0; i < covers.length; i += 2)
                Padding(
                  padding: const EdgeInsets.only(bottom: 7),
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final cover in covers.skip(i).take(2)) ...[
                          if (cover != covers[i]) const SizedBox(width: 7),
                          Expanded(
                            child: _CoverCard(
                              cover: cover,
                              selected: form.cover == cover,
                              block: blocked[cover],
                              enabled: form.coverSelectable(cover),
                              tpYears: form.config.bundledTpYears,
                              onTap: () => c.selectCover(cover),
                            ),
                          ),
                        ],
                        if (i + 1 >= covers.length) ...[
                          const SizedBox(width: 7),
                          const Expanded(child: SizedBox.shrink()),
                        ],
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CoverCard extends StatelessWidget {
  const _CoverCard({
    required this.cover,
    required this.selected,
    required this.block,
    required this.enabled,
    required this.tpYears,
    required this.onTap,
  });

  final CoverType cover;
  final bool selected;
  final CoverAgeBlock? block;
  final bool enabled;
  final int tpYears;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accent = colors.shellAccent;
    final radius = BorderRadius.circular(9);
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Material(
        color: selected ? accent.withValues(alpha: 0.1) : colors.bgCard,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: selected ? accent : colors.border,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: enabled ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(9, 10, 8, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 22,
                      height: 22,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: selected ? accent : Colors.transparent,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Icon(
                        cover == CoverType.values.last
                            ? Icons.shield_outlined
                            : Icons.directions_car_filled,
                        size: 13,
                        color: selected ? colors.textMain : colors.textMain,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        cover.label,
                        style: TextStyle(
                          color: colors.textMain,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          height: 1.3,
                        ),
                      ),
                    ),
                    Icon(
                      selected
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                      color: selected ? accent : colors.textMuted,
                      size: 19,
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  cover.description(tpYears),
                  style: TextStyle(
                    color: selected ? colors.textMain : colors.textMuted,
                    fontSize: 12,
                    height: 1.35,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
                if (block != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    block!.cardReason,
                    style: TextStyle(
                      color: colors.warning,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// Step 2 - Vehicle
// =============================================================================

class _VehicleStep extends StatelessWidget {
  const _VehicleStep(this.c);
  final PrivateCarController c;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final form = c.form;
    final isEv = form.fuelType == 'EV';
    final presets = isEv ? engineKwPresets : engineCcPresets;
    final ccError = _issueFor(c, 'engineCc');

    return CalcSection(
      children: [
        FieldBlock(
          label: 'RTO Zone',
          child: SegmentedChoice(
            options: zoneOptions,
            value: form.zone,
            onChanged: (v) => c.edit((f) => f.zone = v),
          ),
        ),
        FieldBlock(
          label: 'Manufacturer group',
          child: SegmentedChoice(
            options: manufacturerOptions,
            value: form.manufacturer,
            onChanged: (v) => c.edit((f) => f.manufacturer = v),
          ),
        ),
        FieldBlock(
          label: 'Fuel type',
          child: SegmentedChoice(
            options: fuelOptions,
            value: form.fuelType,
            icons: const {
              'Petrol': Icons.local_gas_station_outlined,
              'Diesel': Icons.local_gas_station_outlined,
              'EV': Icons.bolt,
              'CNG': Icons.local_fire_department_outlined,
              'Hybrid': Icons.eco_outlined,
            },
            onChanged: c.setFuelType,
          ),
        ),
        FieldBlock(
          label: isEv ? 'Motor power (kW)' : 'Engine CC',
          required: true,
          notes: [
            if (ccError != null) FieldNote(ccError, error: true),
            if (isEv)
              const FieldNote("For an EV, enter the motor's power in kW."),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CalcTextField(
                value: form.engineCc,
                numeric: true,
                hint: isEv ? 'e.g. 65' : 'e.g. 1197',
                error: ccError != null,
                onChanged: (v) => c.edit((f) => f.engineCc = v, delayMs: 400),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final p in presets)
                    ActionChip(
                      label: Text('$p ${isEv ? 'kW' : 'cc'}'),
                      labelStyle: TextStyle(
                        fontSize: 12,
                        color:
                            form.engineCc == p
                                ? Colors.white
                                : colors.textSecondary,
                      ),
                      backgroundColor:
                          form.engineCc == p ? colors.primary : colors.inputBg,
                      side: BorderSide(color: colors.border),
                      onPressed: () => c.edit((f) => f.engineCc = p),
                    ),
                ],
              ),
            ],
          ),
        ),
        FieldBlock(
          label: 'Seats',
          notes: const [
            FieldNote(
              'Seats are reference only; PA occupants are configured '
              'separately.',
            ),
          ],
          child: CalcTextField(
            value: form.seats,
            numeric: true,
            decimal: false,
            onChanged: (v) => c.edit((f) => f.seats = v),
          ),
        ),
        if (form.advanced && !isEv)
          FieldBlock(
            label: 'Bi-Fuel Option',
            child: SegmentedChoice(
              options: const ['No', 'Yes'],
              value: form.biFuel,
              onChanged: (v) => c.edit((f) => f.biFuel = v),
            ),
          ),
      ],
    );
  }
}

// =============================================================================
// Step 3 - Policy
// =============================================================================

class _PolicyStep extends StatelessWidget {
  const _PolicyStep(this.c);
  final PrivateCarController c;

  @override
  Widget build(BuildContext context) {
    final form = c.form;
    final ranges = form.dateRanges();
    final dateErrors = form.dateErrors();

    Widget dateField(
      String key,
      String label,
      String value, {
      bool req = false,
    }) {
      final range = ranges[key]!;
      final error = _issueFor(c, key) ?? dateErrors[key];
      return FieldBlock(
        label: label,
        required: req,
        notes: [if (error != null) FieldNote(error, error: true)],
        child: CalcDateField(
          value: value,
          first: _date(range.min),
          last: _date(range.max),
          error: error != null,
          onChanged: (v) => c.setDate(key, v),
        ),
      );
    }

    final ageError = _issueFor(c, 'vehicleAgeDisplay');
    final readback = form.vehicleAgeReadback;

    return CalcSection(
      children: [
        dateField('purchDate', 'Purchase Date', form.purchDate),
        dateField('startDate', 'Policy Start Date', form.startDate),
        if (form.cover.isStandalone)
          dateField('policyEnd', 'Policy End Date', form.policyEnd, req: true),
        if (form.cover.isStandalone)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: FieldNote(
              'Editable suggestion from purchase date and the configured '
              'bundled TP term. Verify actual TP cover and expiry against the '
              'existing policy. Standalone OD is short-period rated.',
            ),
          ),
        FieldBlock(
          label: 'Vehicle Age (completed years)',
          notes: [
            if (form.ageEntryRefused)
              const FieldNote(PrivateCarForm.ageEntryMessage, error: true)
            else if (ageError != null)
              FieldNote(ageError, error: true),
            const FieldNote(
              'Count only full years. A vehicle bought 5 years 8 months ago '
              'is 5.',
            ),
            if (readback.isNotEmpty) FieldNote(readback, warn: true),
            FieldNote(form.vehicleAgeStatus),
            if (form.canRestoreAutoAge)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: c.restoreAutoAge,
                  child: const Text('Use the dates'),
                ),
              ),
          ],
          child: CalcTextField(
            value: form.vehicleAgeDisplay,
            hint: 'e.g. 5',
            numeric: true,
            decimal: false,
            error: form.ageEntryRefused || ageError != null,
            onChanged: (v) => form.vehicleAgeDisplay = v,
            onSubmitted: c.setManualAge,
            onFocusLost: c.setManualAge,
          ),
        ),
        if (form.advanced) ...[
          FieldBlock(
            label: 'Is Driving School Vehicle',
            child: SegmentedChoice(
              options: const ['No', 'Yes'],
              value: form.isDrivingSchool,
              onChanged: (v) => c.edit((f) => f.isDrivingSchool = v),
            ),
          ),
          FieldBlock(
            label: 'Geographical Extension',
            child: CalcDropdown(
              options: [for (final o in geoExtensionOptions) (o, o)],
              value: form.geoExt,
              onChanged: (v) => c.edit((f) => f.geoExt = v),
            ),
          ),
        ],
      ],
    );
  }
}

// =============================================================================
// Step 4 - IDV & discounts
// =============================================================================

class _IdvStep extends StatelessWidget {
  const _IdvStep(this.c);
  final PrivateCarController c;

  @override
  Widget build(BuildContext context) {
    final form = c.form;
    final isEv = form.fuelType == 'EV';
    return CalcSection(
      children: [
        if (form.cover.isBundled) ..._bundledIdv(form) else ..._idv(form),
        FieldBlock(
          label: 'OD Discount %',
          notes: [if (c.odLimitHint.isNotEmpty) FieldNote(c.odLimitHint)],
          child: CalcTextField(
            value: form.odDiscount,
            numeric: true,
            hint: '0',
            onChanged: (v) => c.edit((f) => f.odDiscount = v, delayMs: 300),
          ),
        ),
        FieldBlock(
          label: 'Anti-Theft Device',
          notes: const [
            FieldNote('Verify that an eligible anti-theft device is fitted.'),
          ],
          child: SegmentedChoice(
            options: const ['No', 'Yes'],
            value: form.antiTheft,
            onChanged: (v) => c.edit((f) => f.antiTheft = v),
          ),
        ),
        FieldBlock(
          label: 'NCB %',
          child: SegmentedChoice(
            options: ncbOptions,
            value: form.ncb,
            onChanged: (v) => c.edit((f) => f.ncb = v, delayMs: 100),
          ),
        ),
        if (form.advanced) ...[
          FieldBlock(
            label: 'Voluntary Deductible',
            child: CalcDropdown(
              options: [for (final o in voluntaryDeductibleOptions) (o, o)],
              value: form.voluntaryDeduct,
              onChanged: (v) => c.edit((f) => f.voluntaryDeduct = v),
            ),
          ),
          FieldBlock(
            label: 'Electrical Fittings SI',
            child: CalcTextField(
              value: form.elecFittings,
              numeric: true,
              hint: '0',
              onChanged: (v) => c.edit((f) => f.elecFittings = v, delayMs: 400),
            ),
          ),
          FieldBlock(
            label: 'Additional Towing Coverage',
            notes: [
              if ((double.tryParse(form.basicTowingSi) ?? 0) >
                  towingCoverageMax)
                const FieldNote('Maximum amount allowed is ₹1500', error: true),
            ],
            child: CalcTextField(
              value: form.basicTowingSi,
              numeric: true,
              hint: 'Max 1500',
              onChanged:
                  (v) => c.edit((f) => f.basicTowingSi = v, delayMs: 600),
              onFocusLost: (v) => c.edit((f) => f.setTowing(v)),
            ),
          ),
          if (!isEv)
            FieldBlock(
              label: 'External CNG/LPG Kit SI',
              notes: [
                if ((double.tryParse(form.cngKit) ?? 0) > 0 &&
                    (double.tryParse(form.cngKit) ?? 0) < cngKitMinimum)
                  const FieldNote(
                    'Minimum Sum Insured is ₹10,000',
                    error: true,
                  ),
              ],
              child: CalcTextField(
                value: form.cngKit,
                numeric: true,
                enabled: form.biFuel != 'Yes',
                hint:
                    form.biFuel == 'Yes'
                        ? 'Not available with Inbuilt Bi-Fuel'
                        : 'Minimum 10,000',
                onChanged: (v) => c.edit((f) => f.cngKit = v, delayMs: 600),
              ),
            ),
        ],
      ],
    );
  }

  List<Widget> _bundledIdv(PrivateCarForm form) {
    final error = _issueFor(c, 'exShowroomPrice');
    return [
      FieldBlock(
        label: 'Ex-showroom Price',
        required: true,
        notes: [
          if (error != null) FieldNote(error, error: true),
          const FieldNote(
            "A new vehicle's IDV is worked out from it when the quote is "
            'priced.',
          ),
        ],
        child: CalcTextField(
          value: form.exShowroomPrice,
          numeric: true,
          error: error != null,
          onChanged: (v) => c.edit((f) => f.exShowroomPrice = v, delayMs: 400),
        ),
      ),
      FieldBlock(
        label: 'New IDV',
        child: CalcTextField(
          value: form.newIdv,
          readOnly: true,
          hint: 'Worked out when priced',
          onChanged: (_) {},
        ),
      ),
    ];
  }

  List<Widget> _idv(PrivateCarForm form) {
    final idvError = _issueFor(c, 'newIdv');
    final depError = _issueFor(c, 'depreciation');
    final dep = double.tryParse(form.depreciation.trim());
    final sliderUsable =
        form.depreciation.trim().isEmpty ||
        (dep != null && dep >= 0 && dep <= depreciationSliderMax);
    final idvText =
        double.tryParse(form.newIdv) == null
            ? 'not worked out yet'
            : formatRupees(double.parse(form.newIdv));
    return [
      FieldBlock(
        label: 'Old IDV',
        child: CalcTextField(
          value: form.oldIdv,
          numeric: true,
          onChanged: (v) => c.edit((f) => f.setOldIdv(v), delayMs: 400),
        ),
      ),
      FieldBlock(
        label: 'Depreciation %',
        notes: [
          if (depError != null) FieldNote(depError, error: true),
          FieldNote(
            'Depreciation ${form.depreciation.trim().isEmpty ? '0% (box blank)' : '${form.depreciation.trim()}%'}'
            ' · New IDV $idvText',
          ),
          if (!sliderUsable)
            FieldNote(
              dep == null
                  ? 'Not a number. Type a percentage such as 12.5; the slider '
                      'covers 0–25%.'
                  : 'Outside slider range (0–25%). ${form.depreciation.trim()}% '
                      'is kept exactly as typed.',
              warn: true,
            ),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CalcTextField(
              value: form.depreciation,
              numeric: true,
              hint: '0',
              error: depError != null,
              onChanged:
                  (v) => c.edit((f) => f.setDepreciation(v), delayMs: 300),
            ),
            if (sliderUsable)
              Slider(
                value: (dep ?? 0).clamp(0, depreciationSliderMax).toDouble(),
                max: depreciationSliderMax,
                divisions: 250,
                label: '${(dep ?? 0).toStringAsFixed(1)}%',
                onChanged: (v) {
                  // Tenths, written the way an agent would type them: 5, 12.5.
                  final tenths = (v * 10).round();
                  final text =
                      tenths % 10 == 0
                          ? '${tenths ~/ 10}'
                          : (tenths / 10).toStringAsFixed(1);
                  c.edit((f) => f.setDepreciation(text), delayMs: 300);
                },
              ),
          ],
        ),
      ),
      FieldBlock(
        label: 'New IDV',
        required: true,
        notes: [
          if (idvError != null) FieldNote(idvError, error: true),
          if (form.newIdvIncomplete)
            const FieldNote(
              'Complete or clear New IDV before pricing or saving.',
              warn: true,
            ),
        ],
        child: CalcTextField(
          value: form.newIdv,
          numeric: true,
          error: idvError != null,
          onChanged: (v) => c.edit((f) => f.setNewIdv(v), delayMs: 400),
        ),
      ),
    ];
  }
}

// =============================================================================
// Step 5 - Add-ons
// =============================================================================

class _AddonsStep extends StatelessWidget {
  const _AddonsStep(this.c);
  final PrivateCarController c;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final form = c.form;
    final hidden = form.hiddenAddons;
    final visible = [
      for (final def in form.addonList)
        if (!hidden.contains(def.id)) def,
    ];
    final selected = visible.where(form.isAddonOn).toList();
    final available = visible.where((d) => !form.isAddonOn(d)).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (c.addonNotice != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              c.addonNotice!,
              style: TextStyle(color: colors.textMuted, fontSize: 12),
            ),
          ),
        if (form.cover.isStandalone && form.advanced && form.unnamedPa == 'Yes')
          NoticeBanner(
            text:
                'The existing Unnamed PA selection excludes High Value PA. '
                'Regular Liability & PA is not used for standalone OD.',
            action: OutlinedButton(
              onPressed: () => c.edit((f) => f.unnamedPa = 'No'),
              child: const Text('Clear inactive Unnamed PA'),
            ),
          ),
        CalcSection(
          title: 'Selected Add-ons',
          subtitle: 'Included in your request',
          children: [
            if (selected.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  'No add-ons selected.',
                  style: TextStyle(color: colors.textMuted, fontSize: 13),
                ),
              ),
            for (final def in selected) _AddonCard(c: c, def: def),
          ],
        ),
        CalcSection(
          title: 'Browse Add-ons',
          subtitle:
              '${available.length} available. Prices appear after '
              'calculation.',
          children: [
            if (available.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  'No additional add-ons are available for this vehicle.',
                  style: TextStyle(color: colors.textMuted, fontSize: 13),
                ),
              ),
            for (final def in available) _AddonCard(c: c, def: def),
          ],
        ),
      ],
    );
  }
}

class _AddonCard extends StatelessWidget {
  const _AddonCard({required this.c, required this.def});

  final PrivateCarController c;
  final AddonDef def;

  /// The add-on's price in the current result (`refreshAddonPresentation`).
  String _priceText() {
    if (!c.isCurrent || c.result == null) {
      return switch (c.premiumState) {
        PremiumState.refused ||
        PremiumState.date ||
        PremiumState.offline => 'Price unavailable',
        _ => c.hasRealCalculation ? 'Updating…' : 'Price after calculation',
      };
    }
    final r = c.result!;
    final Object? amount;
    if (def.isWarCover) {
      amount = r['war_risk'];
    } else {
      final breakdown = r['addon_breakdown'];
      amount = breakdown is Map ? breakdown[def.code] : null;
    }
    return amount is num
        ? formatRupees(amount)
        : 'Not included in priced result';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final form = c.form;
    final on = form.isAddonOn(def);
    final blocked = def.id == 'highValuePa' && form.highValuePaBlocked;
    final note = c.discountNotes[def.id];

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: on ? colors.primary.withValues(alpha: 0.08) : colors.inputBg,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: on ? colors.primary : colors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CheckboxListTile(
              value: on,
              dense: true,
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: const EdgeInsets.only(left: 4, right: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              onChanged: blocked ? null : (v) => c.setAddon(def, v ?? false),
              title: Text(
                def.label,
                style: TextStyle(
                  color: colors.textMain,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
              subtitle:
                  blocked
                      ? Text(
                        'Only one occupant PA cover per policy.',
                        style: TextStyle(
                          color: colors.textMuted,
                          fontSize: 11.5,
                        ),
                      )
                      : null,
              secondary:
                  on
                      ? Text(
                        _priceText(),
                        style: TextStyle(
                          color: colors.textSecondary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      )
                      : null,
            ),
            if (on && _hasConfig)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (def.select != null)
                      FieldBlock(
                        label: def.select!.label,
                        child: CalcDropdown(
                          options: def.select!.options,
                          value: form.addonOptions[def.select!.key]!,
                          onChanged:
                              (v) => c.edit(
                                (f) => f.addonOptions[def.select!.key] = v,
                              ),
                        ),
                      ),
                    if (def.extraToggleLabel != null)
                      CheckboxListTile(
                        value: form.batteryNoClaimLimit,
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        title: Text(
                          def.extraToggleLabel!,
                          style: TextStyle(
                            color: colors.textSecondary,
                            fontSize: 12.5,
                          ),
                        ),
                        onChanged:
                            (v) => c.edit(
                              (f) => f.batteryNoClaimLimit = v ?? false,
                            ),
                      ),
                    if (def.discount)
                      FieldBlock(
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
                          value: form.discountPct[def.id] ?? '',
                          numeric: true,
                          hint: switch (form.discountMax[def.id]) {
                            null => 'Max',
                            final m when m > 0 => 'Max $m',
                            _ => '0',
                          },
                          onChanged: (v) => c.setAddonDiscount(def.id, v),
                          onFocusLost: (_) => c.restoreAddonDiscount(def.id),
                        ),
                      ),
                    if (def.extraField != null)
                      FieldBlock(
                        label: def.extraField!.$2,
                        child: CalcTextField(
                          value: form.addonOptions[def.extraField!.$1]!,
                          numeric: true,
                          onChanged:
                              (v) => c.edit(
                                (f) => f.addonOptions[def.extraField!.$1] = v,
                                delayMs: 300,
                              ),
                        ),
                      ),
                    if (def.confirmSeating && !form.highValuePaConfirmed)
                      NoticeBanner(
                        text:
                            'Is the seating capacity '
                            '(${form.addonOptions['highValuePaSeats']!.isEmpty ? '5' : form.addonOptions['highValuePaSeats']}) '
                            'correct?',
                        action: OutlinedButton.icon(
                          onPressed: c.confirmHighValuePaSeating,
                          icon: const Icon(Icons.check, size: 16),
                          label: const Text('Confirm'),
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

  bool get _hasConfig =>
      def.select != null ||
      def.extraToggleLabel != null ||
      def.discount ||
      def.extraField != null ||
      def.confirmSeating;
}

// =============================================================================
// Step 6 - Liability & PA
// =============================================================================

class _LiabilityStep extends StatelessWidget {
  const _LiabilityStep(this.c);
  final PrivateCarController c;

  @override
  Widget build(BuildContext context) {
    final form = c.form;
    final bundled = form.cover.isBundled;
    return CalcSection(
      children: [
        FieldBlock(
          label: 'CPA Owner Driver',
          child: SegmentedChoice(
            options: const ['No', 'Yes'],
            value: form.cpaOwner,
            onChanged: (v) => c.edit((f) => f.cpaOwner = v),
          ),
        ),
        FieldBlock(
          label: 'CPA Duration',
          notes: [
            if (!bundled)
              const FieldNote('3 Years is for bundled covers only.'),
          ],
          child: SegmentedChoice(
            options: bundled ? const ['1 Year', '3 Years'] : const ['1 Year'],
            value: form.cpaDuration,
            onChanged: (v) => c.edit((f) => f.setCpaDuration(v)),
          ),
        ),
        FieldBlock(
          label: 'LL to Paid Driver',
          child: SegmentedChoice(
            options: const ['No', 'Yes'],
            value: form.llPaidDriver,
            onChanged: (v) => c.edit((f) => f.llPaidDriver = v),
          ),
        ),
        if (form.advanced) ...[
          FieldBlock(
            label: 'Restrict TPPD Limit',
            child: SegmentedChoice(
              options: const ['No', 'Yes'],
              value: form.restrictTppd,
              onChanged: (v) => c.edit((f) => f.restrictTppd = v),
            ),
          ),
          FieldBlock(
            label: 'PA to Paid Driver',
            child: SegmentedChoice(
              options: const ['No', 'Yes'],
              value: form.paPaidDriver,
              onChanged: (v) => c.edit((f) => f.paPaidDriver = v),
            ),
          ),
          if (form.paPaidDriver == 'Yes')
            FieldBlock(
              label: 'PA Paid Driver SI (capped at 2,00,000)',
              child: CalcTextField(
                value: form.paPaidSi,
                numeric: true,
                onChanged: (v) => c.edit((f) => f.paPaidSi = v, delayMs: 400),
              ),
            ),
          FieldBlock(
            label: 'PA for Unnamed Passenger',
            notes: [
              if (form.unnamedPaBlocked)
                const FieldNote('Only one occupant PA cover per policy.'),
            ],
            child: SegmentedChoice(
              options: const ['No', 'Yes'],
              value: form.unnamedPa,
              enabled: !form.unnamedPaBlocked,
              onChanged: (v) => c.edit((f) => f.unnamedPa = v),
            ),
          ),
          if (form.unnamedPa == 'Yes') ...[
            FieldBlock(
              label: 'Unnamed PA SI (per person)',
              child: CalcTextField(
                value: form.unnamedPaSi,
                numeric: true,
                onChanged:
                    (v) => c.edit((f) => f.unnamedPaSi = v, delayMs: 400),
              ),
            ),
            FieldBlock(
              label: 'Number of Occupants',
              child: CalcTextField(
                value: form.unnamedPaSeats,
                numeric: true,
                decimal: false,
                onChanged:
                    (v) => c.edit((f) => f.unnamedPaSeats = v, delayMs: 400),
              ),
            ),
          ],
        ],
      ],
    );
  }
}
