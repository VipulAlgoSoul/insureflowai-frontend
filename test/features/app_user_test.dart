import 'package:flutter_test/flutter_test.dart';
import 'package:insureflowai/features/auth/domain/app_user.dart';
import 'package:insureflowai/features/subscriptions/domain/subscription_plan.dart';

void main() {
  group('AppUser.fromJson', () {
    // The exact payload the live backend returned from GET
    // /api/v1/auth/profile/, so a serializer change breaks this test rather
    // than the app.
    final agentPayload = <String, dynamic>{
      'id': 2,
      'email': 'fluttertest@insureflow.local',
      'first_name': 'Flutter',
      'last_name': 'Tester',
      'mobile': null,
      'role': 'agent',
      'subscription_plan': 'basic',
      'branch': null,
      'agent_code': null,
      'is_branch_admin': false,
      'is_active': true,
    };

    test('parses the verified profile payload', () {
      final user = AppUser.fromJson(agentPayload);

      expect(user.id, 2);
      expect(user.email, 'fluttertest@insureflow.local');
      expect(user.fullName, 'Flutter Tester');
      expect(user.greetingName, 'Flutter');
      expect(user.initials, 'FT');
      expect(user.role, UserRole.agent);
      expect(user.plan, SubscriptionPlan.basic);
      expect(user.branch, isNull);
      expect(user.mobile, isNull);
      expect(user.isActive, isTrue);
    });

    test('parses a nested branch', () {
      final user = AppUser.fromJson({
        ...agentPayload,
        'role': 'staff',
        'branch': {
          'id': 7,
          'branch_code': 'BR007',
          'name': 'Kochi Main',
          'location': 'Kochi',
        },
      });

      expect(user.role, UserRole.staff);
      expect(user.branch, isNotNull);
      expect(user.branch!.branchCode, 'BR007');
      expect(user.branch.toString(), 'Kochi Main');
    });

    test('an unknown role degrades to customer, the least privileged', () {
      final user = AppUser.fromJson({...agentPayload, 'role': 'superwizard'});

      expect(user.role, UserRole.customer);
      expect(user.role.canUseCalculators, isFalse);
    });

    test(
      'an unknown plan degrades to basic, never unlocking paid features',
      () {
        final user = AppUser.fromJson({
          ...agentPayload,
          'subscription_plan': 'enterprise_tier_9',
        });

        expect(user.plan, SubscriptionPlan.basic);
        expect(user.plan.isPaid, isFalse);
      },
    );

    test('missing and null fields do not throw', () {
      final user = AppUser.fromJson(const {});

      expect(user.id, 0);
      expect(user.email, '');
      expect(user.role, UserRole.customer);
      expect(user.plan, SubscriptionPlan.basic);
      // fullName falls back to email; with both empty the initial is '?'.
      expect(user.initials, '?');
    });

    test('fullName falls back to email when the name is blank', () {
      final user = AppUser.fromJson({
        ...agentPayload,
        'first_name': '',
        'last_name': '',
      });

      expect(user.fullName, 'fluttertest@insureflow.local');
      expect(user.initials, 'F');
    });
  });

  group('UserRole', () {
    test('only customers are shut out of the calculator nav', () {
      expect(UserRole.admin.canUseCalculators, isTrue);
      expect(UserRole.staff.canUseCalculators, isTrue);
      expect(UserRole.agent.canUseCalculators, isTrue);
      expect(UserRole.customer.canUseCalculators, isFalse);
    });

    test('apiValue round-trips through fromApi', () {
      for (final role in UserRole.values) {
        expect(UserRole.fromApi(role.apiValue), role);
      }
    });
  });

  group('profile first fields', () {
    test('reads branch_name, branch_email and profile_complete', () {
      final user = AppUser.fromJson({
        'id': 5,
        'email': 'a@b.com',
        'role': 'agent',
        'subscription_plan': 'basic',
        'branch_name': 'Kochi Main',
        'branch_email': 'kochi@example.com',
        'profile_complete': true,
      });
      expect(user.branchName, 'Kochi Main');
      expect(user.branchEmail, 'kochi@example.com');
      expect(user.profileComplete, isTrue);
    });

    test('profile_complete false is read as false', () {
      final user = AppUser.fromJson({
        'id': 5,
        'email': 'a@b.com',
        'branch_name': '',
        'branch_email': '',
        'profile_complete': false,
      });
      expect(user.profileComplete, isFalse);
    });

    test('a server without the field does not lock the app', () {
      final user = AppUser.fromJson({'id': 5, 'email': 'a@b.com'});
      expect(user.profileComplete, isTrue);
    });
  });
}
