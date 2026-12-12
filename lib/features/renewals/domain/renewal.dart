import 'dart:ui' show Color;

import '../../../core/data/paged.dart';

/// The renewal register lives on the phone only (VIDHUL, 11 Dec 2026): the
/// server no longer stores, reads or serves policyholder registers (its
/// renewals app and tables were removed, 12 Dec 2026). The rules below are
/// the server's, moved here:
/// `apps/renewals/selectors.py` (urgency, counts, search, order, WhatsApp
/// text) and `services/status_workflow.py` (statuses).

/// Stored status values are the server's: `pending` shows as Draft and
/// `renewed` as Active. In list order.
const List<Choice> renewalStatuses = [
  Choice(RenewalStatus.draft, 'Draft'),
  Choice(RenewalStatus.contacted, 'Contacted'),
  Choice(RenewalStatus.approved, 'Approved'),
  Choice(RenewalStatus.active, 'Active'),
  Choice(RenewalStatus.lost, 'Lost'),
];

abstract final class RenewalStatus {
  static const draft = 'pending';
  static const contacted = 'contacted';
  static const approved = 'approved';
  static const active = 'renewed';
  static const lost = 'lost';

  static bool isValid(String s) => renewalStatuses.any((c) => c.value == s);

  static String label(String s) =>
      renewalStatuses
          .firstWhere((c) => c.value == s, orElse: () => Choice(s, s))
          .label;
}

/// The register row for a policy a document names, matched on the policy
/// number or the vehicle registration, ignoring spaces, dashes and case (as
/// the server matched before the register moved to the phone). The latest
/// expiry wins when a policy is in more than one month; null when nothing
/// matches or both numbers are blank.
RenewalRow? findInRegister(
  Iterable<RenewalRow> rows, {
  String policyNumber = '',
  String registrationNo = '',
}) {
  final policy = _compact(policyNumber);
  final reg = _compact(registrationNo);
  if (policy.isEmpty && reg.isEmpty) return null;
  RenewalRow? best;
  for (final r in rows) {
    final hit =
        (policy.isNotEmpty && _compact(r.policyNumber) == policy) ||
        (reg.isNotEmpty && _compact(r.registrationNo) == reg);
    if (hit && (best == null || r.expiryDate.isAfter(best.expiryDate))) {
      best = r;
    }
  }
  return best;
}

String _compact(String s) =>
    s.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');

/// A date without a time, so day counts never drift across midnight or a
/// daylight-saving change.
DateTime dateOnly(DateTime d) => DateTime.utc(d.year, d.month, d.day);

/// `2026-12`, the key of a register month.
String monthKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';

const _monthNames = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// `Dec '26`, as the server's month selector labels it.
String monthLabel(DateTime d) =>
    "${_monthNames[d.month - 1]} '${(d.year % 100).toString().padLeft(2, '0')}";

DateTime addMonths(DateTime d, int n) {
  final index = d.year * 12 + (d.month - 1) + n;
  return DateTime.utc(index ~/ 12, index % 12 + 1);
}

/// The three register months an agent works on: this month and the next two
/// (`identity.active_register_months`). Older months are deleted from the
/// phone; later ones cannot be imported yet.
List<DateTime> activeRegisterMonths(DateTime today) {
  final start = DateTime.utc(today.year, today.month);
  return [for (var i = 0; i < 3; i++) addMonths(start, i)];
}

/// One policy on the agent's register, as stored on this phone. Money is in
/// paise so nothing is lost to floating point.
class RenewalRow {
  const RenewalRow({
    required this.id,
    required this.month,
    required this.policyNumber,
    required this.clientName,
    required this.expiryDate,
    required this.policyExpiryDate,
    this.odExpiryDate,
    required this.contactNumber,
    this.productCode = '',
    this.productName = '',
    this.registrationNo = '',
    this.insuredCode = '',
    this.insuredPinCode = '',
    this.operatingOffice = '',
    this.sumInsuredPaise = 0,
    this.grossPremiumPaise = 0,
    this.gstPaise = 0,
    this.netPremiumPaise = 0,
    this.status = RenewalStatus.draft,
    this.notes = '',
  });

  final int id;

  /// `2026-12`: the register (the insurer's monthly report) it came from.
  final String month;
  final String policyNumber;
  final String clientName;

  /// The date the row is worked to: the policy expiry, or the OD expiry when
  /// only that falls in the register's month.
  final DateTime expiryDate;
  final DateTime policyExpiryDate;
  final DateTime? odExpiryDate;

  /// A 10-digit Indian mobile, or '' when the report had none usable.
  final String contactNumber;
  final String productCode;
  final String productName;
  final String registrationNo;
  final String insuredCode;
  final String insuredPinCode;
  final String operatingOffice;
  final int sumInsuredPaise;
  final int grossPremiumPaise;
  final int gstPaise;
  final int netPremiumPaise;
  final String status;
  final String notes;

  String get statusLabel => RenewalStatus.label(status);

  /// "Mr. Ravi Kumar" shows as "Ravi Kumar" (`display_client_name`).
  String get displayName {
    final text = clientName.replaceAll(RegExp(r'\s+'), ' ').trim();
    final stripped =
        text
            .replaceFirst(
              RegExp(r'^(?:mr|mrs|ms|miss)\.?\s+', caseSensitive: false),
              '',
            )
            .trim();
    return stripped.isEmpty ? text : stripped;
  }

  int daysToExpiry(DateTime today) =>
      dateOnly(expiryDate).difference(dateOnly(today)).inDays;

  /// `expired`, `critical` (7 days or less), `nearing` (30), `upcoming` (60)
  /// or `safe`, as the web page colours the row.
  String urgency(DateTime today) {
    final d = daysToExpiry(today);
    if (d < 0) return 'expired';
    if (d <= 7) return 'critical';
    if (d <= 30) return 'nearing';
    if (d <= 60) return 'upcoming';
    return 'safe';
  }

  String countdown(DateTime today) {
    final d = daysToExpiry(today);
    if (d < 0) return 'Expired ${-d} days ago';
    if (d == 0) return 'Expires today';
    return '$d days left';
  }

  String get sumInsuredDisplay =>
      sumInsuredPaise == 0 ? '' : formatIndianPaise(sumInsuredPaise, places: 0);
  String get netPremiumDisplay =>
      netPremiumPaise == 0 ? '' : formatIndianPaise(netPremiumPaise, places: 2);

  /// `tel:+91…`, or '' with no usable mobile.
  String get callLink => contactNumber.isEmpty ? '' : 'tel:+91$contactNumber';

  /// The server's reminder text, unchanged (`selectors._wa_link`).
  String get whatsappLink {
    if (contactNumber.isEmpty) return '';
    final message =
        'Dear $clientName, your policy $policyNumber '
        'expires on ${formatDay(expiryDate)}. '
        'Please contact us to renew your policy at the earliest.';
    return 'https://wa.me/91$contactNumber?text=${Uri.encodeComponent(message)}';
  }

  RenewalRow copyWith({String? status, String? notes}) => RenewalRow(
    id: id,
    month: month,
    policyNumber: policyNumber,
    clientName: clientName,
    expiryDate: expiryDate,
    policyExpiryDate: policyExpiryDate,
    odExpiryDate: odExpiryDate,
    contactNumber: contactNumber,
    productCode: productCode,
    productName: productName,
    registrationNo: registrationNo,
    insuredCode: insuredCode,
    insuredPinCode: insuredPinCode,
    operatingOffice: operatingOffice,
    sumInsuredPaise: sumInsuredPaise,
    grossPremiumPaise: grossPremiumPaise,
    gstPaise: gstPaise,
    netPremiumPaise: netPremiumPaise,
    status: status ?? this.status,
    notes: notes ?? this.notes,
  );
}

/// 1,23,45,678 grouping (`format_indian_number`), from paise. Half rounds up.
String formatIndianPaise(int paise, {int places = 0}) {
  final negative = paise < 0;
  var abs = paise.abs();
  String whole;
  String fraction = '';
  if (places == 0) {
    whole = ((abs + 50) ~/ 100).toString();
  } else {
    whole = (abs ~/ 100).toString();
    fraction = (abs % 100).toString().padLeft(2, '0');
  }
  if (whole.length > 3) {
    var prefix = whole.substring(0, whole.length - 3);
    final suffix = whole.substring(whole.length - 3);
    final groups = <String>[];
    while (prefix.isNotEmpty) {
      final cut = prefix.length > 2 ? prefix.length - 2 : 0;
      groups.insert(0, prefix.substring(cut));
      prefix = prefix.substring(0, cut);
    }
    whole = [...groups, suffix].join(',');
  }
  return '${negative ? '-' : ''}$whole${places == 0 ? '' : '.$fraction'}';
}

/// The four figures on the Total tracked card, for this month's register
/// (`renewal_kpis_agent`).
Map<String, int> renewalKpis(Iterable<RenewalRow> thisMonth, DateTime today) {
  var total = 0, critical = 0, nearing = 0, sent = 0;
  for (final r in thisMonth) {
    total++;
    final d = r.daysToExpiry(today);
    if (d >= 0 && d <= 7) critical++;
    if (d > 7 && d <= 30) nearing++;
    if (r.status == RenewalStatus.contacted) sent++;
  }
  return {
    'total': total,
    'critical': critical,
    'nearing': nearing,
    'sent': sent,
  };
}

/// One month's rows as the register shows them (`renewals_for_agent`): due
/// (today or later) or, for the Expired tab, already past; then the search
/// (client, policy or mobile) and status filters; soonest expiry first.
List<RenewalRow> selectRenewals(
  Iterable<RenewalRow> rows, {
  required DateTime today,
  bool expired = false,
  String query = '',
  String status = '',
}) {
  final q = query.trim().toLowerCase();
  final out =
      rows.where((r) {
        final d = r.daysToExpiry(today);
        if (expired ? d >= 0 : d < 0) return false;
        if (status.isNotEmpty && r.status != status) return false;
        if (q.isEmpty) return true;
        return r.clientName.toLowerCase().contains(q) ||
            r.policyNumber.toLowerCase().contains(q) ||
            r.contactNumber.contains(q);
      }).toList();
  out.sort((a, b) {
    final byDate = a.expiryDate.compareTo(b.expiryDate);
    if (byDate != 0) return byDate;
    final byName = a.clientName.compareTo(b.clientName);
    if (byName != 0) return byName;
    final byPolicy = a.policyNumber.compareTo(b.policyNumber);
    return byPolicy != 0 ? byPolicy : a.id.compareTo(b.id);
  });
  return out;
}

Color urgencyColor(String urgency) => switch (urgency) {
  'critical' || 'expired' => const Color(0xFFDC2626),
  'nearing' => const Color(0xFFF97316),
  'upcoming' => const Color(0xFFF59E0B),
  _ => const Color(0xFF64748B),
};

Color renewalStatusColor(String status) => switch (status) {
  RenewalStatus.draft => const Color(0xFFF59E0B),
  RenewalStatus.contacted => const Color(0xFF3B82F6),
  RenewalStatus.approved => const Color(0xFF7C3AED),
  RenewalStatus.active => const Color(0xFF16A34A),
  RenewalStatus.lost => const Color(0xFFDC2626),
  _ => const Color(0xFF64748B),
};
