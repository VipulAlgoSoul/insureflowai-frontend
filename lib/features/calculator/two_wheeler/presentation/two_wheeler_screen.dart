import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/format/money.dart';
import '../../../../core/theme/app_colors.dart';
import '../../data/calculator_repository.dart';
import '../../presentation/widgets/customer_save_section.dart';
import '../domain/two_wheeler_breakup.dart';
import '../domain/two_wheeler_rules.dart';
import 'two_wheeler_controller.dart';
import 'two_wheeler_steps.dart';

/// The Two Wheeler calculator, laid out as the web page is on a phone
/// (`calculator/vehicle/two-wheeler/`): the Wizard / Stacked / List and
/// Basic / Advanced pills, the step card with its dot tracker and its own
/// Back / Next, then the Live Premium panel. The web's indigo is the app's
/// coral accent throughout.
///
/// A price is fetched from the server as inputs change; nothing is priced on
/// the device. "Bind Quote" or "Save & Send Quote" opens the customer form.
class TwoWheelerScreen extends StatelessWidget {
  const TwoWheelerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create:
          (context) => TwoWheelerController(
            repository: context.read<CalculatorRepository>(),
          ),
      child: const _TwoWheelerView(),
    );
  }
}

class _TwoWheelerView extends StatelessWidget {
  const _TwoWheelerView();

  @override
  Widget build(BuildContext context) {
    final c = context.watch<TwoWheelerController>();
    final colors = context.colors;
    final inputs = c.view == TwView.inputs;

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
          title: Text(
            inputs ? 'Two Wheeler Calculator' : 'Customer Information',
          ),
        ),
        body: GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          behavior: HitTestBehavior.translucent,
          child: ListView(
            key: ValueKey('${c.view}-${c.layout}'),
            padding: EdgeInsets.fromLTRB(
              16,
              14,
              16,
              24 + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              if (inputs) ...[
                _PillToggle<TwLayout>(
                  value: c.layout,
                  onChanged: c.setLayout,
                  options: const [
                    (TwLayout.wizard, 'Wizard', Icons.auto_fix_high),
                    (TwLayout.stacked, 'Stacked', Icons.view_agenda_outlined),
                    (TwLayout.list, 'List', Icons.format_list_bulleted),
                  ],
                ),
                const SizedBox(height: 10),
                _PillToggle<bool>(
                  value: c.form.advanced,
                  onChanged: c.setAdvanced,
                  options: const [
                    (false, 'Basic', Icons.bolt),
                    (true, 'Advanced', Icons.settings_outlined),
                  ],
                ),
                const SizedBox(height: 12),
                switch (c.layout) {
                  TwLayout.wizard => _WizardCard(c: c),
                  TwLayout.stacked => _StackedCards(c: c),
                  TwLayout.list => _ListCard(c: c),
                },
                const SizedBox(height: 16),
                _LivePremiumPanel(c: c, showSave: true),
              ] else ...[
                _LivePremiumPanel(c: c, showSave: false),
                const SizedBox(height: 16),
                _CustomerView(c: c),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

const _slate = Color(0xFF64748B);

/// A white card with the web's soft shadow (`.flow-card-wrapper`).
BoxDecoration _cardDecoration(AppColors colors, {double radius = 18}) =>
    BoxDecoration(
      color: colors.bgCard,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: colors.border),
      boxShadow: const [
        BoxShadow(
          color: Color(0x0F0F172A),
          offset: Offset(0, 8),
          blurRadius: 24,
          spreadRadius: -12,
        ),
      ],
    );

// =============================================================================
// Wizard / Stacked / List and Basic / Advanced (`.toggle-pill`)
// =============================================================================

class _PillToggle<T> extends StatelessWidget {
  const _PillToggle({
    required this.value,
    required this.onChanged,
    required this.options,
  });

  final T value;
  final ValueChanged<T> onChanged;
  final List<(T, String, IconData)> options;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accent = colors.shellAccent;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: _cardDecoration(colors, radius: 16),
      child: Row(
        children: [
          for (final (v, label, icon) in options)
            Expanded(
              child: Semantics(
                selected: v == value,
                button: true,
                child: GestureDetector(
                  onTap: () => onChanged(v),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    constraints: const BoxConstraints(minHeight: 40),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 8,
                    ),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: v == value ? accent : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: [
                        if (v == value)
                          BoxShadow(
                            color: accent.withValues(alpha: 0.32),
                            offset: const Offset(0, 6),
                            blurRadius: 14,
                            spreadRadius: -6,
                          ),
                      ],
                    ),
                    // Scales down, never spills, on a narrow phone or with
                    // the largest font setting.
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            icon,
                            size: 14,
                            color: v == value ? Colors.white : _slate,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            label,
                            style: TextStyle(
                              color: v == value ? Colors.white : _slate,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// =============================================================================
// Wizard: one step card (`.step-navigator-header`, `.step-main-viewport`,
// `.action-footer`)
// =============================================================================

class _WizardCard extends StatelessWidget {
  const _WizardCard({required this.c});
  final TwoWheelerController c;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accent = colors.shellAccent;
    final divider = Divider(height: 1, thickness: 1, color: colors.border);
    return Container(
      decoration: _cardDecoration(colors),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    'Step ${c.step} of 6 : ${twStepTitles[c.step - 1]}'
                        .toUpperCase(),
                    style: TextStyle(
                      color: accent,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.3,
                      height: 1.35,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: _StepDots(c: c),
                ),
              ],
            ),
          ),
          divider,
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              // linear-gradient(accent 3.5%, transparent 42%)
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0, 0.42],
                colors: [accent.withValues(alpha: 0.035), Colors.transparent],
              ),
            ),
            child: TwoWheelerStep(key: ValueKey(c.step), controller: c),
          ),
          divider,
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                if (c.step != c.activeSteps.first) ...[
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: colors.textSecondary,
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    onPressed: c.back,
                    icon: const Icon(Icons.arrow_back, size: 18),
                    label: const Text(
                      'Back',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: _PrimeButton(
                    label: c.isLastStep ? 'Bind Quote' : 'Next',
                    icon:
                        c.isLastStep
                            ? Icons.shield_outlined
                            : Icons.arrow_forward,
                    onPressed: () {
                      FocusScope.of(context).unfocus();
                      c.next();
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// `.step-dot`: grey 8px dots; the current one a 24px accent pill with a
/// glow; a step the cover does not use is fainter and cannot be opened.
class _StepDots extends StatelessWidget {
  const _StepDots({required this.c});
  final TwoWheelerController c;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accent = colors.shellAccent;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var s = 1; s <= 6; s++)
          Semantics(
            button: !c.form.stepSkipped(s),
            label:
                'Step $s, ${twStepTitles[s - 1]}'
                '${c.form.stepSkipped(s) ? ', not used for this cover' : ''}',
            child: GestureDetector(
              onTap: c.form.stepSkipped(s) ? null : () => c.jumpTo(s),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 6),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: s == c.step ? 24 : 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color:
                        s == c.step
                            ? accent
                            : c.form.stepSkipped(s)
                            ? const Color(0xFFEEF0F3)
                            : const Color(0xFFD1D5DB),
                    borderRadius: BorderRadius.circular(5),
                    boxShadow: [
                      if (s == c.step)
                        BoxShadow(
                          color: accent.withValues(alpha: 0.38),
                          blurRadius: 12,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// `.btn-action.btn-prime`: the accent button, white text, 12px corners.
class _PrimeButton extends StatelessWidget {
  const _PrimeButton({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.leadingIcon = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool leadingIcon;

  @override
  Widget build(BuildContext context) {
    final accent = context.colors.shellAccent;
    final text = Flexible(
      child: Text(
        label,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 15.2,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
    final glyph = Icon(icon, size: 18, color: Colors.white);
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: 0.26),
            offset: const Offset(0, 10),
            blurRadius: 24,
            spreadRadius: -14,
          ),
        ],
      ),
      child: Material(
        color: onPressed == null ? accent.withValues(alpha: 0.5) : accent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: accent.withValues(alpha: 0.46)),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onPressed,
          child: SizedBox(
            height: 44,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children:
                  leadingIcon
                      ? [glyph, const SizedBox(width: 8), text]
                      : [text, const SizedBox(width: 8), glyph],
            ),
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// Stacked: every step as a folding card (`.long-form-section`)
// =============================================================================

const _sectionTitles = [
  'Policy Coverage Model',
  'Vehicle Information',
  'Policy Information',
  'IDV & Discounts',
  'Add-On Covers',
  'Liability & PA',
];

const _sectionIcons = [
  Icons.layers_outlined,
  Icons.two_wheeler_outlined,
  Icons.description_outlined,
  Icons.local_offer_outlined,
  Icons.star_border,
  Icons.shield_outlined,
];

/// The pale panel the Stacked and List layouts sit in.
BoxDecoration _wellDecoration(BuildContext context) {
  final colors = context.colors;
  final dark = Theme.of(context).brightness == Brightness.dark;
  return BoxDecoration(
    color: dark ? colors.bgSurface : const Color(0xFFF6F7FB),
    borderRadius: BorderRadius.circular(18),
    border: Border.all(color: colors.border),
  );
}

class _StackedCards extends StatefulWidget {
  const _StackedCards({required this.c});
  final TwoWheelerController c;

  @override
  State<_StackedCards> createState() => _StackedCardsState();
}

class _StackedCardsState extends State<_StackedCards> {
  final _open = <int>{1};

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final colors = context.colors;
    final accent = colors.shellAccent;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _wellDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final s in c.activeSteps) ...[
            Container(
              decoration: BoxDecoration(
                color: colors.bgCard,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colors.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  InkWell(
                    onTap:
                        () => setState(
                          () =>
                              _open.contains(s)
                                  ? _open.remove(s)
                                  : _open.add(s),
                        ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
                      child: Row(
                        children: [
                          Icon(_sectionIcons[s - 1], size: 17, color: accent),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '$s. ${_sectionTitles[s - 1]}',
                              style: TextStyle(
                                color: colors.textMain,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Icon(
                            _open.contains(s)
                                ? Icons.keyboard_arrow_up
                                : Icons.keyboard_arrow_down,
                            size: 20,
                            color: _slate,
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_open.contains(s)) ...[
                    Divider(height: 1, thickness: 1, color: colors.border),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: TwoWheelerStep(controller: c, step: s),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 4),
          _PrimeButton(
            label: 'Bind Quote',
            icon: Icons.shield_outlined,
            onPressed: c.bind,
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// List: every step in one form under banded headings (`.list-section-label`)
// =============================================================================

class _ListCard extends StatelessWidget {
  const _ListCard({required this.c});
  final TwoWheelerController c;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accent = colors.shellAccent;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _wellDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final s in c.activeSteps) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                gradient: LinearGradient(
                  colors: [accent, Color.lerp(accent, Colors.white, 0.35)!],
                ),
              ),
              child: Text(
                '$s. ${_sectionTitles[s - 1]}'.toUpperCase(),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.4,
                ),
              ),
            ),
            const SizedBox(height: 12),
            TwoWheelerStep(controller: c, step: s),
            const SizedBox(height: 10),
          ],
          _PrimeButton(
            label: 'Bind Quote',
            icon: Icons.shield_outlined,
            onPressed: c.bind,
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Live Premium (`.premium-breakout-panel`)
// =============================================================================

class _LivePremiumPanel extends StatelessWidget {
  const _LivePremiumPanel({required this.c, required this.showSave});
  final TwoWheelerController c;
  final bool showSave;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accent = colors.shellAccent;
    final state = c.premiumState;
    final r = c.result;
    final failed = {
      TwPremiumState.refused,
      TwPremiumState.date,
      TwPremiumState.offline,
    }.contains(state);
    final busy =
        state == TwPremiumState.pending || state == TwPremiumState.stale;
    final message =
        state == TwPremiumState.date
            ? TwoWheelerController.dateRefusal
            : state == TwPremiumState.offline
            ? "Couldn't reach the server"
                '${c.hasRealCalculation ? ' - the last price is no longer valid' : ''}.'
            : c.calcMessage;
    final ledger = r == null ? null : TwLedger.of(r);
    final struck = c.hasRealCalculation && failed;

    Widget row(
      String label,
      num value, {
      bool minus = false,
      bool detail = false,
    }) {
      final deduct = minus || value < 0;
      return Container(
        padding: EdgeInsets.fromLTRB(detail ? 12 : 0, 11, 0, 11),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: Color(0xFFEEF2F7))),
        ),
        child: _AmountRow(
          label: Text(
            label,
            style: TextStyle(
              color: detail ? colors.textSecondary : colors.textMain,
              fontSize: detail ? 13 : 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          amount: Text(
            '${deduct ? '- ' : ''}${formatRupees(value.abs(), decimals: 0)}',
            maxLines: 1,
            style: TextStyle(
              color: deduct && value != 0 ? colors.success : colors.textMain,
              fontSize: detail ? 13 : 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: _cardDecoration(colors),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The panel's accent top edge.
          Container(height: 4, color: accent),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(Icons.show_chart, size: 18, color: colors.textMain),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'LIVE PREMIUM',
                        style: TextStyle(
                          color: colors.textMain,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ),
                    if (busy)
                      SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: accent,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Divider(height: 1, thickness: 1, color: colors.border),
                if ((failed || state == TwPremiumState.unpriced) &&
                    message.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _Notice(
                    text: message,
                    danger: state == TwPremiumState.offline,
                    action:
                        state == TwPremiumState.offline
                            ? TextButton(
                              onPressed: c.calculate,
                              child: const Text('Try again'),
                            )
                            : null,
                  ),
                ],
                if (state == TwPremiumState.current &&
                    c.warnings.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _Notice(text: c.warnings.join('\n')),
                ],
                const SizedBox(height: 6),
                row('Own Damage (OD)', ledger?.odTotal ?? 0),
                row('Basic OD', ledger?.basicOd ?? 0, detail: true),
                row(
                  'OD Discount',
                  ledger?.odDiscount ?? 0,
                  minus: true,
                  detail: true,
                ),
                row(
                  'NCB Discount',
                  ledger?.ncb ?? 0,
                  minus: true,
                  detail: true,
                ),
                row('Third Party (TP)', ledger?.tpTotal ?? 0),
                for (final d in ledger?.tpDetails ?? const [])
                  row(d.label, d.value, detail: true),
                row('Add-On Covers', ledger?.addons ?? 0),
                if (ledger?.showGeo ?? false)
                  row('Geographical Extension', ledger!.geo),
                row('GST (18%)', ledger?.gst ?? 0),
                const SizedBox(height: 16),
                const _DashedLine(),
                const SizedBox(height: 14),
                _AmountRow(
                  label: Text(
                    'Total Premium',
                    style: TextStyle(
                      color: colors.textMain,
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  amount: Text(
                    formatRupees(ledger?.total ?? 0, decimals: 0),
                    maxLines: 1,
                    style: TextStyle(
                      color:
                          state == TwPremiumState.current || r == null
                              ? colors.textMain
                              : colors.textMuted,
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      decoration: struck ? TextDecoration.lineThrough : null,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Divider(height: 1, thickness: 1, color: colors.border),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(46),
                    foregroundColor: colors.textMain,
                    side: const BorderSide(color: Color(0xFFCBD5E1)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 15.2,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  onPressed: r == null ? null : () => _showBreakup(context, c),
                  icon: const Icon(Icons.receipt_long_outlined, size: 18),
                  label: const Text('View Breakup'),
                ),
                if (showSave) ...[
                  const SizedBox(height: 10),
                  _PrimeButton(
                    label: 'Save & Send Quote',
                    icon: Icons.send_outlined,
                    leadingIcon: true,
                    onPressed: c.bind,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A label with a rupee amount at the row's right edge. The label takes the
/// room the amount leaves; the amount stays on one line, and on a narrow
/// phone or with a large font it scales down rather than spill (it may use at
/// most 55% of the row).
class _AmountRow extends StatelessWidget {
  const _AmountRow({required this.label, required this.amount});

  final Widget label;
  final Widget amount;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder:
        (context, box) => Row(
          children: [
            Expanded(child: label),
            const SizedBox(width: 10),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: box.maxWidth * 0.55),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: amount,
              ),
            ),
          ],
        ),
  );
}

/// `.prem-calc-notice`: why there is no price, on a pale amber box.
class _Notice extends StatelessWidget {
  const _Notice({required this.text, this.danger = false, this.action});

  final String text;
  final bool danger;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final ink = danger ? colors.danger : const Color(0xFFB45309);
    return Container(
      padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
      decoration: BoxDecoration(
        color: ink.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: ink.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            text,
            style: TextStyle(color: ink, fontSize: 13.5, height: 1.45),
          ),
          if (action != null) action!,
        ],
      ),
    );
  }
}

class _DashedLine extends StatelessWidget {
  const _DashedLine();

  @override
  Widget build(BuildContext context) {
    final color = context.colors.border;
    return LayoutBuilder(
      builder: (context, box) {
        final n = (box.maxWidth / 7).floor();
        return Row(
          children: [
            for (var i = 0; i < n; i++)
              Container(
                width: 4,
                height: 1,
                margin: const EdgeInsets.only(right: 3),
                color: color,
              ),
          ],
        );
      },
    );
  }
}

Future<void> _showBreakup(BuildContext context, TwoWheelerController c) {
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
                  const SizedBox(height: 6),
                  ..._breakupLines(c.result!, colors),
                ],
              ),
        ),
  );
}

Widget _header(AppColors colors, String text) => Padding(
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

/// One ledger line; a deduction shows as "- ₹n" in green.
Widget _line(
  AppColors colors,
  String label,
  num value, {
  bool minus = false,
  bool bold = false,
  bool muted = false,
}) {
  final deduct = minus || value < 0;
  return Padding(
    padding: EdgeInsets.only(top: 5, bottom: 5, left: muted ? 12 : 0),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color:
                  bold
                      ? colors.textMain
                      : muted
                      ? colors.textMuted
                      : colors.textSecondary,
              fontSize: muted ? 12.5 : 13.5,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
            ),
          ),
        ),
        Text(
          '${deduct ? '- ' : ''}${formatRupees(value.abs(), decimals: 0)}',
          style: TextStyle(
            color: deduct ? colors.success : colors.textMain,
            fontSize: muted ? 12.5 : 13.5,
            fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
      ],
    ),
  );
}

/// The web's "Detailed Breakup" modal: every section `renderTwBreakup`
/// draws, then Final Premium.
List<Widget> _breakupLines(Map<String, dynamic> r, AppColors colors) {
  final ledger = TwLedger.of(r);
  return [
    for (final section in twBreakupSections(r)) ...[
      _header(colors, section.title),
      for (final l in section.lines) _line(colors, l.label, l.value),
      _line(colors, section.subtotalLabel, section.subtotal, bold: true),
    ],
    _header(colors, 'Final Premium'),
    _line(colors, 'Net Premium', ledger.net),
    _line(colors, 'GST (18%)', ledger.gst),
    _line(colors, 'Total Premium', ledger.total, bold: true),
  ];
}

// =============================================================================
// Customer & save (`customerInfoPanel` + `handleSaveQuote`)
// =============================================================================

class _CustomerView extends StatelessWidget {
  const _CustomerView({required this.c});
  final TwoWheelerController c;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CustomerSaveSection(
          title: 'Customer Information',
          askRegNo: true,
          saving: c.saving,
          onSave: (details) async {
            final outcome = await c.save({
              ...details.toPayload(),
              'reg_no': details.regNo.trim(),
            }, showWarnings: (warnings) => _showSaveNotes(context, warnings));
            if (!context.mounted) return null;
            switch (outcome) {
              case TwSaved(:final quote):
                await showQuoteSavedDialog(context, quote);
                return null;
              case TwSaveFailed(:final message):
                return message;
              case null:
                return null;
            }
          },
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

/// The web's `alert('This quote is saved with these notes: ...')`.
Future<void> _showSaveNotes(BuildContext context, List<String> warnings) {
  return showDialog<void>(
    context: context,
    builder:
        (context) => AlertDialog(
          title: const Text('This quote is saved with these notes'),
          content: Text(warnings.map((w) => '- $w').join('\n')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        ),
  );
}
