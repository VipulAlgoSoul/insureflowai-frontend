import '../../../core/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../domain/app_notification.dart';

/// The signed-in user's notifications (`/notifications/`).
class NotificationsRepository {
  NotificationsRepository({required ApiClient client}) : _client = client;

  final ApiClient _client;

  /// (unread count, newest first - at most 50).
  Future<(int, List<AppNotification>)> fetch({bool unreadOnly = false}) async {
    final response = await _client.get(
      AppConfig.notifications,
      query: unreadOnly ? {'unread': '1'} : null,
    );
    final raw = response['notifications'];
    return (
      (response['unread_count'] as num?)?.toInt() ?? 0,
      [
        if (raw is List)
          for (final n in raw)
            if (n is Map)
              AppNotification.fromJson(Map<String, dynamic>.from(n)),
      ],
    );
  }

  /// Returns the new unread count.
  Future<int> markRead(int id) async {
    final response = await _client.post(AppConfig.notificationRead(id));
    return (response['unread_count'] as num?)?.toInt() ?? 0;
  }

  Future<void> markAllRead() => _client.post(AppConfig.notificationsReadAll);
}
