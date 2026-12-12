import 'package:flutter_test/flutter_test.dart';
import 'package:insureflowai/features/home/domain/dashboard_stats.dart';

void main() {
  group('DashboardStats.fromJson', () {
    test('parses the live stats payload', () {
      // Exactly what GET /api/v1/dashboard/stats/ returned for a fresh agent.
      final stats = DashboardStats.fromJson(const {
        'my_quotes_count': 0,
        'agent_quotes_count': 0,
        'sent_quotes_count': 0,
        'portfolio_health': 0.0,
      });

      expect(stats.myQuotes, 0);
      expect(stats.portfolioHealth, 0);
      expect(stats.hasAnyActivity, isFalse);
      expect(stats.healthStatusLabel, 'No Data');
    });

    test('parses populated counts', () {
      final stats = DashboardStats.fromJson(const {
        'my_quotes_count': 12,
        'agent_quotes_count': 40,
        'sent_quotes_count': 9,
        'portfolio_health': 75.0,
      });

      expect(stats.myQuotes, 12);
      expect(stats.agentQuotes, 40);
      expect(stats.sentQuotes, 9);
      expect(stats.hasAnyActivity, isTrue);
      expect(stats.healthStatusLabel, 'Healthy');
    });

    test('accepts an int where a float is expected', () {
      // The backend rounds, so 80 can arrive as an int rather than 80.0.
      final stats = DashboardStats.fromJson(const {'portfolio_health': 80});
      expect(stats.portfolioHealth, 80.0);
    });

    test('clamps an out-of-range health value', () {
      expect(
        DashboardStats.fromJson(const {
          'portfolio_health': 140,
        }).portfolioHealth,
        100,
      );
      expect(
        DashboardStats.fromJson(const {'portfolio_health': -5}).portfolioHealth,
        0,
      );
    });

    test('missing keys default to zero instead of throwing', () {
      final stats = DashboardStats.fromJson(const {});

      expect(stats.myQuotes, 0);
      expect(stats.portfolioHealth, 0);
      expect(stats.hasAnyActivity, isFalse);
    });

    test('status bands line up with their thresholds', () {
      String labelFor(num health) =>
          DashboardStats.fromJson({
            'portfolio_health': health,
          }).healthStatusLabel;

      expect(labelFor(0), 'No Data');
      expect(labelFor(1), 'Needs Attention');
      expect(labelFor(49.9), 'Needs Attention');
      expect(labelFor(50), 'Steady');
      expect(labelFor(74.9), 'Steady');
      expect(labelFor(75), 'Healthy');
      expect(labelFor(100), 'Healthy');
    });

    test('the removed renewals count is ignored', () {
      // The server no longer sends pending_tasks_count (renewals are on the
      // phone only); an old server that still does must not count it.
      final stats = DashboardStats.fromJson(const {'pending_tasks_count': 2});
      expect(stats.hasAnyActivity, isFalse);
    });
  });
}
