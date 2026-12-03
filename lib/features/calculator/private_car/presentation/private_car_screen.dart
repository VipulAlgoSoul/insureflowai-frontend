import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/format/money.dart';
import '../../../../core/theme/app_colors.dart';
import '../../data/calculator_repository.dart';
import '../../presentation/widgets/calc_fields.dart';
import '../domain/private_car_rules.dart';
import 'private_car_controller.dart';
import 'private_car_steps.dart';

/// The Private Car calculator: the web page's wizard layout on a phone.
///
/// Inputs (six steps, skipped ones greyed out) -> Review premium ->
/// Customer & save. A price is fetched from the server as inputs change and
/// shown in the bar at the bottom; nothing is priced on the device.
class PrivateCarScreen extends StatelessWidget {
  const PrivateCarScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create:
          (context) => PrivateCarController(
            repository: context.read<CalculatorRepository>(),
          ),
      child: const _PrivateCarView(),
    );
  }
}

class _PrivateCarView extends StatelessWidget {
  const _PrivateCarView();

  @override
  Widget build(BuildContext context) {
    final c = context.watch<PrivateCarController>();
    final colors = context.colors;

    // The web titles step 1 with the product and later steps with the
    // step's own name.
    final title = switch (c.view) {
      FinalView.inputs when c.step == c.activeSteps.first =>
        'Private Car Calculator',
      FinalView.inputs => privateCarStepTitles[c.step - 1],
      FinalView.review => 'Review premium',
      FinalView.customer => 'Customer & save',
    };

    return PopScope(
      // Back steps backwards through the wizard before leaving the screen,
      // and never while a save is in flight.
      canPop: !c.saving && !c.canGoBack,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !c.saving && c.canGoBack) c.back();
      },
      child: Scaffold(
        backgroundColor: colors.bgMain,
        appBar: AppBar(
          title: Text(title),
          actions: [
            if (c.view == FinalView.inputs) _DetailLevelMenu(c: c),
            const SizedBox(width: 12),
          ],
        ),
        body: TitleCaseLabels(
          child: Column(
            children: [
              if (c.view == FinalView.inputs) _StepTracker(c: c),
              Expanded(
                child: GestureDetector(
                  onTap: () => FocusScope.of(context).unfocus(),
                  behavior: HitTestBehavior.translucent,
                  child: ListView(
                    key: ValueKey('${c.view}-${c.step}'),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                    children: [
                      if (c.issue != null && c.view == FinalView.inputs)
                        NoticeBanner(
                          text: c.issue!.message,
                          color: colors.danger,
                          icon: Icons.error_outline,
                        ),
                      switch (c.view) {
                        FinalView.inputs => PrivateCarStep(controller: c),
                        FinalView.review => _ReviewView(c: c),
                        FinalView.customer => _CustomerView(c: c),
                      },
                    ],
                  ),
                ),
              ),
              CalcBottomBar(inline: true, child: _PremiumBar(c: c)),
              if (c.view == FinalView.inputs) _WizardActions(c: c),
            ],
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// Step tracker
// =============================================================================

/// The web's compact Basic / Advanced switch (`.pc-mode-select`).
class _DetailLevelMenu extends StatelessWidget {
  const _DetailLevelMenu({required this.c});
  final PrivateCarController c;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final advanced = c.form.advanced;
    return PopupMenuButton<bool>(
      tooltip: 'Detail level',
      initialValue: advanced,
      onSelected: c.setAdvanced,
      color: colors.bgCard,
      itemBuilder:
          (_) => const [
            PopupMenuItem(value: false, child: Text('Basic')),
            PopupMenuItem(value: true, child: Text('Advanced')),
          ],
      child: Container(
        height: 44,
        padding: const EdgeInsets.only(left: 14, right: 8),
        decoration: BoxDecoration(
          color: colors.bgCard,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              advanced ? 'Advanced' : 'Basic',
              style: TextStyle(
                color: colors.textMain,
                fontSize: 15,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.expand_more, size: 20, color: colors.textMain),
          ],
        ),
      ),
    );
  }
}

/// Short names under the step dots, as the web's `.step-dot` labels.
const _stepShortNames = ['Cover', 'Vehicle', 'Policy', 'IDV', 'Add-ons', 'PA'];

class _StepTracker extends StatelessWidget {
  const _StepTracker({required this.c});
  final PrivateCarController c;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      decoration: BoxDecoration(
        color: colors.bgNav,
        border: Border(bottom: BorderSide(color: colors.border)),
      ),
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
      child: Stack(
        children: [
          // The thin rule the dots sit on.
          Positioned(
            left: 30,
            right: 30,
            top: 15,
            child: Container(height: 1.5, color: colors.border),
          ),
          Row(
            children: [
              for (var s = 1; s <= 6; s++)
                Expanded(
                  child: _StepDot(
                    number: s,
                    active: s == c.step,
                    done: s < c.step && !c.form.stepSkipped(s),
                    skipped: c.form.stepSkipped(s),
                    onTap: () => c.jumpTo(s),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StepDot extends StatelessWidget {
  const _StepDot({
    required this.number,
    required this.active,
    required this.done,
    required this.skipped,
    required this.onTap,
  });

  final int number;
  final bool active;
  final bool done;
  final bool skipped;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final muted = skipped ? colors.textMuted.withValues(alpha: 0.5) : null;
    return Semantics(
      button: !skipped,
      label:
          'Step $number, ${privateCarStepTitles[number - 1]}'
          '${skipped ? ', not used for this cover' : ''}',
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: skipped ? null : onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: active ? colors.shellAccent : colors.bgCard,
                shape: BoxShape.circle,
                border: Border.all(
                  color: active ? colors.shellAccent : colors.border,
                ),
                boxShadow:
                    active
                        ? [
                          BoxShadow(
                            color: colors.shellAccent.withValues(alpha: 0.18),
                            spreadRadius: 4,
                          ),
                        ]
                        : null,
              ),
              child:
                  done
                      ? Icon(Icons.check, size: 15, color: colors.textMain)
                      : Text(
                        '$number',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: muted ?? colors.textMain,
                          decoration:
                              skipped ? TextDecoration.lineThrough : null,
                        ),
                      ),
            ),
            const SizedBox(height: 4),
            Text(
              _stepShortNames[number - 1],
              style: TextStyle(
                fontSize: 11,
                color: muted ?? (active ? colors.textMain : colors.textMuted),
                fontWeight: active ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WizardActions extends StatelessWidget {
  const _WizardActions({required this.c});
  final PrivateCarController c;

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
          if (c.step != c.activeSteps.first) ...[
            TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: colors.textSecondary,
                minimumSize: const Size(0, 50),
                textStyle: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              onPressed: c.back,
              icon: const Icon(Icons.arrow_back, size: 18),
              label: const Text('Back'),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            flex: 2,
            child: ElevatedButton(
              // The wizard's Next is coral with dark text, as on the web.
              style: ElevatedButton.styleFrom(
                foregroundColor: colors.textMain,
                minimumSize: const Size.fromHeight(50),
              ),
              onPressed: () {
                FocusScope.of(context).unfocus();
                c.next();
              },
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      c.isLastStep ? 'Review premium' : 'Next',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(Icons.arrow_forward, size: 19),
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
// Premium bar + breakup
// =============================================================================

/// The figures the web's premium panel derives from the result
/// (`updatePremiumPanel`).
class _Summary {
  _Summary(Map<String, dynamic> r)
    : total = r['total_premium'],
      net = r['net_premium'],
      gst = r['gst'],
      grossOd = r['gross_base_od'],
      odDiscount = r['od_disc_amt'],
      ncb = r['ncb_amt'],
      tpTotal = r['tp_total'] {
    final net = _n(r['net_premium']);
    final od = _n(r['od_premium']);
    final tp = _n(r['tp_total']);
    final pct =
        r['short_period_pct'] is num ? r['short_period_pct'] as num : 100;
    if (net != null && od != null && tp != null) {
      final outsideOd = net - od - tp;
      final addons =
          outsideOd >= 0.005
              ? outsideOd
              : (_n(r['addon_total']) ?? 0) * pct / 100;
      addonsCharged = addons;
      odTotal = net - tp - addons;
    }
  }

  static num? _n(Object? v) => v is num ? v : null;

  final Object? total;
  final Object? net;
  final Object? gst;
  final Object? grossOd;
  final Object? odDiscount;
  final Object? ncb;
  final Object? tpTotal;
  num? addonsCharged;
  num? odTotal;
}

class _PremiumBar extends StatelessWidget {
  const _PremiumBar({required this.c});
  final PrivateCarController c;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final state = c.premiumState;
    final r = c.result;
    final failed = {
      PremiumState.refused,
      PremiumState.date,
      PremiumState.offline,
    }.contains(state);

    final status = switch (state) {
      PremiumState.current => 'Total premium incl. GST',
      PremiumState.pending => 'Calculating…',
      PremiumState.stale => 'Updating…',
      PremiumState.unpriced => 'Enter details to see the premium',
      PremiumState.offline =>
        "Couldn't reach the server"
            '${c.hasRealCalculation ? ' - last price, no longer valid' : ''}',
      _ =>
        c.hasRealCalculation ? 'Last price, no longer valid' : 'Not priced yet',
    };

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
                                state == PremiumState.offline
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
                          r == null
                              ? '₹ —'
                              : moneyOrMissing(r['total_premium']),
                          style: TextStyle(
                            color:
                                state == PremiumState.current
                                    ? colors.textMain
                                    : colors.textMuted,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            decoration:
                                c.hasRealCalculation && failed
                                    ? TextDecoration.lineThrough
                                    : null,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (state == PremiumState.pending ||
                      state == PremiumState.stale)
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else if (state == PremiumState.offline)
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
              if (state == PremiumState.current && c.warnings.isNotEmpty) ...[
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

Future<void> _showBreakup(BuildContext context, PrivateCarController c) {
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
                  const SizedBox(height: 12),
                  ..._breakupLines(c, colors),
                ],
              ),
        ),
  );
}

/// The web's "Detailed Breakup" modal, line for line.
List<Widget> _breakupLines(PrivateCarController c, AppColors colors) {
  final r = c.result!;
  final f = c.form;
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

  Widget line(
    String label,
    Object? value, {
    bool minus = false,
    bool bold = false,
  }) {
    final text =
        value is num
            ? '${minus ? '- ' : ''}${formatRupees(value)}'
            : 'Not included in priced result';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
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
          Text(
            text,
            style: TextStyle(
              color: minus ? colors.success : colors.textMain,
              fontSize: 13.5,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  final odComponents = <Widget>[
    if (f.isDrivingSchool == 'Yes' && f.advanced)
      line('Driving School Loading', r['driving_school_load']),
    if (f.biFuel == 'Yes' && f.fuelType != 'EV' && f.advanced)
      line('Inbuilt Bi-Fuel', r['bifuel_od_premium']),
    if ((double.tryParse(f.basicTowingSi) ?? 0) > 0 && f.advanced)
      line('Additional Towing Coverage', r['basic_towing_premium']),
    if ((double.tryParse(f.elecFittings) ?? 0) > 0 && f.advanced)
      line('Electrical Fittings', r['electrical_premium']),
    if ((double.tryParse(f.cngKit) ?? 0) > 0 &&
        f.fuelType != 'EV' &&
        f.advanced)
      line('External CNG/LPG Kit', r['ext_cng_od_premium']),
    if (f.geoExt != 'None' && f.advanced)
      line('Geographical Extension', r['geo_extension']),
  ];

  final tpExtras = <(String, num)>[
    ('PA to Paid Driver', n('pa_premium')),
    ('PA for Unnamed Passengers', n('unnamed_pa_premium')),
    ('Inbuilt Bi-Fuel TP', n('bifuel_tp_premium')),
    ('External CNG/LPG Kit TP', n('ext_cng_tp_premium')),
    ('TPPD Restriction', -n('tppd_discount')),
  ];
  final tpNamed =
      n('tp_premium') +
      n('cpa_premium') +
      n('ll_premium') +
      tpExtras.fold<num>(0, (sum, e) => sum + e.$2);
  tpExtras.add(('Geographical Extension (TP)', n('tp_total') - tpNamed));

  final addonRows = <Widget>[
    for (final def in f.addonList)
      if (f.isAddonOn(def))
        line(
          def.label,
          def.isWarCover
              ? r['war_risk']
              : (r['addon_breakdown'] is Map
                  ? (r['addon_breakdown'] as Map)[def.code]
                  : null),
        ),
  ];

  return [
    header('Own Damage'),
    line('Basic OD', r['gross_base_od']),
    line('OD Discount', r['od_disc_amt'], minus: true),
    if (n('antitheft_disc') > 0)
      line('Anti-Theft Discount', r['antitheft_disc'], minus: true),
    if (n('voluntary_deductible_disc') > 0)
      line('Voluntary Deductible', r['voluntary_deductible_disc'], minus: true),
    line('NCB', r['ncb_amt'], minus: true),
    if (odComponents.isNotEmpty) ...[header('OD Components'), ...odComponents],
    line(
      'Net OD',
      n('basic_od') -
          n('antitheft_disc') -
          n('ncb_amt') -
          n('voluntary_deductible_disc'),
      bold: true,
    ),
    header('Add-ons'),
    if (addonRows.isEmpty)
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Text(
          'No add-ons selected',
          style: TextStyle(color: colors.textMuted, fontSize: 13),
        ),
      )
    else
      ...addonRows,
    header('Third Party'),
    line('Basic TP', r['tp_premium']),
    if (f.cpaOwner == 'Yes')
      line(
        'CPA Owner Driver - '
        '${f.cpaDuration == '3 Years' ? 'Full Policy Duration' : 'First Year'}',
        r['cpa_premium'] ?? 0,
      ),
    if (f.llPaidDriver == 'Yes')
      line('LL to Paid Driver', r['ll_premium'] ?? 0),
    for (final (label, v) in tpExtras)
      if (v.abs() >= 0.5) line(label, v.abs(), minus: v < 0),
    line('Total TP', r['tp_total'], bold: true),
    const Divider(height: 26),
    line('Net Premium', r['net_premium'], bold: true),
    line('GST', r['gst']),
    line('Total Premium', r['total_premium'], bold: true),
  ];
}

// =============================================================================
// Review
// =============================================================================

class _ReviewView extends StatelessWidget {
  const _ReviewView({required this.c});
  final PrivateCarController c;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final f = c.form;
    final r = c.result;
    final current = c.isCurrent && r != null;
    final s = r == null ? null : _Summary(r);

    String orNot(String v) => v.trim().isEmpty ? 'Not entered' : v;

    final groups = <(int, String, List<(String, String)>)>[
      (
        1,
        'Coverage',
        [
          ('Cover', f.cover.label),
          ('Detail level', f.advanced ? 'Advanced' : 'Basic'),
        ],
      ),
      (
        2,
        'Vehicle',
        [
          ('RTO Zone', f.zone),
          ('Manufacturer group', f.manufacturer),
          ('Fuel type', f.fuelType),
          (
            f.fuelType == 'EV' ? 'Motor power (kW)' : 'Engine CC',
            orNot(f.engineCc),
          ),
          if (f.advanced && f.fuelType != 'EV') ('Bi-Fuel', f.biFuel),
        ],
      ),
      (
        3,
        'Policy',
        [
          (
            'Purchase Date',
            f.purchDate.isEmpty ? 'Not entered' : _show(f.purchDate),
          ),
          (
            'Policy Start Date',
            f.startDate.isEmpty ? 'Not entered' : _show(f.startDate),
          ),
          if (f.cover.isStandalone)
            (
              'Policy End Date',
              f.policyEnd.isEmpty ? 'Not entered' : _show(f.policyEnd),
            ),
          ('Vehicle Age (completed years)', orNot(f.vehicleAgeDisplay)),
          if (f.advanced) ('Driving School Vehicle', f.isDrivingSchool),
          if (f.advanced) ('Geographical Extension', f.geoExt),
        ],
      ),
      if (!f.stepSkipped(4))
        (
          4,
          'IDV & discounts',
          [
            if (f.cover.isBundled)
              ('Ex-showroom Price', orNot(f.exShowroomPrice)),
            if (!f.cover.isBundled) ('Old IDV', orNot(f.oldIdv)),
            if (!f.cover.isBundled) ('Depreciation %', orNot(f.depreciation)),
            ('New IDV', orNot(f.newIdv)),
            ('OD Discount %', orNot(f.odDiscount)),
            ('Anti-Theft Device', f.antiTheft),
            ('NCB %', f.ncb),
            if (f.advanced) ('Voluntary Deductible', f.voluntaryDeduct),
            if (f.advanced) ('Electrical Fittings SI', orNot(f.elecFittings)),
            if (f.advanced)
              ('Additional Towing Coverage', orNot(f.basicTowingSi)),
            if (f.advanced && f.fuelType != 'EV')
              ('External CNG/LPG Kit SI', orNot(f.cngKit)),
          ],
        ),
      if (!f.stepSkipped(5))
        (
          5,
          'Add-ons',
          [
            for (final def in f.addonList)
              if (f.isAddonOn(def)) (def.label, 'Yes'),
            if (!f.addonList.any(f.isAddonOn)) ('Add-ons', 'None selected'),
          ],
        ),
      if (!f.stepSkipped(6))
        (
          6,
          'Liability & PA',
          [
            ('CPA Owner Driver', f.cpaOwner),
            ('CPA Duration', f.cpaDuration),
            ('LL to Paid Driver', f.llPaidDriver),
            if (f.advanced) ('Restrict TPPD Limit', f.restrictTppd),
            if (f.advanced) ('PA to Paid Driver', f.paPaidDriver),
            if (f.advanced && f.paPaidDriver == 'Yes')
              ('PA Paid Driver SI', orNot(f.paPaidSi)),
            if (f.advanced) ('PA for Unnamed Passenger', f.unnamedPa),
            if (f.advanced && f.unnamedPa == 'Yes') ...[
              ('Unnamed PA SI (per person)', orNot(f.unnamedPaSi)),
              ('Number of Occupants', orNot(f.unnamedPaSeats)),
            ],
          ],
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CalcSection(
          title: 'Premium summary',
          subtitle:
              current
                  ? 'Priced by the server for exactly these details.'
                  : c.premiumState == PremiumState.pending ||
                      c.premiumState == PremiumState.stale
                  ? 'Calculating…'
                  : c.calcMessage.isNotEmpty
                  ? c.calcMessage
                  : 'Not priced yet.',
          children: [
            if (s != null) ...[
              _kv(colors, 'Own Damage', moneyOrMissing(s.odTotal)),
              _kv(colors, 'Basic OD', moneyOrMissing(s.grossOd)),
              _kv(colors, 'OD Discount', '- ${moneyOrMissing(s.odDiscount)}'),
              _kv(colors, 'NCB', '- ${moneyOrMissing(s.ncb)}'),
              _kv(colors, 'Third Party', moneyOrMissing(s.tpTotal)),
              _kv(colors, 'Add-ons', moneyOrMissing(s.addonsCharged)),
              _kv(colors, 'Net Premium', moneyOrMissing(s.net)),
              _kv(colors, 'GST', moneyOrMissing(s.gst)),
              _kv(colors, 'Total Premium', moneyOrMissing(s.total), bold: true),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => _showBreakup(context, c),
                  child: const Text('View detailed breakup'),
                ),
              ),
            ] else
              const SizedBox(height: 10),
            if (c.premiumState == PremiumState.offline ||
                c.premiumState == PremiumState.refused)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: OutlinedButton(
                  onPressed: c.calculate,
                  child: const Text('Try again'),
                ),
              ),
          ],
        ),
        for (final (step, title, rows) in groups)
          CalcSection(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        color: colors.textMain,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => c.editStep(step),
                    child: const Text('Edit'),
                  ),
                ],
              ),
              for (final (k, v) in rows) _kv(colors, k, v),
              const SizedBox(height: 6),
            ],
          ),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                ),
                onPressed: c.back,
                child: const Text('Back to details'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton(
                onPressed: current ? c.continueToCustomer : null,
                child: const Text('Continue'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

String _show(String iso) =>
    iso.length == 10
        ? '${iso.substring(8, 10)}-${iso.substring(5, 7)}-${iso.substring(0, 4)}'
        : iso;

Widget _kv(AppColors colors, String k, String v, {bool bold = false}) =>
    Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              k,
              style: TextStyle(
                color: bold ? colors.textMain : colors.textMuted,
                fontSize: 13,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              v,
              textAlign: TextAlign.right,
              style: TextStyle(
                color: colors.textMain,
                fontSize: bold ? 15 : 13,
                fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );

// =============================================================================
// Customer & save
// =============================================================================

class _CustomerView extends StatefulWidget {
  const _CustomerView({required this.c});
  final PrivateCarController c;

  @override
  State<_CustomerView> createState() => _CustomerViewState();
}

class _CustomerViewState extends State<_CustomerView> {
  String _name = '';
  String _mobile = '';
  String _email = '';
  String _regNo = '';
  bool _addToCrm = false;
  String? _error;

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    final c = widget.c;
    setState(() => _error = null);

    if (c.warnings.isNotEmpty) {
      final ok = await showDialog<bool>(
        context: context,
        builder:
            (context) => AlertDialog(
              title: const Text('Save with these notes?'),
              content: Text(c.warnings.map((w) => '• $w').join('\n')),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Cancel'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Save'),
                ),
              ],
            ),
      );
      if (ok != true) return;
    }

    final outcome = await c.save(
      name: _name,
      mobile: _mobile,
      email: _email,
      regNo: _regNo,
      addToCrm: _addToCrm,
    );
    if (!mounted || outcome == null) return;
    switch (outcome) {
      case SaveFailed(:final message):
        setState(() => _error = message);
      case SaveDone(:final quote):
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
                title: const Text('Quote saved'),
                content: Text(
                  'Quote #${quote.id} · Total ${formatRupees(quote.totalPremium)}'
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
        if (mounted) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final c = widget.c;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CalcSection(
          title: 'Customer & save',
          children: [
            FieldBlock(
              label: 'Proposer Name',
              required: true,
              child: CalcTextField(
                value: _name,
                hint: 'Full name',
                textCapitalization: TextCapitalization.words,
                onChanged: (v) => _name = v,
              ),
            ),
            FieldBlock(
              label: 'Mobile Number',
              required: true,
              child: CalcTextField(
                value: _mobile,
                hint: '10-digit mobile',
                keyboardType: TextInputType.phone,
                onChanged: (v) => _mobile = v,
              ),
            ),
            FieldBlock(
              label: 'Email (Optional)',
              child: CalcTextField(
                value: _email,
                hint: 'email@example.com',
                keyboardType: TextInputType.emailAddress,
                onChanged: (v) => _email = v,
              ),
            ),
            FieldBlock(
              label: 'Vehicle Reg No.',
              child: CalcTextField(
                value: _regNo,
                hint: 'KL07CD4567',
                textCapitalization: TextCapitalization.characters,
                onChanged: (v) => _regNo = v,
              ),
            ),
            CheckboxListTile(
              value: _addToCrm,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(
                'Add this customer to CRM?',
                style: TextStyle(color: colors.textSecondary, fontSize: 14),
              ),
              onChanged: (v) => setState(() => _addToCrm = v ?? false),
            ),
          ],
        ),
        if (_error != null)
          NoticeBanner(
            text: _error!,
            color: colors.danger,
            icon: Icons.error_outline,
          ),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                ),
                onPressed: c.saving ? null : c.back,
                child: const Text('Back to review'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton(
                onPressed: c.saving ? null : _save,
                child:
                    c.saving
                        ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                        : const Text('Save quote'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
