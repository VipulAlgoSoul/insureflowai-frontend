/// One row of `GET /notifications/` (backend `apps/notifications`).
class AppNotification {
  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.message,
    required this.isRead,
    this.link = '',
    this.createdAt,
  });

  factory AppNotification.fromJson(Map<String, dynamic> json) =>
      AppNotification(
        id: (json['id'] as num?)?.toInt() ?? 0,
        type: json['type'] as String? ?? '',
        title: json['title'] as String? ?? '',
        message: json['message'] as String? ?? '',
        isRead: json['is_read'] == true,
        link: json['link'] as String? ?? '',
        createdAt: DateTime.tryParse(json['created_at'] as String? ?? ''),
      );

  final int id;

  /// `usage` (plan allowance warnings), `system`, ... (`renewal_due` is
  /// no longer sent: renewals are on the phone only).
  final String type;
  final String title;
  final String message;
  final bool isRead;

  /// A website path. Never opened by the app; it only tells an offer apart.
  final String link;
  final DateTime? createdAt;

  /// A discount on a higher plan (backend `users/services/offers.py`).
  bool get isOffer => type == 'billing' && link.contains('offer=1');

  AppNotification copyWith({bool? isRead}) => AppNotification(
    id: id,
    type: type,
    title: title,
    message: message,
    isRead: isRead ?? this.isRead,
    link: link,
    createdAt: createdAt,
  );
}
