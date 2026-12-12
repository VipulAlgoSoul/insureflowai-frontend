/// Indian-grouped rupee formatting, matching the web's
/// `value.toLocaleString('en-IN', {minimumFractionDigits: 2, ...})`:
/// ₹1,09,729.00, not ₹109,729.00.
///
/// Written by hand because the app does not depend on `intl`, and the grouping
/// rule is small: the last three digits, then pairs.
String formatRupees(num value, {int decimals = 2}) {
  final negative = value < 0;
  final fixed = value.abs().toStringAsFixed(decimals);
  final dot = fixed.indexOf('.');
  final whole = dot == -1 ? fixed : fixed.substring(0, dot);
  final fraction = dot == -1 ? '' : fixed.substring(dot);

  String grouped;
  if (whole.length <= 3) {
    grouped = whole;
  } else {
    final head = whole.substring(0, whole.length - 3);
    final tail = whole.substring(whole.length - 3);
    final pairs = <String>[];
    for (var end = head.length; end > 0; end -= 2) {
      pairs.insert(0, head.substring(end - 2 < 0 ? 0 : end - 2, end));
    }
    grouped = '${pairs.join(',')},$tail';
  }
  return '${negative ? '-' : ''}₹$grouped$fraction';
}

/// The web's `pcMoney`: a number is formatted, anything else is reported as
/// missing rather than shown as ₹0.00.
String moneyOrMissing(Object? value) =>
    value is num && value.isFinite
        ? formatRupees(value)
        : 'Not provided in priced result';
