import 'dart:ui' show Color;

import '../../../core/data/paged.dart';

/// A CRM contact, kept on this phone only (never on the server).
///
/// The server's CRM was retired on 14 Dec 2026 (`/api/v1/crm/*` answers 410
/// `crm_on_device`); the website keeps its own copy in the browser. The
/// fields and rules are the web device CRM's (`quotes/js/device_crm.js`).
class CrmLead {
  const CrmLead({
    required this.id,
    required this.clientName,
    this.phone = '',
    this.email = '',
    this.address = '',
    this.productType = 'motor',
    this.policyRef = '',
    this.vehicleReg = '',
    this.premium,
    this.expiryDate,
    this.status = CrmStatus.newLead,
    this.notes = '',
    this.quoteKeys = const [],
    this.createdAt,
    this.updatedAt,
    this.activities = const [],
  });

  final int id;
  final String clientName;
  final String phone;
  final String email;
  final String address;
  final String productType;
  final String policyRef;
  final String vehicleReg;
  final double? premium;

  /// A calendar day (UTC midnight), or null.
  final DateTime? expiryDate;
  final String status;
  final String notes;

  /// The quotes this contact came from: `car:12`, `product:34`.
  final List<String> quoteKeys;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  /// Newest first.
  final List<CrmActivity> activities;

  String get productLabel => crmProductLabel(productType);
  String get statusLabel => crmStatusLabel(status);

  /// Up to two capitals: "Ravi Kumar" -> "RK".
  String get initials =>
      clientName
          .trim()
          .split(RegExp(r'\s+'))
          .where((w) => w.isNotEmpty)
          .take(2)
          .map((w) => w[0])
          .join()
          .toUpperCase();

  /// Whole days from [today] (default: now) to the expiry; negative is past.
  int? daysToExpiry([DateTime? today]) {
    final e = expiryDate;
    if (e == null) return null;
    return e.difference(crmDay(today ?? DateTime.now())).inDays;
  }

  /// The web card's expiry caption.
  String get expiryCaption {
    final d = daysToExpiry();
    if (d == null) return 'No expiry date';
    if (d < 0) return 'Expired';
    if (d == 0) return 'Expires today';
    return '$d ${d == 1 ? 'day' : 'days'} left';
  }

  bool get expiryNeedsAttention => (daysToExpiry() ?? 99) <= 7;

  String get callLink {
    final d = digitsOf(phone);
    return d.isEmpty ? '' : 'tel:$d';
  }

  /// The same WhatsApp text as the web CRM's.
  String get whatsappLink {
    var d = bareMobile(phone);
    if (d.isEmpty) return '';
    if (d.length == 10) d = '91$d';
    final msg =
        'Dear ${clientName.trim()}, this is a reminder from InsureFlowAI '
        'regarding your insurance policy.';
    return 'https://wa.me/$d?text=${Uri.encodeComponent(msg)}';
  }

  /// Search across name, phone, email, vehicle and policy, as the web does.
  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return [
      clientName,
      phone,
      email,
      vehicleReg,
      policyRef,
    ].any((f) => f.toLowerCase().contains(q));
  }
}

/// One line of a contact's history.
class CrmActivity {
  const CrmActivity(this.type, this.description, this.createdAt);

  final String type;
  final String description;
  final DateTime? createdAt;
}

/// `CRMLead.Status` on the server, in pipeline order.
class CrmStatus {
  const CrmStatus._();

  static const newLead = 'new';
  static const contacted = 'contacted';
  static const interested = 'interested';
  static const quoteSent = 'quote_sent';
  static const renewalDue = 'renewal_due';
  static const converted = 'converted';
  static const lost = 'lost';

  static bool isValid(String s) => crmStatusChoices.any((c) => c.value == s);
}

const crmStatusChoices = [
  Choice(CrmStatus.newLead, 'New'),
  Choice(CrmStatus.contacted, 'Contacted'),
  Choice(CrmStatus.interested, 'Interested'),
  Choice(CrmStatus.quoteSent, 'Quote Sent'),
  Choice(CrmStatus.renewalDue, 'Renewal Due'),
  Choice(CrmStatus.converted, 'Converted'),
  Choice(CrmStatus.lost, 'Lost'),
];

const crmProductChoices = [
  Choice('motor', 'Motor Insurance'),
  Choice('health', 'Health Insurance'),
  Choice('commercial', 'Commercial'),
  Choice('home', 'Home Insurance'),
  Choice('life', 'Life Insurance'),
  Choice('other', 'Other'),
];

String _label(List<Choice> choices, String value) =>
    choices
        .firstWhere((c) => c.value == value, orElse: () => Choice(value, value))
        .label;

String crmStatusLabel(String s) => _label(crmStatusChoices, s);
String crmProductLabel(String p) => _label(crmProductChoices, p);

/// The calendar day of [d], as UTC midnight (dates compare cleanly).
DateTime crmDay(DateTime d) => DateTime.utc(d.year, d.month, d.day);

String digitsOf(String v) => v.replaceAll(RegExp(r'\D'), '');

/// The bare 10-digit mobile: "+91 98765 43210" -> "9876543210".
String bareMobile(String v) {
  var d = digitsOf(v);
  if (d.length == 12 && d.startsWith('91')) {
    d = d.substring(2);
  } else if (d.length == 11 && d.startsWith('0')) {
    d = d.substring(1);
  }
  return d;
}

/// The last ten digits, '' when there are fewer: how a quote finds the
/// contact it belongs to.
String last10(String phone) {
  final d = digitsOf(phone);
  return d.length >= 10 ? d.substring(d.length - 10) : '';
}

/// The figures across the top of the CRM page, worked out on this phone.
class CrmSummary {
  const CrmSummary({
    this.kpis = const {},
    this.alerts = const {},
    this.followUps = const [],
  });

  factory CrmSummary.of(List<CrmLead> leads, DateTime today) {
    bool inWindow(CrmLead l, int from, int to, {bool fromInclusive = false}) {
      final d = l.daysToExpiry(today);
      if (d == null) return false;
      return (fromInclusive ? d >= from : d > from) && d <= to;
    }

    int count(String s) => leads.where((l) => l.status == s).length;
    final open = leads.where((l) => l.status != CrmStatus.converted);
    final followUps =
        open.where((l) => inWindow(l, 0, 7, fromInclusive: true)).toList()
          ..sort((a, b) => a.expiryDate!.compareTo(b.expiryDate!));
    return CrmSummary(
      kpis: {
        'total': leads.length,
        'new': count(CrmStatus.newLead),
        'contacted': count(CrmStatus.contacted),
        'quote_sent': count(CrmStatus.quoteSent),
        'renewal_due':
            open.where((l) => inWindow(l, 0, 30, fromInclusive: true)).length,
      },
      alerts: {
        'critical':
            leads.where((l) => inWindow(l, 0, 7, fromInclusive: true)).length,
        'high': leads.where((l) => inWindow(l, 7, 30)).length,
        'medium': leads.where((l) => inWindow(l, 30, 60)).length,
      },
      followUps: followUps.take(5).toList(),
    );
  }

  final Map<String, int> kpis;
  final Map<String, int> alerts;

  /// Not converted, expiring within a week, soonest first (at most five).
  final List<CrmLead> followUps;

  List<Choice> get statusChoices => crmStatusChoices;
  List<Choice> get productChoices => crmProductChoices;

  /// Renewals inside the next week: the "N renewals within 7 days" strip.
  int get dueThisWeek => alerts['critical'] ?? 0;
}

/// Status colours, in the CRM's pipeline order.
Color crmStatusColor(String status) => switch (status) {
  'new' => const Color(0xFF5D5BF6),
  'contacted' => const Color(0xFF0EA5E9),
  'interested' => const Color(0xFFF59E0B),
  'quote_sent' => const Color(0xFF8B5CF6),
  'renewal_due' => const Color(0xFFF97316),
  'converted' => const Color(0xFF16A34A),
  'lost' => const Color(0xFFDC2626),
  _ => const Color(0xFF64748B),
};
