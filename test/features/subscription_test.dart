import 'package:flutter_test/flutter_test.dart';
import 'package:insureflowai/features/subscriptions/domain/entitlements.dart';
import 'package:insureflowai/features/subscriptions/domain/subscription.dart';
import 'package:insureflowai/features/subscriptions/domain/subscription_plan.dart';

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
}
