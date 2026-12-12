import 'dart:ui' show Color;

import '../../../core/data/paged.dart';

/// A CRM contact, as `api/v1/crm/leads/` returns it.
class CrmLead {
  const CrmLead({
    required this.id,
    required this.clientName,
    required this.phone,
    required this.email,
    required this.address,
    required this.productType,
    required this.productLabel,
    required this.policyRef,
    required this.vehicleReg,
    required this.premium,
    required this.expiryDate,
    required this.status,
    required this.statusLabel,
    required this.notes,
    required this.initials,
    required this.daysToExpiry,
    required this.urgency,
    required this.whatsappLink,
    required this.callLink,
    required this.createdAt,
    required this.updatedAt,
    this.activities = const [],
  });

  factory CrmLead.fromJson(Map<String, dynamic> j) => CrmLead(
    id: asInt(j['id']) ?? 0,
    clientName: asString(j['client_name']),
    phone: asString(j['phone']),
    email: asString(j['email']),
    address: asString(j['address']),
    productType: asString(j['product_type']),
    productLabel: asString(j['product_label']),
    policyRef: asString(j['policy_ref']),
    vehicleReg: asString(j['vehicle_reg']),
    premium: asDouble(j['premium']),
    expiryDate: asDate(j['expiry_date']),
    status: asString(j['status']),
    statusLabel: asString(j['status_label']),
    notes: asString(j['notes']),
    initials: asString(j['initials']),
    daysToExpiry: asInt(j['days_to_expiry']),
    urgency: asString(j['expiry_urgency']),
    whatsappLink: asString(j['whatsapp_link']),
    callLink: asString(j['call_link']),
    createdAt: asDate(j['created_at']),
    updatedAt: asDate(j['updated_at']),
    activities: [
      if (j['activities'] is List)
        for (final a in (j['activities'] as List).whereType<Map>())
          CrmActivity.fromJson(Map<String, dynamic>.from(a)),
    ],
  );

  final int id;
  final String clientName;
  final String phone;
  final String email;
  final String address;
  final String productType;
  final String productLabel;
  final String policyRef;
  final String vehicleReg;
  final double? premium;
  final DateTime? expiryDate;
  final String status;
  final String statusLabel;
  final String notes;
  final String initials;
  final int? daysToExpiry;
  final String urgency;
  final String whatsappLink;
  final String callLink;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final List<CrmActivity> activities;

  /// The web card's expiry caption.
  String get expiryCaption {
    final d = daysToExpiry;
    if (expiryDate == null || d == null) return 'No expiry date';
    if (d < 0) return 'Expired';
    if (d == 0) return 'Expires today';
    return '$d days left';
  }

  bool get expiryNeedsAttention => (daysToExpiry ?? 99) <= 7;
}

class CrmActivity {
  const CrmActivity(this.type, this.description, this.createdAt);

  factory CrmActivity.fromJson(Map<String, dynamic> j) => CrmActivity(
    asString(j['activity_type']),
    asString(j['description']),
    asDate(j['created_at']),
  );

  final String type;
  final String description;
  final DateTime? createdAt;
}

/// The figures across the top of the CRM page.
class CrmSummary {
  const CrmSummary({
    this.kpis = const {},
    this.alerts = const {},
    this.pipeline = const [],
    this.followUps = const [],
    this.statusChoices = const [],
    this.productChoices = const [],
  });

  factory CrmSummary.fromJson(Map<String, dynamic> j) => CrmSummary(
    kpis: asCounts(j['kpis']),
    alerts: asCounts(j['alerts']),
    pipeline: [
      if (j['pipeline'] is List)
        for (final p in (j['pipeline'] as List).whereType<Map>())
          (
            label: asString(p['label']),
            count: asInt(p['count']) ?? 0,
            pct: asDouble(p['pct']) ?? 0,
            color: asString(p['color']),
          ),
    ],
    followUps: [
      if (j['follow_ups'] is List)
        for (final f in (j['follow_ups'] as List).whereType<Map>())
          CrmLead.fromJson(Map<String, dynamic>.from(f)),
    ],
    statusChoices: Choice.listFrom(j['status_choices']),
    productChoices: Choice.listFrom(j['product_choices']),
  );

  final Map<String, int> kpis;
  final Map<String, int> alerts;
  final List<({String label, int count, double pct, String color})> pipeline;
  final List<CrmLead> followUps;
  final List<Choice> statusChoices;
  final List<Choice> productChoices;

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
