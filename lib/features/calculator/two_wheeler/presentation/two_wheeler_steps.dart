import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../presentation/widgets/calc_fields.dart';
import '../domain/two_wheeler_form.dart';
import '../domain/two_wheeler_rules.dart';
import 'two_wheeler_controller.dart';

/// The six wizard steps. Each mirrors the HTML the web's
/// `renderDynamicInterfaceElements()` builds for it (step 1 is static HTML,
/// s2..s6 are built there), with the same fields, defaults and Basic/Advanced
/// visibility.
class TwoWheelerStep extends StatelessWidget {
  const TwoWheelerStep({super.key, required this.controller, this.step});

  final TwoWheelerController controller;

  /// Which step to draw; the wizard's current step when null. The Stacked and
  /// List layouts draw every step at once.
  final int? step;

  @override
  Widget build(BuildContext context) {
    return switch (step ?? controller.step) {
      1 => _CoverStep(controller),
      2 => _VehicleStep(controller),
      3 => _PolicyStep(controller),
      4 => _IdvStep(controller),
      5 => _AddonsStep(controller),
      _ => _LiabilityStep(controller),
    };
  }
}

const _noYes = ['No', 'Yes'];

/// A step's fields, without a card of their own: the step card around them
/// carries the title (`.wizard-node-view`).
class _Fields extends StatelessWidget {
  const _Fields({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: children,
  );
}

/// The web's `<select class="modern-select">`: every choice is a dropdown.
Widget _select(
  List<String> options,
  String value,
  ValueChanged<String> onChanged,
) => CalcDropdown(
  options: [for (final o in options) (o, o)],
  value: value,
  onChanged: onChanged,
);

DateTime _date(String iso) => TwoWheelerForm.parseIso(iso) ?? DateTime.now();

// =============================================================================
// Step 1 - Coverage
// =============================================================================

class _CoverStep extends StatelessWidget {
  const _CoverStep(this.c);
  final TwoWheelerController c;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final form = c.form;
    final banner = form.coverBlockedBanner;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (form.advancedVoidedNotice != null)
          NoticeBanner(
            text: form.advancedVoidedNotice!,
            color: colors.warning,
            icon: Icons.info_outline,
            onDismiss: c.dismissAdvancedNotice,
          ),
        const FieldLabel('Select Coverage Type'),
        const SizedBox(height: 4),
        // .cover-selection-grid: two tiles a row, 10px apart.
        for (var i = 0; i < TwCover.values.length; i += 2)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final cover in TwCover.values.skip(i).take(2)) ...[
                    if (cover != TwCover.values[i]) const SizedBox(width: 10),
                    Expanded(
                      child: _CoverCard(
                        cover: cover,
                        selected: form.cover == cover,
                        block: form.blockedCovers[cover],
                        onTap: () => c.selectCover(cover),
                      ),
                    ),
                  ],
                  if (i + 1 >= TwCover.values.length) ...[
                    const SizedBox(width: 10),
                    const Expanded(child: SizedBox()),
                  ],
                ],
              ),
            ),
          ),
        if (banner != null)
          NoticeBanner(
            text: banner,
            color: colors.danger,
            icon: Icons.warning_amber_rounded,
          ),
        if (form.coverChangedNotice != null)
          NoticeBanner(
            text: form.coverChangedNotice!,
            color: colors.warning,
            icon: Icons.info_outline,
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
    required this.block,
    required this.onTap,
  });

  final TwCover cover;
  final bool selected;
  final TwCoverAgeBlock? block;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accent = colors.shellAccent;
    final enabled = block == null;
    final dark = Theme.of(context).brightness == Brightness.dark;
    // .cover-card / .cover-card.selected: a pale tile, 14px corners; the
    // chosen one tinted and outlined in the accent, title and line in it too.
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Material(
        color:
            selected
                ? accent.withValues(alpha: 0.12)
                : dark
                ? colors.bgControl
                : const Color(0xFFF8FAFC),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: selected ? accent : const Color(0xFFCBD5E1)),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: enabled ? onTap : null,
          child: Container(
            constraints: const BoxConstraints(minHeight: 94),
            padding: const EdgeInsets.fromLTRB(11, 12, 11, 12),
            alignment: Alignment.centerLeft,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  cover.label,
                  style: TextStyle(
                    color: selected ? accent : colors.textMain,
                    fontSize: 13.6,
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  cover.description,
                  style: TextStyle(
                    color: selected ? accent : colors.textMuted,
                    fontSize: 11.2,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                    height: 1.3,
                  ),
                ),
                if (block != null) ...[
                  const SizedBox(height: 4),
                  // The card's `title`: `coverBlockedTitle`.
                  Text(
                    '${cover.label} ${block!.reason}.',
                    style: TextStyle(
                      color: colors.warning,
                      fontSize: 10.5,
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
  final TwoWheelerController c;

  @override
  Widget build(BuildContext context) {
    final form = c.form;
    return _Fields(
      children: [
        FieldBlock(
          label: 'Zone',
          child: _select(
            twZoneOptions,
            form.zone,
            (v) => c.edit((f) => f.zone = v),
          ),
        ),
        FieldBlock(
          label: 'Engine Type',
          child: _select(
            twFuelOptions,
            form.fuelType,
            (v) => c.edit((f) => f.fuelType = v),
          ),
        ),
        FieldBlock(
          label: 'Engine CC / kW',
          child: CalcTextField(
            value: form.engineCc,
            numeric: true,
            hint: form.isElectric ? 'e.g. 3 (kW)' : 'e.g. 150 (cc)',
            onChanged: (v) => c.edit((f) => f.engineCc = v, delayMs: 400),
          ),
        ),
        FieldBlock(
          label: 'Divyangjan Vehicle',
          child: _select(
            _noYes,
            form.divyangjan,
            (v) => c.edit((f) => f.divyangjan = v),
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
  final TwoWheelerController c;

  @override
  Widget build(BuildContext context) {
    final form = c.form;
    final ranges = form.dateRanges();
    final errors = form.dateErrors();

    Widget dateField(
      String key,
      String label,
      String value,
      void Function(TwoWheelerForm f, String v) set, {
      bool req = false,
      List<Widget> notes = const [],
    }) {
      final range = ranges[key]!;
      final error = errors[key];
      return FieldBlock(
        label: label,
        required: req,
        notes: [if (error != null) FieldNote(error, error: true), ...notes],
        child: CalcDateField(
          value: value,
          first: _date(range.min),
          last: _date(range.max),
          error: error != null,
          onChanged: (v) => c.edit((f) => set(f, v)),
        ),
      );
    }

    final readback = form.vehicleAgeReadback;
    return _Fields(
      children: [
        dateField(
          'purchDate',
          'Purchase Date',
          form.purchDate,
          (f, v) => f.setPurchDate(v),
        ),
        dateField(
          'startDate',
          'Risk Start Date',
          form.startDate,
          (f, v) => f.setStartDate(v),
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
            value: form.vehicleAgeDisplay,
            hint: 'e.g. 5',
            onChanged: (v) => form.vehicleAgeDisplay = v,
            onSubmitted: (v) => c.edit((f) => f.setManualAge(v)),
            onFocusLost: (v) => c.edit((f) => f.setManualAge(v)),
          ),
        ),
        // Standalone OD is short-period rated on the OD side, so it cannot be
        // priced without an end date.
        if (form.cover.isStandalone)
          dateField(
            'endDate',
            'Policy End Date',
            form.endDate,
            (f, v) => f.setEndDate(v),
            req: true,
            notes: const [
              FieldNote('Required - the OD side is short-period rated.'),
            ],
          ),
        FieldBlock(
          label: 'Geographical Extension',
          child: CalcDropdown(
            options: [for (final o in twGeoExtensionOptions) (o, o)],
            value: form.geoExt,
            onChanged: (v) => c.edit((f) => f.geoExt = v),
          ),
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
  final TwoWheelerController c;

  @override
  Widget build(BuildContext context) {
    final form = c.form;
    return _Fields(
      children: [
        if (form.cover.isBundled) ...[
          FieldBlock(
            label: 'Ex-showroom Price',
            notes: const [
              FieldNote(
                "A new vehicle's IDV is worked out from it when the quote is "
                'priced.',
              ),
            ],
            child: CalcTextField(
              value: form.exShowroomPrice,
              numeric: true,
              onChanged:
                  (v) => c.edit((f) => f.exShowroomPrice = v, delayMs: 400),
            ),
          ),
          FieldBlock(
            label: 'New IDV',
            child: CalcTextField(
              value: form.newIdv,
              readOnly: true,
              onChanged: (_) {},
            ),
          ),
        ] else ...[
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
            child: CalcTextField(
              value: form.depreciation,
              numeric: true,
              hint: '0',
              onChanged:
                  (v) => c.edit((f) => f.setDepreciation(v), delayMs: 300),
            ),
          ),
          FieldBlock(
            label: 'New IDV',
            child: CalcTextField(
              value: form.newIdv,
              numeric: true,
              onChanged: (v) => c.edit((f) => f.setNewIdv(v), delayMs: 400),
            ),
          ),
        ],
        FieldBlock(
          label: 'OD Discount %',
          notes: [if (c.odLimitHint.isNotEmpty) FieldNote(c.odLimitHint)],
          child: CalcTextField(
            value: form.odDiscount,
            numeric: true,
            hint: '0',
            onChanged: (v) => c.edit((f) => f.odDiscount = v, delayMs: 400),
          ),
        ),
        FieldBlock(
          label: 'NCB %',
          child: _select(
            twNcbOptions,
            form.ncb,
            (v) => c.edit((f) => f.ncb = v, delayMs: 100),
          ),
        ),
        if (form.advanced) ...[
          FieldBlock(
            label: 'Voluntary Deductible',
            child: CalcDropdown(
              options: [for (final o in twVoluntaryDeductibleOptions) (o, o)],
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
        ],
      ],
    );
  }
}

// =============================================================================
// Step 5 - Add-ons
// =============================================================================

class _AddonsStep extends StatelessWidget {
  const _AddonsStep(this.c);
  final TwoWheelerController c;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final form = c.form;
    if (!form.cover.allowsAddons) {
      return const FieldNote(
        'Add-on covers are not available for this policy type. Add-ons '
        'are only available for Bundled Enh., Enhancement, or Standalone '
        'OD + cover. Select one of these in Step 1 to access add-on '
        'options.',
      );
    }
    return _Fields(
      children: [
        for (final a in form.addonList)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _AddonCard(c: c, addon: a, colors: colors),
          ),
      ],
    );
  }
}

class _AddonCard extends StatelessWidget {
  const _AddonCard({
    required this.c,
    required this.addon,
    required this.colors,
  });

  final TwoWheelerController c;
  final TwAddon addon;
  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    final form = c.form;
    final on = form.addons.contains(addon.id);
    return Material(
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
            onChanged:
                (v) => c.edit(
                  (f) => f.setAddon(addon.id, v ?? false),
                  delayMs: 100,
                ),
            title: Text(
              addon.label,
              style: TextStyle(
                color: colors.textMain,
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
          ),
          // Road Tax Cover rates on the ENTERED road tax amount, so it cannot
          // be priced from a bare checkbox.
          if (on && addon.id == 'roadTaxCover')
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
              child: CalcTextField(
                value: form.roadTaxAmount,
                numeric: true,
                hint: 'Road tax amount (required)',
                onChanged:
                    (v) => c.edit((f) => f.roadTaxAmount = v, delayMs: 400),
              ),
            ),
          // Roadside Assistance is a flat charge that differs by variant.
          if (on && addon.id == 'rsa')
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
              child: FieldBlock(
                label: 'Cover',
                child: CalcDropdown(
                  options: [for (final o in twRsaCoverOptions) (o, o)],
                  value: form.rsaCover,
                  onChanged: (v) => c.edit((f) => f.rsaCover = v),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// =============================================================================
// Step 6 - Liability & PA
// =============================================================================

class _LiabilityStep extends StatelessWidget {
  const _LiabilityStep(this.c);
  final TwoWheelerController c;

  @override
  Widget build(BuildContext context) {
    final form = c.form;
    return _Fields(
      children: [
        FieldBlock(
          label: 'PA Owner Driver',
          child: _select(
            const ['Yes', 'No'],
            form.paOwner,
            (v) => c.edit((f) => f.paOwner = v),
          ),
        ),
        // The 5-year tier is offered on bundled products only.
        if (form.cover.isBundled)
          FieldBlock(
            label: 'PA Owner Term',
            child: CalcDropdown(
              options: [for (final o in twPaOwnerTermOptions) (o, o)],
              value: form.paOwnerTerm,
              onChanged: (v) => c.edit((f) => f.paOwnerTerm = v),
            ),
          )
        else
          FieldBlock(
            label: 'PA Owner Term',
            notes: const [FieldNote('5-year cover is bundled products only.')],
            child: CalcTextField(
              value: '1 Year',
              readOnly: true,
              onChanged: (_) {},
            ),
          ),
        FieldBlock(
          label: 'Unnamed PA',
          child: _select(
            _noYes,
            form.unnamedPa,
            (v) => c.edit((f) => f.unnamedPa = v),
          ),
        ),
        if (form.unnamedPa == 'Yes')
          FieldBlock(
            label: 'Sum Insured per Person',
            notes: const [FieldNote('Covers 2 persons: rider and pillion.')],
            child: CalcDropdown(
              options: twUnnamedPaSiOptions,
              value: form.unnamedPaSi,
              onChanged: (v) => c.edit((f) => f.unnamedPaSi = v),
            ),
          ),
        FieldBlock(
          label: 'Restrict TPPD to Statutory Limit',
          child: _select(
            _noYes,
            form.restrictTppd,
            (v) => c.edit((f) => f.restrictTppd = v),
          ),
        ),
      ],
    );
  }
}
