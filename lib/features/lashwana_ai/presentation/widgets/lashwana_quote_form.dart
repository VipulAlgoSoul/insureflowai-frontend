import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../../core/format/money.dart';
import '../../../../core/theme/app_colors.dart';
import '../../domain/lashwana_models.dart';
import '../../domain/lashwana_strings.dart';
import '../lashwana_controller.dart';
import 'lashwana_brand.dart';

/// Called with the product and the form's values when the agent taps
/// Calculate.
typedef FormSubmit = void Function(String product, Map<String, Object?> values);

/// The fill-in quote form: chips for choices, amounts and dates, the rest of
/// the questions appearing as the answers they depend on are given. It sends
/// once; a refused or incomplete form comes back as a new card.
class LashwanaQuoteForm extends StatefulWidget {
  const LashwanaQuoteForm({
    super.key,
    required this.card,
    required this.onSubmit,
    this.onChat,
  });

  final QuoteFormCard card;
  final FormSubmit? onSubmit;

  /// Sends a chat message instead ("I'd rather chat about this").
  final ValueChanged<String>? onChat;

  @override
  State<LashwanaQuoteForm> createState() => _LashwanaQuoteFormState();
}

class _LashwanaQuoteFormState extends State<LashwanaQuoteForm>
    with AutomaticKeepAliveClientMixin {
  // Kept alive in the chat list: scrolled away and back, the form keeps what
  // was typed and that it was sent.
  @override
  bool get wantKeepAlive => true;

  late final Map<String, Object?> _values = _initial();
  final _text = <String, TextEditingController>{};
  bool _sent = false;

  /// Folded away to one line: by the close button, or because the agent
  /// chose to answer in chat. Reopening shows it as it was left.
  bool _closed = false;
  bool _chatting = false;
  int _nextRow = 0;

  /// The card's values, with every group's rows given a private `_id` so a
  /// row keeps its typed text when another row is removed.
  Map<String, Object?> _initial() {
    final out = <String, Object?>{};
    for (final f in widget.card.fields) {
      final v = widget.card.values[f.key];
      if (f.isGroup) {
        final rows =
            v is List
                ? v.whereType<Map<String, Object?>>().toList()
                : f.defaultRows;
        out[f.key] = [for (final r in rows) _row(r)];
      } else if (v is List) {
        out[f.key] = List<String>.from(v);
      } else if (v != null) {
        out[f.key] = v;
      }
    }
    return out;
  }

  Map<String, Object?> _row([Map<String, Object?> from = const {}]) => {
    ...from,
    '_id': _nextRow++,
  };

  QuoteFormCard get _card => widget.card;

  /// Set on every build, from the chat's language.
  LashwanaStrings _s = LashwanaStrings.english;

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _controller(String slot, Object? initial) =>
      _text.putIfAbsent(
        slot,
        () => TextEditingController(text: initial == null ? '' : '$initial'),
      );

  /// Sets [key] in [target] (the form, or one group row), then clears any
  /// choice that no longer fits (a Bundled cover after "Existing car").
  void _set(Map<String, Object?> target, String key, Object? value) {
    setState(() {
      if (value == null || (value is String && value.isEmpty)) {
        target.remove(key);
      } else {
        target[key] = value;
      }
      _prune(_card.fields, _values, const {});
    });
  }

  void _prune(
    List<FormFieldSpec> fields,
    Map<String, Object?> target,
    Map<String, Object?> scope,
  ) {
    for (final f in visibleFields(fields, target, scope: scope)) {
      final v = target[f.key];
      final seen = {...scope, ...target};
      if (f.isGroup && v is List) {
        for (final row in v.whereType<Map<String, Object?>>()) {
          _prune(f.fields, row, seen);
        }
        continue;
      }
      if (!f.isChoice || v == null) continue;
      final allowed = f.optionsFor(seen).map((o) => o.value).toSet();
      if (v is List) {
        target[f.key] = v.where(allowed.contains).toList();
      } else if (!allowed.contains(v)) {
        target.remove(f.key);
      }
    }
  }

  /// Only what is on screen is sent: hidden answers stay behind.
  Map<String, Object?> _out(
    List<FormFieldSpec> fields,
    Map<String, Object?> target,
    Map<String, Object?> scope,
  ) {
    final out = <String, Object?>{};
    for (final f in visibleFields(fields, target, scope: scope)) {
      final v = target[f.key];
      if (v == null) continue;
      if (f.isGroup && v is List) {
        out[f.key] = [
          for (final row in v.whereType<Map<String, Object?>>())
            _out(f.fields, row, {...scope, ...target}),
        ];
      } else {
        out[f.key] = v;
      }
    }
    return out;
  }

  void _submit() {
    final out = _out(_card.fields, _values, const {});
    setState(() => _sent = true);
    widget.onSubmit?.call(_card.product, out);
  }

  /// "Yuva Bharat premium" → "Yuva Bharat".
  String get _product =>
      _card.title.replaceAll(RegExp(r'\s+(premium|പ്രീമിയം)$'), '');

  void _chatInstead() {
    setState(() {
      _closed = true;
      _chatting = true;
    });
    widget.onChat?.call(_s.chatInsteadMessage(_product));
  }

  Widget _folded(BuildContext context) {
    final colors = context.colors;
    final note =
        _sent
            ? _s.sent
            : _chatting
            ? _s.answeringInChat
            : _s.closed;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
      decoration: BoxDecoration(
        color: LashwanaBrand.bubble(context),
        border: Border.all(color: colors.border),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(Icons.edit_note_rounded, size: 18, color: colors.textMuted),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              '${_card.title} · $note',
              style: TextStyle(fontSize: 12.5, color: colors.textMuted),
            ),
          ),
          TextButton(
            key: const ValueKey('lashwana-form-reopen'),
            onPressed: () => setState(() => _closed = false),
            child: Text(_s.openForm),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    _s = context.select((LashwanaController c) => c.strings);
    if (_closed) return _folded(context);
    final colors = context.colors;
    final fields = _card.visible(_values);
    final missing = _card.missing(_values, _s);
    final canSend = !_sent && missing.isEmpty && widget.onSubmit != null;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: LashwanaBrand.bubble(context),
        border: Border.all(color: LashwanaBrand.softBorder(context)),
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(4),
          topRight: Radius.circular(16),
          bottomLeft: Radius.circular(16),
          bottomRight: Radius.circular(16),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.edit_note_rounded,
                size: 20,
                color: LashwanaBrand.indigo,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _card.title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: colors.textMain,
                  ),
                ),
              ),
              IconButton(
                key: const ValueKey('lashwana-form-close'),
                tooltip: _s.closeForm,
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.close_rounded,
                  size: 20,
                  color: colors.textMuted,
                ),
                onPressed: () => setState(() => _closed = true),
              ),
            ],
          ),
          if (!_sent && widget.onChat != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const ValueKey('lashwana-form-chat'),
                style: TextButton.styleFrom(
                  foregroundColor: LashwanaBrand.indigo,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  minimumSize: const Size(0, 40),
                ),
                onPressed: _chatInstead,
                icon: const Icon(Icons.chat_bubble_outline_rounded, size: 16),
                label: Text(
                  _s.chatInstead,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          if (_card.error.isNotEmpty) ...[
            const SizedBox(height: 8),
            _Notice(_card.error),
          ],
          for (final f in fields)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: AbsorbPointer(
                absorbing: _sent,
                child: _field(f, _values, const {}, f.key),
              ),
            ),
          const SizedBox(height: 14),
          if (!_sent && missing.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                _s.stillNeeded(missing),
                style: TextStyle(fontSize: 11.5, color: colors.textMuted),
              ),
            ),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              key: const ValueKey('lashwana-form-submit'),
              style: FilledButton.styleFrom(
                backgroundColor: LashwanaBrand.indigo,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(46),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(23),
                ),
              ),
              onPressed: canSend ? _submit : null,
              icon: Icon(
                _sent ? Icons.check_rounded : Icons.calculate_outlined,
                size: 18,
              ),
              label: Text(_sent ? _s.sent : _card.submitLabel),
            ),
          ),
        ],
      ),
    );
  }

  /// One field. [target] holds its value (the form, or a group row),
  /// [scope] the form's answers a row's conditions may name, and [slot] a
  /// stable name for its text controller.
  Widget _field(
    FormFieldSpec f,
    Map<String, Object?> target,
    Map<String, Object?> scope,
    String slot,
  ) {
    if (f.isGroup) return _group(f);
    final colors = context.colors;
    final seen = {...scope, ...target};
    final Widget input = switch (f.type) {
      'choice' => _chips(f, target, seen, multi: false),
      'multi' => _chips(f, target, seen, multi: true),
      'date' => _date(f, target, slot),
      _ => _typed(f, target, slot),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          f.label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: colors.textMain,
          ),
        ),
        if (f.hint.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              f.hint,
              style: TextStyle(fontSize: 11, color: colors.textMuted),
            ),
          ),
        const SizedBox(height: 6),
        input,
      ],
    );
  }

  /// Repeated rows (members of a family policy), each its own small panel.
  Widget _group(FormFieldSpec f) {
    final colors = context.colors;
    final rows =
        (_values[f.key] as List?)?.whereType<Map<String, Object?>>().toList() ??
        <Map<String, Object?>>[];
    _values[f.key] = rows;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          f.label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: colors.textMain,
          ),
        ),
        for (var i = 0; i < rows.length; i++)
          Container(
            key: ValueKey('lashwana-form-${f.key}-${rows[i]['_id']}'),
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.fromLTRB(12, 6, 6, 12),
            decoration: BoxDecoration(
              color: LashwanaBrand.inset(context),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${f.itemLabel} ${i + 1}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: LashwanaBrand.softInk(context),
                        ),
                      ),
                    ),
                    if (rows.length > f.min)
                      IconButton(
                        tooltip: _s.removeRow(f.itemLabel, i + 1),
                        visualDensity: VisualDensity.compact,
                        icon: Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: colors.textMuted,
                        ),
                        onPressed: () => setState(() => rows.removeAt(i)),
                      )
                    else
                      const SizedBox(height: 40),
                  ],
                ),
                for (final sub in visibleFields(
                  f.fields,
                  rows[i],
                  scope: _values,
                ))
                  Padding(
                    padding: const EdgeInsets.only(top: 8, right: 6),
                    child: _field(
                      sub,
                      rows[i],
                      _values,
                      '${f.key}.${rows[i]['_id']}.${sub.key}',
                    ),
                  ),
              ],
            ),
          ),
        if (rows.length < f.max)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: OutlinedButton.icon(
              key: ValueKey('lashwana-form-add-${f.key}'),
              style: OutlinedButton.styleFrom(
                foregroundColor: LashwanaBrand.indigo,
                side: BorderSide(color: LashwanaBrand.softBorder(context)),
                minimumSize: const Size(0, 40),
                shape: const StadiumBorder(),
              ),
              onPressed: () => setState(() => rows.add(_row())),
              icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
              label: Text(f.addLabel),
            ),
          ),
      ],
    );
  }

  Widget _chips(
    FormFieldSpec f,
    Map<String, Object?> target,
    Map<String, Object?> seen, {
    required bool multi,
  }) {
    final current = target[f.key];
    final picked =
        multi
            ? (current is List ? current.cast<String>() : const <String>[])
            : <String>[if (current is String) current];
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final o in f.optionsFor(seen))
          _Chip(
            label: o.label,
            selected: picked.contains(o.value),
            onTap: () {
              if (!multi) {
                _set(target, f.key, picked.contains(o.value) ? null : o.value);
                return;
              }
              final next = [...picked];
              next.contains(o.value) ? next.remove(o.value) : next.add(o.value);
              _set(target, f.key, next);
            },
          ),
      ],
    );
  }

  /// Numbers, amounts and short text.
  Widget _typed(FormFieldSpec f, Map<String, Object?> target, String slot) {
    final colors = context.colors;
    final money = f.type == 'money';
    final text = f.type == 'text';
    final controller = _controller(slot, target[f.key]);
    final value = target[f.key];
    final amount = money && value is String ? num.tryParse(value) : null;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: colors.border),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          key: ValueKey('lashwana-form-$slot'),
          controller: controller,
          keyboardType:
              text
                  ? TextInputType.text
                  : const TextInputType.numberWithOptions(decimal: true),
          inputFormatters:
              text
                  ? null
                  : [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
          style: TextStyle(fontSize: 15, color: colors.textMain),
          decoration: InputDecoration(
            isDense: true,
            prefixText: money ? '₹ ' : null,
            suffixText: f.unit.isEmpty ? null : f.unit,
            filled: true,
            fillColor: LashwanaBrand.bubble(context),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 12,
            ),
            border: border,
            enabledBorder: border,
          ),
          onChanged: (t) => _set(target, f.key, t.trim()),
        ),
        if (amount != null && amount >= 1000)
          Padding(
            padding: const EdgeInsets.only(top: 4, left: 4),
            child: Text(
              formatRupees(amount, decimals: 0),
              style: TextStyle(fontSize: 11.5, color: colors.textMuted),
            ),
          ),
        if (f.presets.isNotEmpty) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            children: [
              for (final p in f.presets)
                _Chip(
                  label: p.label,
                  selected: value == p.value,
                  onTap: () {
                    controller.text = p.value == 'max' ? '' : p.value;
                    _set(target, f.key, p.value);
                  },
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _date(FormFieldSpec f, Map<String, Object?> target, String slot) {
    final colors = context.colors;
    final value = target[f.key];
    final parsed = value is String ? DateTime.tryParse(value) : null;
    return InkWell(
      key: ValueKey('lashwana-form-$slot'),
      borderRadius: BorderRadius.circular(12),
      onTap: () async {
        final now = DateTime.now();
        final picked = await showDatePicker(
          context: context,
          initialDate:
              parsed ?? (f.key == 'dob' ? DateTime(now.year - 30) : now),
          firstDate: DateTime(now.year - 100),
          lastDate: DateTime(now.year + 2),
        );
        if (picked != null) _set(target, f.key, _iso(picked));
      },
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: LashwanaBrand.bubble(context),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colors.border),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                parsed == null ? _s.chooseDate : _pretty(parsed),
                style: TextStyle(
                  fontSize: 15,
                  color: parsed == null ? colors.textMuted : colors.textMain,
                ),
              ),
            ),
            Icon(
              Icons.calendar_today_outlined,
              size: 16,
              color: colors.textMuted,
            ),
          ],
        ),
      ),
    );
  }

  static String _iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  static String _pretty(DateTime d) =>
      '${d.day} ${_months[d.month - 1]} ${d.year}';
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? LashwanaBrand.indigo : LashwanaBrand.soft(context),
      shape: StadiumBorder(
        side: BorderSide(
          color:
              selected
                  ? LashwanaBrand.indigo
                  : LashwanaBrand.softBorder(context),
        ),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 36),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: selected ? Colors.white : LashwanaBrand.softInk(context),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = LashwanaBrand.tone(context, 'danger');
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: t.bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(text, style: TextStyle(fontSize: 12, color: t.fg)),
    );
  }
}
