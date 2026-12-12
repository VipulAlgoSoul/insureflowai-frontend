import 'package:flutter_test/flutter_test.dart';
import 'package:insureflowai/core/config/app_config.dart';
import 'package:insureflowai/features/subscriptions/data/subscription_repository.dart';
import 'package:insureflowai/features/subscriptions/presentation/subscription_controller.dart';
import 'package:insureflowai/features/subscriptions/domain/entitlements.dart';
import 'package:insureflowai/features/subscriptions/domain/subscription.dart';
import 'package:insureflowai/features/subscriptions/domain/subscription_plan.dart';

import '../helpers/fake_api_client.dart';

void main() {
  group('SubscriptionPlan', () {
    test('advanced is labelled "Pro+", matching the Django choices', () {
      // The stored value and the human label differ on purpose server-side;
      // showing `advanced` to a user would be a bug.
      expect(SubscriptionPlan.advanced.apiValue, 'advanced');
      expect(SubscriptionPlan.advanced.label, 'Pro+');
    });

    test('ranks ascend basic < pro < advanced', () {
      expect(SubscriptionPlan.basic.rank, lessThan(SubscriptionPlan.pro.rank));
      expect(
        SubscriptionPlan.pro.rank,
        lessThan(SubscriptionPlan.advanced.rank),
      );
    });

    test('atLeast is inclusive of the same plan', () {
      expect(SubscriptionPlan.pro.atLeast(SubscriptionPlan.pro), isTrue);
      expect(SubscriptionPlan.pro.atLeast(SubscriptionPlan.basic), isTrue);
      expect(SubscriptionPlan.pro.atLeast(SubscriptionPlan.advanced), isFalse);
    });

    test('only basic is unpaid', () {
      expect(SubscriptionPlan.basic.isPaid, isFalse);
      expect(SubscriptionPlan.pro.isPaid, isTrue);
      expect(SubscriptionPlan.advanced.isPaid, isTrue);
    });

    test('the top plan has no further upgrade', () {
      expect(SubscriptionPlan.basic.nextUpgrade, SubscriptionPlan.pro);
      expect(SubscriptionPlan.pro.nextUpgrade, SubscriptionPlan.advanced);
      expect(SubscriptionPlan.advanced.nextUpgrade, isNull);
    });
  });

  group('Entitlements', () {
    test('basic gets core quoting but not the AI/automation surface', () {
      const e = Entitlements(SubscriptionPlan.basic);

      expect(e.allows(Feature.motorQuotes), isTrue);
      expect(e.allows(Feature.healthQuotes), isTrue);
      expect(e.allows(Feature.insureSnapInspections), isTrue);
      expect(e.allows(Feature.aiChat), isFalse);
      expect(e.allows(Feature.ocrScan), isFalse);
      expect(e.allows(Feature.reports), isFalse);
    });

    test('pro unlocks automation but not book-level tooling', () {
      const e = Entitlements(SubscriptionPlan.pro);

      expect(e.allows(Feature.aiChat), isTrue);
      expect(e.allows(Feature.crm), isTrue);
      expect(e.allows(Feature.reports), isFalse);
      expect(e.allows(Feature.bulkRenewals), isFalse);
    });

    test('advanced unlocks everything', () {
      const e = Entitlements(SubscriptionPlan.advanced);
      for (final feature in Feature.values) {
        expect(
          e.allows(feature),
          isTrue,
          reason:
              '${feature.label} should be '
              'available on Pro+',
        );
      }
    });

    test('requiredPlanFor names the upgrade target, null when entitled', () {
      const basic = Entitlements(SubscriptionPlan.basic);

      expect(basic.requiredPlanFor(Feature.aiChat), SubscriptionPlan.pro);
      expect(basic.requiredPlanFor(Feature.reports), SubscriptionPlan.advanced);
      expect(basic.requiredPlanFor(Feature.motorQuotes), isNull);
    });

    test('limits tighten as the plan drops; advanced is unmetered', () {
      expect(
        const Entitlements(SubscriptionPlan.basic).limitFor('ai_chats'),
        20,
      );
      expect(
        const Entitlements(SubscriptionPlan.pro).limitFor('ai_chats'),
        300,
      );
      // null means unmetered, which is distinct from 0 ("not included").
      expect(
        const Entitlements(SubscriptionPlan.advanced).limitFor('ai_chats'),
        isNull,
      );
      expect(
        const Entitlements(
          SubscriptionPlan.basic,
        ).limitFor('whatsapp_reminders'),
        0,
      );
    });

    test('an unknown usage key returns null rather than throwing', () {
      expect(
        const Entitlements(SubscriptionPlan.pro).limitFor('nonexistent'),
        isNull,
      );
    });
  });

  group('Subscription', () {
    test('fromPlan keeps the plan and leaves unknown fields null', () {
      final s = Subscription.fromPlan(SubscriptionPlan.pro);

      expect(s.plan, SubscriptionPlan.pro);
      expect(s.status, SubscriptionStatus.active);
      // Nothing invented while the endpoint does not exist.
      expect(s.renewsOn, isNull);
      expect(s.priceLabel, isNull);
      expect(s.usage, isNull);
      expect(s.daysUntilRenewal, isNull);
    });

    test('fromJson parses the expected future payload', () {
      final s = Subscription.fromJson(const {
        'plan': 'advanced',
        'status': 'trialing',
        'started_on': '2026-10-01',
        'renews_on': '2026-11-01',
        'price_label': '₹1,499 / month',
        'usage': {
          'month': '2026-10',
          'ai_chats': 12,
          'whatsapp_reminders': 4,
          'quotes_saved': 31,
        },
      });

      expect(s.plan, SubscriptionPlan.advanced);
      expect(s.status, SubscriptionStatus.trialing);
      expect(s.isActive, isFalse);
      expect(s.renewsOn, DateTime(2026, 11, 1));
      expect(s.priceLabel, '₹1,499 / month');
      expect(s.usage!.aiChats, 12);
      expect(s.usage!.month, '2026-10');
    });

    test('falls back to subscription_plan, the profile field name', () {
      final s = Subscription.fromJson(const {'subscription_plan': 'pro'});
      expect(s.plan, SubscriptionPlan.pro);
    });

    test('an unparseable date becomes null instead of throwing', () {
      final s = Subscription.fromJson(const {
        'plan': 'pro',
        'renews_on': 'not-a-date',
      });
      expect(s.renewsOn, isNull);
    });
  });

  group('server plans (admin Subscription plans)', () {
    test('a renamed plan, its price, limits and features parse', () {
      final d = PlanDetails.fromJson(
        _serverPlan('pro', 'Gold', ai: true, quotes: null),
      );
      expect(d.plan, SubscriptionPlan.pro);
      expect(d.name, 'Gold');
      expect(d.priceLabel, '₹499 / month');
      expect(d.limits['quotes_saved'], isNull); // unlimited
      expect(d.features['lashwana_ai'], isTrue);
      expect(d.featureLabels['ocr_scan'], 'Document OCR');
    });

    test('current subscription carries the admin name and limits', () async {
      final api = FakeApiClient({
        'GET ${AppConfig.subscriptionCurrent}':
            (_, __) => {
              'subscription': {
                ..._serverPlan('pro', 'Gold', ai: true, quotes: 200),
                'status': 'active',
                'usage': {
                  'month': '2026-12',
                  'ai_chats': 3,
                  'whatsapp_reminders': 0,
                  'quotes_saved': 1,
                },
              },
            },
        'GET ${AppConfig.subscriptionUsage}':
            (_, __) => {
              'usage': {
                'month': '2026-12',
                'ai_chats': 3,
                'whatsapp_reminders': 0,
                'quotes_saved': 1,
              },
            },
        'GET ${AppConfig.subscriptionPlans}':
            (_, __) => {
              'plans': [
                _serverPlan('basic', 'Basic'),
                _serverPlan('pro', 'Gold', ai: true, quotes: 200),
                _serverPlan('advanced', 'Premium', ai: true, quotes: null),
              ],
            },
      });
      final c = SubscriptionController(
        repository: SubscriptionRepository(client: api),
      );
      await c.load(planFromProfile: SubscriptionPlan.pro);
      expect(c.subscription.name, 'Gold');
      expect(c.limitFor('quotes_saved'), 200);
      expect(c.usage!.aiChats, 3);
      expect(c.plans.map((p) => p.name), ['Basic', 'Gold', 'Premium']);
    });
  });
}

// The admin's Subscription plans, as /api/v1/subscriptions/ returns them
// (apps/users/api/views_subscriptions.py).
Map<String, dynamic> _serverPlan(
  String code,
  String name, {
  bool ai = false,
  int? quotes = 10,
}) => {
  'plan': code,
  'name': name,
  'tagline': '',
  'price_label': code == 'pro' ? '₹499 / month' : '',
  'included': ['Everything in Basic'],
  'limits': {'quotes_saved': quotes, 'ai_chats': 0, 'whatsapp_reminders': 5},
  'features': {
    'lashwana_ai': ai,
    'ocr_scan': ai,
    'whatsapp_bot': ai,
    'modern_pdf': ai,
  },
  'feature_labels': {
    'lashwana_ai': 'LashwanaAI assistant',
    'ocr_scan': 'Document OCR',
    'whatsapp_bot': 'WhatsApp quoting bot',
    'modern_pdf': 'Modern quote PDF',
  },
};
