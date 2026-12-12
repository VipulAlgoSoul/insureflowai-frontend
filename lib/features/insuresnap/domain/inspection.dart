import 'dart:ui' show Color;

import '../../../core/data/paged.dart';

class InspectionPhoto {
  const InspectionPhoto(this.id, this.angle, this.angleLabel, this.url);

  final int id;
  final String angle;
  final String angleLabel;
  final String url;
}

/// A vehicle inspection request. The list sends the first block of fields;
/// the detail adds the upload link, what blocks each action, and photos.
class Inspection {
  const Inspection({
    required this.id,
    required this.registrationNumber,
    required this.customerName,
    required this.customerMobile,
    required this.customerEmail,
    required this.vehicleTypeLabel,
    required this.status,
    required this.statusLabel,
    required this.createdAt,
    required this.tokenExpires,
    required this.linkExpired,
    required this.photosCleared,
    required this.createdBy,
    required this.photoCount,
    this.reviewerNotes = '',
    this.uploadUrl = '',
    this.sendBlockedReason,
    this.regenerateBlockedReason,
    this.canCancel = false,
    this.photos = const [],
  });

  factory Inspection.fromJson(Map<String, dynamic> j) {
    final live = j['live'] is Map ? j['live'] as Map : const {};
    return Inspection(
      id: asInt(j['id']) ?? 0,
      registrationNumber: asString(j['registration_number']),
      customerName: asString(j['customer_name']),
      customerMobile: asString(j['customer_mobile']),
      customerEmail: asString(j['customer_email']),
      vehicleTypeLabel: asString(j['vehicle_type_label']),
      status: asString(j['status']),
      statusLabel: asString(j['status_label']),
      createdAt: asDate(j['created_at']),
      tokenExpires: asDate(j['token_expires']),
      linkExpired: j['link_expired'] == true,
      photosCleared: j['photos_cleared'] == true,
      createdBy: asString(j['created_by']),
      photoCount: asInt(live['photo_count']) ?? 0,
      reviewerNotes: asString(j['reviewer_notes']),
      uploadUrl: asString(j['upload_url']),
      sendBlockedReason: j['send_blocked_reason'] as String?,
      regenerateBlockedReason: j['regenerate_blocked_reason'] as String?,
      canCancel: j['can_cancel'] == true,
      photos: [
        if (j['photos'] is List)
          for (final p in (j['photos'] as List).whereType<Map>())
            InspectionPhoto(
              asInt(p['id']) ?? 0,
              asString(p['angle']),
              asString(p['angle_label']),
              asString(p['url']),
            ),
      ],
    );
  }

  final int id;
  final String registrationNumber;
  final String customerName;
  final String customerMobile;
  final String customerEmail;
  final String vehicleTypeLabel;
  final String status;
  final String statusLabel;
  final DateTime? createdAt;
  final DateTime? tokenExpires;
  final bool linkExpired;
  final bool photosCleared;
  final String createdBy;
  final int photoCount;
  final String reviewerNotes;
  final String uploadUrl;
  final String? sendBlockedReason;
  final String? regenerateBlockedReason;
  final bool canCancel;
  final List<InspectionPhoto> photos;

  bool get closed => status == 'approved' || status == 'rejected';
}

Color inspectionStatusColor(String status) => switch (status) {
  'requested' => const Color(0xFF64748B),
  'link_sent' => const Color(0xFF3B82F6),
  'in_progress' => const Color(0xFF8B5CF6),
  'submitted' => const Color(0xFFF59E0B),
  'approved' => const Color(0xFF16A34A),
  'rejected' => const Color(0xFFDC2626),
  _ => const Color(0xFF64748B),
};
