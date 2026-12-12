/// Reading the server's Asha Kiran result the way the web page renders it.
/// Pure Dart; every figure is the server's.
library;

import '../../../../core/format/money.dart';

/// `fmt`: rupees, no paise.
String ashakiranMoney(Object? n) =>
    formatRupees(n is num ? n : num.tryParse('$n') ?? 0, decimals: 0);

/// One line of the estimate or the breakup.
class AshakiranLine {
  const AshakiranLine(this.label, this.amount, {this.kind = 'charge'});
  final String label;

  /// Already formatted, with "− " in front of a discount.
  final String amount;

  /// The server's kind: charge / discount / subtotal / total.
  final String kind;

  bool get isDiscount => kind == 'discount';
}

AshakiranLine _line(Map line) {
  final kind = '${line['kind']}';
  final discount = kind == 'discount';
  return AshakiranLine(
    '${line['label']}',
    '${discount ? '− ' : ''}${ashakiranMoney(line['amount'])}',
    kind: kind,
  );
}

List<Map> _breakup(Map<String, dynamic> r) => [
  for (final l in (r['breakup'] as List? ?? const []))
    if (l is Map) l,
];

/// `renderEstimate`'s caption: "Total premium · 2 members · 1 year".
String estimateCaption(Map<String, dynamic> r) {
  final n = (r['member_count'] as num?)?.toInt() ?? 0;
  return 'Total premium · $n member${n == 1 ? '' : 's'} · 1 year';
}

/// `renderEstimate`'s lines: base - each girl child discount + cataract +
/// each rider + GST, adding up to the total.
List<AshakiranLine> estimateLines(Map<String, dynamic> r) => [
  AshakiranLine('Base premium', ashakiranMoney(r['total_base'])),
  for (final line in _breakup(r))
    if ('${line['code']}'.startsWith('girl_child_') ||
        line['code'] == 'cataract' ||
        '${line['code']}'.startsWith('member_'))
      _line(line),
  AshakiranLine('GST (nil)', ashakiranMoney(r['gst'])),
];

/// `renderBreakup`: every server line, in order.
List<AshakiranLine> breakupLines(Map<String, dynamic> r) => [
  for (final line in _breakup(r)) _line(line),
];

/// `showRemoved`: "Critical Illness removed: reason." for each.
String removedText(List removed, {String? label}) => [
  for (final g in removed)
    if (g is Map) '${label ?? g['label']} removed: ${g['reason']}',
].join(' ');

/// `renderCataract`'s amount: "₹1,234 for 3 members, 1 year", or null when
/// the server offers no Optional Cover I.
String? cataractAmountText(Map<String, dynamic> r) {
  for (final o in (r['policy_rider_options'] as List? ?? const [])) {
    if (o is Map && o['code'] == 'cataract_revision') {
      return '${ashakiranMoney(o['amount'])} for ${r['member_count']} '
          'members, 1 year';
    }
  }
  return null;
}

/// The cataract removals in `policy_riders_removed`.
List cataractRemoved(Map<String, dynamic> r) => [
  for (final g in (r['policy_riders_removed'] as List? ?? const []))
    if (g is Map && g['code'] == 'cataract_revision') g,
];
