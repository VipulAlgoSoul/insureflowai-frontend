import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';

/// Form building blocks shared by the calculator screens. They take values in
/// and report changes out; the calculator's controller owns the state.

/// A labelled group of fields: the web's `.floater-section` card.
///
/// A title that starts with a two-digit step ("01 Policy period") shows the
/// step in an outlined pill before the heading, as the web does.
class CalcSection extends StatelessWidget {
  const CalcSection({
    super.key,
    required this.children,
    this.title,
    this.subtitle,
  });

  final String? title;
  final String? subtitle;
  final List<Widget> children;

  static final _step = RegExp(r'^(\d{2})\s+(.+)$');

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final match = title == null ? null : _step.firstMatch(title!);
    final step = match?[1];
    final heading = match?[2] ?? title;
    final radius = BorderRadius.circular(AppRadius.section);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: const [
            // rgba(16,24,40,.05) 0 2px 4px, rgba(16,24,40,.09) 0 18px 38px
            BoxShadow(
              color: Color(0x0D101828),
              offset: Offset(0, 2),
              blurRadius: 4,
            ),
            BoxShadow(
              color: Color(0x17101828),
              offset: Offset(0, 18),
              blurRadius: 38,
            ),
          ],
        ),
        // Material, not a decorated Container: list tiles inside (check
        // boxes) paint their ink on the nearest Material, which must be this
        // card.
        child: Material(
          color: colors.bgCard,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: BorderSide(color: colors.border),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (heading != null) ...[
                  Row(
                    children: [
                      if (step != null) ...[
                        StepPill(step),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: Text(
                          heading,
                          style: TextStyle(
                            color: colors.textMain,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            height: 1.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      subtitle!,
                      style: TextStyle(color: colors.textMuted, fontSize: 12.8),
                    ),
                  ],
                  const SizedBox(height: 14),
                ],
                ...children,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The outlined step number before a section heading (`.floater-step`).
class StepPill extends StatelessWidget {
  const StepPill(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: colors.borderHover),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: colors.textSecondary,
          fontSize: 12,
          fontWeight: FontWeight.w800,
          height: 1.5,
        ),
      ),
    );
  }
}

/// The page heading above a calculator's first section
/// (`.floater-page-head`): an icon, the product name and a short intro.
class CalcPageHeader extends StatelessWidget {
  const CalcPageHeader({super.key, required this.title, this.icon, this.intro});

  final String title;
  final IconData? icon;
  final String? intro;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 6, 2, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Icon(icon, color: colors.accentCyan, size: 22),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: colors.textMain,
                    fontSize: 21.6,
                    fontWeight: FontWeight.w800,
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ),
          if (intro != null) ...[
            const SizedBox(height: 6),
            Text(
              intro!,
              style: TextStyle(
                color: colors.textMuted,
                fontSize: 14.4,
                height: 1.5,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The floating "Total premium" card pinned above the bottom edge of every
/// calculator (`.floater-mobile-bar`): white, 16px corners, a slate outline
/// and a deep soft shadow, inset from the screen edges.
class CalcBottomBar extends StatelessWidget {
  const CalcBottomBar({super.key, required this.child, this.inline = false});

  final Widget child;

  /// True when the bar sits inside the page's own column (above wizard
  /// buttons) rather than in `Scaffold.bottomNavigationBar`: then it only
  /// needs its margins, not the screen's safe-area inset.
  final bool inline;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final radius = BorderRadius.circular(16);
    final card = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: const [
          // rgba(15,23,42,.07) 0 6px 12px, rgba(15,23,42,.14) 0 24px 48px -8px
          BoxShadow(
            color: Color(0x120F172A),
            offset: Offset(0, 6),
            blurRadius: 12,
          ),
          BoxShadow(
            color: Color(0x240F172A),
            offset: Offset(0, 24),
            blurRadius: 48,
            spreadRadius: -8,
          ),
        ],
      ),
      child: Material(
        color: colors.bgCard,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: colors.borderHover),
        ),
        child: child,
      ),
    );
    return inline
        ? Padding(padding: const EdgeInsets.fromLTRB(16, 6, 16, 8), child: card)
        : SafeArea(
          minimum: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: card,
        );
  }
}

/// Field labels below this show in title case and bold, as the web's vehicle
/// calculators label them; without it they are the health calculators'
/// small uppercase labels.
class TitleCaseLabels extends InheritedWidget {
  const TitleCaseLabels({super.key, required super.child});

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TitleCaseLabels>() != null;

  @override
  bool updateShouldNotify(TitleCaseLabels oldWidget) => false;
}

/// Field label above its control.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key, this.required = false});

  final String text;
  final bool required;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final titleCase = TitleCaseLabels.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: titleCase ? 9 : 7),
      child: Text.rich(
        TextSpan(
          text: titleCase ? text : text.toUpperCase(),
          children: [
            if (required)
              TextSpan(text: ' *', style: TextStyle(color: colors.danger)),
          ],
        ),
        // .clean-field-group label: small caps-style uppercase, heavy.
        style:
            titleCase
                ? TextStyle(
                  color: colors.textMain,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  height: 1.35,
                )
                : TextStyle(
                  color: colors.textSecondary,
                  fontSize: 12.32,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.25,
                  height: 1.35,
                ),
      ),
    );
  }
}

/// Small text under a field: a hint, or an error when [error] is true.
class FieldNote extends StatelessWidget {
  const FieldNote(
    this.text, {
    super.key,
    this.error = false,
    this.warn = false,
  });

  final String text;
  final bool error;
  final bool warn;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Text(
        text,
        style: TextStyle(
          color:
              error
                  ? colors.danger
                  : warn
                  ? colors.warning
                  : colors.textMuted,
          fontSize: 11.5,
          height: 1.35,
          fontWeight: error || warn ? FontWeight.w600 : FontWeight.w400,
        ),
      ),
    );
  }
}

/// One field: label, control, then any notes. Keeps vertical rhythm even.
class FieldBlock extends StatelessWidget {
  const FieldBlock({
    super.key,
    required this.label,
    required this.child,
    this.required = false,
    this.notes = const [],
  });

  final String label;
  final bool required;
  final Widget child;
  final List<Widget> notes;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [FieldLabel(label, required: required), child, ...notes],
      ),
    );
  }
}

/// A text box bound to an external value.
///
/// The value can change from outside (New IDV recalculated from Old IDV, a
/// discount cut to its maximum), so the controller is re-synced whenever the
/// incoming value differs from what the box holds.
class CalcTextField extends StatefulWidget {
  const CalcTextField({
    super.key,
    required this.value,
    required this.onChanged,
    this.hint,
    this.numeric = false,
    this.decimal = true,
    this.enabled = true,
    this.readOnly = false,
    this.error = false,
    this.onSubmitted,
    this.onFocusLost,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final String? hint;
  final bool numeric;
  final bool decimal;
  final bool enabled;
  final bool readOnly;
  final bool error;
  final ValueChanged<String>? onSubmitted;

  /// Called with the box's text when it loses focus (the web's `onchange`).
  final ValueChanged<String>? onFocusLost;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;

  @override
  State<CalcTextField> createState() => _CalcTextFieldState();
}

class _CalcTextFieldState extends State<CalcTextField> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.value,
  );
  final FocusNode _focus = FocusNode();

  /// The text when the box gained focus: like the web's `change` event,
  /// [CalcTextField.onFocusLost] only fires when it actually changed.
  String _textAtFocus = '';

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (_focus.hasFocus) {
        _textAtFocus = _controller.text;
      } else if (_controller.text != _textAtFocus) {
        widget.onFocusLost?.call(_controller.text);
      }
    });
  }

  @override
  void didUpdateWidget(covariant CalcTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != _controller.text) {
      _controller.value = TextEditingValue(
        text: widget.value,
        selection: TextSelection.collapsed(offset: widget.value.length),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return TextField(
      controller: _controller,
      focusNode: _focus,
      enabled: widget.enabled,
      readOnly: widget.readOnly,
      onChanged: widget.onChanged,
      onSubmitted: widget.onSubmitted,
      textCapitalization: widget.textCapitalization,
      keyboardType:
          widget.keyboardType ??
          (widget.numeric
              ? TextInputType.numberWithOptions(decimal: widget.decimal)
              : TextInputType.text),
      inputFormatters: [
        if (widget.numeric)
          FilteringTextInputFormatter.allow(
            RegExp(widget.decimal ? r'[0-9.\-]' : r'[0-9]'),
          ),
      ],
      style: TextStyle(
        color: widget.readOnly ? colors.textMuted : colors.textMain,
        fontSize: 15,
      ),
      decoration: InputDecoration(
        hintText: widget.hint,
        isDense: true,
        enabledBorder:
            widget.error
                ? OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.input),
                  borderSide: BorderSide(color: colors.danger),
                )
                : null,
      ),
    );
  }
}

/// How a [SegmentedChoice] lays out its options.
enum ChoiceStyle {
  /// Picks the web's look from the options: icon tiles when there are icons,
  /// a toggle deck for two or three options, a chip row up to six, else
  /// wrapping pills.
  auto,

  /// `.toggle-deck`: one outlined bar split into equal halves, the chosen one
  /// filled coral.
  deck,

  /// Equal-width outlined chips side by side (NCB %, fuel type).
  tiles,

  /// Wrapping pills, for long lists.
  pills,
}

/// A small set of options (`createSegmented`).
class SegmentedChoice extends StatelessWidget {
  const SegmentedChoice({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.labels,
    this.icons,
    this.enabled = true,
    this.style = ChoiceStyle.auto,
  });

  final List<String> options;
  final String value;
  final ValueChanged<String> onChanged;

  /// Display text per option; defaults to the option itself.
  final Map<String, String>? labels;
  final Map<String, IconData>? icons;
  final bool enabled;
  final ChoiceStyle style;

  ChoiceStyle get _resolved {
    if (style != ChoiceStyle.auto) return style;
    if (icons != null && options.length <= 6) return ChoiceStyle.tiles;
    if (options.length <= 3) return ChoiceStyle.deck;
    if (options.length <= 6) return ChoiceStyle.tiles;
    return ChoiceStyle.pills;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    String text(String o) => labels?[o] ?? o;
    switch (_resolved) {
      case ChoiceStyle.deck:
        return Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: colors.inputBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.border),
          ),
          child: Row(
            children: [
              for (final option in options)
                Expanded(
                  child: _Segment(
                    text: text(option),
                    icon: icons?[option],
                    selected: option == value,
                    onTap: enabled ? () => onChanged(option) : null,
                    height: 44,
                    radius: 9,
                    outlined: false,
                  ),
                ),
            ],
          ),
        );
      case ChoiceStyle.tiles:
        return Row(
          children: [
            for (var i = 0; i < options.length; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: _Segment(
                  text: text(options[i]),
                  icon: icons?[options[i]],
                  selected: options[i] == value,
                  onTap: enabled ? () => onChanged(options[i]) : null,
                  height: icons == null ? 44 : 50,
                  radius: 12,
                  outlined: true,
                ),
              ),
            ],
          ],
        );
      case ChoiceStyle.pills:
      case ChoiceStyle.auto:
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final option in options)
              _Pill(
                text: text(option),
                icon: icons?[option],
                selected: option == value,
                onTap: enabled ? () => onChanged(option) : null,
                colors: colors,
              ),
          ],
        );
    }
  }
}

/// One option of a deck or tile row. The chosen one is coral with dark text,
/// as the web paints `.toggle-btn.active`.
class _Segment extends StatelessWidget {
  const _Segment({
    required this.text,
    required this.selected,
    required this.onTap,
    required this.height,
    required this.radius,
    required this.outlined,
    this.icon,
  });

  final String text;
  final IconData? icon;
  final bool selected;
  final VoidCallback? onTap;
  final double height;
  final double radius;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final fg = selected ? colors.textMain : colors.textSecondary;
    final faded = onTap == null ? fg.withValues(alpha: 0.5) : fg;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side:
          outlined || selected
              ? BorderSide(color: selected ? colors.shellAccent : colors.border)
              : BorderSide.none,
    );
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color:
            selected
                ? colors.shellAccent
                : outlined
                ? colors.inputBg
                : Colors.transparent,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: height),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 17, color: faded),
                    const SizedBox(height: 3),
                  ],
                  Text(
                    text,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: faded,
                      fontSize: icon == null ? 14 : 12.5,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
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

class _Pill extends StatelessWidget {
  const _Pill({
    required this.text,
    required this.selected,
    required this.onTap,
    required this.colors,
    this.icon,
  });

  final String text;
  final IconData? icon;
  final bool selected;
  final VoidCallback? onTap;
  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : colors.textSecondary;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? colors.shellAccent : colors.inputBg,
        shape: StadiumBorder(
          side: BorderSide(
            color: selected ? colors.shellAccent : colors.border,
          ),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 15, color: fg),
                  const SizedBox(width: 6),
                ],
                Text(
                  text,
                  style: TextStyle(
                    color: onTap == null ? fg.withValues(alpha: 0.5) : fg,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A drop-down (`createSelect`).
class CalcDropdown extends StatelessWidget {
  const CalcDropdown({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });

  /// (value, label) pairs.
  final List<(String, String)> options;
  final String value;
  final ValueChanged<String> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return DropdownButtonFormField<String>(
      // `value`, not `initialValue`: the app builds on Flutter 3.29, which
      // does not have the newer name. The key rebuilds the field when the
      // value changes from outside (e.g. a reset on going back to Basic).
      key: ValueKey(value),
      value: options.any((o) => o.$1 == value) ? value : null,
      isExpanded: true,
      dropdownColor: colors.bgCard,
      style: TextStyle(color: colors.textMain, fontSize: 15),
      decoration: const InputDecoration(isDense: true),
      items: [
        for (final (v, label) in options)
          DropdownMenuItem(value: v, child: Text(label)),
      ],
      onChanged: enabled ? (v) => v == null ? null : onChanged(v) : null,
    );
  }
}

/// A date box that opens the platform picker. Values are ISO yyyy-mm-dd, as
/// the engine reads them; shown as dd-mm-yyyy.
class CalcDateField extends StatelessWidget {
  const CalcDateField({
    super.key,
    required this.value,
    required this.onChanged,
    required this.first,
    required this.last,
    this.error = false,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final DateTime first;
  final DateTime last;
  final bool error;

  static String _iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static DateTime? _parse(String v) {
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(v);
    if (m == null) return null;
    return DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final current = _parse(value);
    final shown =
        current == null
            ? 'Select date'
            : '${value.substring(8, 10)}-${value.substring(5, 7)}-'
                '${value.substring(0, 4)}';

    Future<void> pick() async {
      var initial = current ?? DateTime.now();
      if (initial.isBefore(first)) initial = first;
      if (initial.isAfter(last)) initial = last;
      final picked = await showDatePicker(
        context: context,
        initialDate: initial,
        firstDate: first,
        lastDate: last,
      );
      if (picked != null) onChanged(_iso(picked));
    }

    return Material(
      color: colors.inputBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.input),
        side: BorderSide(color: error ? colors.danger : colors.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.input),
        onTap: pick,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              Icon(
                Icons.calendar_today_outlined,
                size: 17,
                color: colors.textMuted,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  shown,
                  style: TextStyle(
                    color: current == null ? colors.textMuted : colors.textMain,
                    fontSize: 15,
                  ),
                ),
              ),
              if (current != null)
                InkWell(
                  onTap: () => onChanged(''),
                  customBorder: const CircleBorder(),
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Icon(Icons.close, size: 18, color: colors.textMuted),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A dismissible coloured banner for notices.
class NoticeBanner extends StatelessWidget {
  const NoticeBanner({
    super.key,
    required this.text,
    this.color,
    this.icon = Icons.info_outline,
    this.onDismiss,
    this.action,
  });

  final String text;
  final Color? color;
  final IconData icon;
  final VoidCallback? onDismiss;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final tint = color ?? colors.info;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tint.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 17, color: tint),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  text,
                  style: TextStyle(
                    color: colors.textMain,
                    fontSize: 12.5,
                    height: 1.4,
                  ),
                ),
                if (action != null) ...[const SizedBox(height: 6), action!],
              ],
            ),
          ),
          if (onDismiss != null)
            IconButton(
              visualDensity: VisualDensity.compact,
              iconSize: 17,
              onPressed: onDismiss,
              icon: Icon(Icons.close, color: colors.textMuted),
              tooltip: 'Dismiss',
            )
          else
            const SizedBox(width: 6),
        ],
      ),
    );
  }
}

/// Two fields side by side (`.form-grid-2`).
class FieldRow extends StatelessWidget {
  const FieldRow({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const SizedBox(width: 12),
          Expanded(child: children[i]),
        ],
      ],
    );
  }
}
