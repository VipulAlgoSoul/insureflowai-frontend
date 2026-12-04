import 'dart:ui' show Color;

import '../../../core/data/paged.dart';

/// A policy on the agent's renewal register.
class RenewalRow {
  const RenewalRow({
    required this.id,
    required this.clientName,
    required this.policyNumber,
    required this.expiryDate,
    required this.contactNumber,
    required this.productName,
    required this.registrationNo,
    required this.sumInsuredDisplay,
    required this.netPremiumDisplay,
    required this.status,
    required this.statusLabel,
    required this.urgency,
    required this.daysToExpiry,
    required this.whatsappLink,
    required this.callLink,
    required this.notes,
  });

  factory RenewalRow.fromJson(Map<String, dynamic> j) => RenewalRow(
    id: asInt(j['id']) ?? 0,
    clientName: asString(
      (j['client_name_display'] ?? '') == ''
          ? j['client_name']
          : j['client_name_display'],
    ),
    policyNumber: asString(j['policy_number']),
    expiryDate: asDate(j['expiry_date']),
    contactNumber: asString(j['contact_number']),
    productName: asString(j['product_name']),
    registrationNo: asString(j['registration_no']),
    sumInsuredDisplay: asString(j['sum_insured_display']),
    netPremiumDisplay: asString(j['net_premium_display']),
    status: asString(j['status']),
    statusLabel: asString(j['status_label']),
    urgency: asString(j['urgency']),
    daysToExpiry: asInt(j['days_to_expiry']),
    whatsappLink: asString(j['whatsapp_link']),
    callLink: asString(j['call_link']),
    notes: asString(j['notes']),
  );

  final int id;
  final String clientName;
  final String policyNumber;
  final DateTime? expiryDate;
  final String contactNumber;
  final String productName;
  final String registrationNo;
  final String sumInsuredDisplay;
  final String netPremiumDisplay;
  final String status;
  final String statusLabel;

  /// `expired`, `critical` (7 days or less), `nearing` (30), `upcoming` (60)
  /// or `safe`, as the web page colours the row.
  final String urgency;
  final int? daysToExpiry;
  final String whatsappLink;
  final String callLink;
  final String notes;

  String get countdown {
    final d = daysToExpiry;
    if (d == null) return '';
    if (d < 0) return 'Expired ${-d} days ago';
    if (d == 0) return 'Expires today';
    return '$d days left';
  }

  RenewalRow withStatus(String s, String label) => RenewalRow(
    id: id,
    clientName: clientName,
    policyNumber: policyNumber,
    expiryDate: expiryDate,
    contactNumber: contactNumber,
    productName: productName,
    registrationNo: registrationNo,
    sumInsuredDisplay: sumInsuredDisplay,
    netPremiumDisplay: netPremiumDisplay,
    status: s,
    statusLabel: label,
    urgency: urgency,
    daysToExpiry: daysToExpiry,
    whatsappLink: whatsappLink,
    callLink: callLink,
    notes: notes,
  );
}

Color urgencyColor(String urgency) => switch (urgency) {
  'critical' || 'expired' => const Color(0xFFDC2626),
  'nearing' => const Color(0xFFF97316),
  'upcoming' => const Color(0xFFF59E0B),
  _ => const Color(0xFF64748B),
};

/// Stored values: `pending` shows as Draft and `renewed` as Active.
Color renewalStatusColor(String status) => switch (status) {
  'pending' => const Color(0xFFF59E0B),
  'contacted' => const Color(0xFF3B82F6),
  'approved' => const Color(0xFF7C3AED),
  'renewed' => const Color(0xFF16A34A),
  'lost' => const Color(0xFFDC2626),
  _ => const Color(0xFF64748B),
};
