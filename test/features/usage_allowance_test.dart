import 'package:flutter_test/flutter_test.dart';
import 'package:insureflowai/features/notifications/domain/app_notification.dart';
import 'package:insureflowai/features/subscriptions/domain/subscription.dart';
import 'package:insureflowai/features/subscriptions/domain/usage_allowance.dart';

/// The shape `GET /subscriptions/usage/` sends (backend allowance_json).
Map<String, dynamic> usageJson() => {
  'month': '2026-12',
  'ai_chats': 0,
  'quotes_saved': 0,
  'whatsapp_reminders': 0,
  'allowance': {
    'month': '2026-12',
    'resets_on': '2027-01-01',
    'token_usable_percent': 90,
    'items': {
      'ai_input_tokens': {
        'label': 'LashwanaAI input tokens',
        'used': 450,
        'limit': 1000,
        'allowed': 900,
        'remaining': 450,
        'percent': 50,
        'state': 'ok',
      },
      'ai_output_tokens': {
        'label': 'LashwanaAI output tokens',
        'used': 400,
        'limit': 500,
        'allowed': 450,
        'remaining': 50,
        'percent': 89,
        'state': 'warning',
      },
      'documents': {
        'label': 'LashwanaAI documents',
        'used': 10,
        'limit': 10,
        'allowed': 10,
        'remaining': 0,
        'percent': 100,
        'state': 'exhausted',
      },
      'quotes': {
        'label': 'Quotes',
        'used': 7,
        'limit': null,
        'allowed': null,
        'remaining': null,
        'percent': null,
        'state': 'unlimited',
      },
    },
  },
};

void main() {
  test('usage carries the allowance', () {
    final a = SubscriptionUsage.fromJson(usageJson()).allowance!;
    expect(a.resetsOn, DateTime(2027, 1, 1));
    expect(a.documents!.state, AllowanceState.exhausted);
    expect(a.quotes!.unlimited, isTrue);
    expect(a.quotes!.used, 7);
  });

  test('the fuller token count speaks for LashwanaAI', () {
    final a = SubscriptionUsage.fromJson(usageJson()).allowance!;
    expect(a.tokens!.label, 'LashwanaAI output tokens');
    expect(a.tokens!.state, AllowanceState.warning);
  });

  test('an older server without an allowance still parses', () {
    expect(SubscriptionUsage.fromJson({'month': '2026-12'}).allowance, isNull);
  });

  test('compact counts', () {
    expect(compactCount(950), '950');
    expect(compactCount(1234), '1,234');
    expect(compactCount(15300), '15.3K');
    expect(compactCount(2000000), '2M');
  });

  test('a cancelled paid plan carries its end date', () {
    final s = Subscription.fromJson({
      'plan': 'pro',
      'status': 'cancelled',
      'renews_on': null,
      'ends_on': '2027-01-08T10:00:00+00:00',
    });
    expect(s.status, SubscriptionStatus.cancelled);
    expect(s.renewsOn, isNull);
    expect(s.endsOn!.toUtc(), DateTime.utc(2027, 1, 8, 10));
  });

  test('notification json', () {
    final n = AppNotification.fromJson({
      'id': 3,
      'type': 'usage',
      'title': 'Quotes 80% used',
      'message': 'm',
      'is_read': false,
      'created_at': '2026-12-08T10:00:00+05:30',
    });
    expect((n.id, n.isRead, n.copyWith(isRead: true).isRead), (3, false, true));
  });
}
