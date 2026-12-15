import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insureflowai/core/config/app_config.dart';
import 'package:insureflowai/core/theme/app_theme.dart';
import 'package:insureflowai/features/auth/data/auth_repository.dart';
import 'package:insureflowai/features/auth/domain/app_user.dart';
import 'package:insureflowai/features/auth/presentation/auth_controller.dart';
import 'package:insureflowai/features/notifications/data/notifications_repository.dart';
import 'package:insureflowai/features/notifications/presentation/notifications_controller.dart';
import 'package:insureflowai/features/notifications/presentation/notifications_screen.dart';
import 'package:insureflowai/features/subscriptions/data/subscription_repository.dart';
import 'package:insureflowai/features/subscriptions/domain/subscription_plan.dart';
import 'package:insureflowai/features/subscriptions/presentation/subscription_controller.dart';
import 'package:insureflowai/features/subscriptions/presentation/subscription_screen.dart';
import 'package:insureflowai/features/subscriptions/presentation/web_plans.dart';
import 'package:provider/provider.dart';

import '../helpers/fake_api_client.dart';

const _agent = AppUser(
  id: 2,
  email: 'agent@example.com',
  firstName: 'Test',
  lastName: 'Agent',
  role: UserRole.agent,
  plan: SubscriptionPlan.basic,
  branchName: 'Test Branch',
  branchEmail: 'branch@example.com',
);

class _Auth implements AuthRepository {
  int profileReads = 0;

  @override
  Future<bool> hasStoredSession() async => true;

  @override
  Future<AppUser> fetchProfile() async {
    profileReads++;
    return _agent;
  }

  @override
  Future<AppUser> updateProfile(Map<String, String> fields) async => _agent;

  @override
  Future<bool> profileRequired() async => false;

  @override
  Future<AppUser> signIn({required String email, required String password}) =>
      throw UnimplementedError();

  @override
  Future<AppUser> signInWithGoogle(String firebaseIdToken) =>
      throw UnimplementedError();

  @override
  Future<void> signOut() async {}
}

Map<String, dynamic> _plan(String code, String name, String price) => {
  'plan': code,
  'name': name,
  'tagline': '',
  'price_label': price,
  'included': ['$name features'],
  'limits': {'quotes_saved': 10, 'ai_chats': 0, 'whatsapp_reminders': 5},
  'features': {'lashwana_ai': code != 'basic'},
  'feature_labels': {'lashwana_ai': 'LashwanaAI assistant'},
};

FakeApiClient _api() => FakeApiClient({
  'GET ${AppConfig.subscriptionCurrent}':
      (_, __) => {
        'subscription': {..._plan('basic', 'Basic', ''), 'status': 'active'},
      },
  'GET ${AppConfig.subscriptionUsage}': (_, __) => {'usage': {}},
  'GET ${AppConfig.subscriptionPlans}':
      (_, __) => {
        'plans': [
          _plan('basic', 'Basic', 'Free'),
          _plan('pro', 'Pro', '₹499 / month'),
          _plan('advanced', 'Pro+', '₹999 / month'),
        ],
      },
  'GET ${AppConfig.notifications}':
      (_, __) => {
        'unread_count': 2,
        'notifications': [
          {
            'id': 1,
            'type': 'usage',
            'title': "You've used up this month's quotes",
            'message': 'Your plan allows 10 quotes a month.',
            'is_read': false,
          },
          {
            'id': 2,
            'type': 'system',
            'title': 'Welcome',
            'message': 'Hello.',
            'is_read': false,
          },
        ],
      },
  'POST ${AppConfig.notificationRead(1)}': (_, __) => {'unread_count': 1},
});

Future<_Auth> _pump(WidgetTester tester, FakeApiClient api, Widget home) async {
  tester.view.physicalSize = const Size(430, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = _Auth();
  final auth = AuthController(repository: repo);
  await auth.restoreSession();
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: auth),
        ChangeNotifierProvider(
          create:
              (_) => SubscriptionController(
                repository: SubscriptionRepository(client: api),
              ),
        ),
        ChangeNotifierProvider(
          create:
              (_) => NotificationsController(
                repository: NotificationsRepository(client: api),
              ),
        ),
      ],
      child: MaterialApp(theme: AppTheme.dark(), home: home),
    ),
  );
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  late List<String> opened;
  setUp(() {
    opened = [];
    WebPlans.open = (url) async {
      opened.add(url);
      return true;
    };
  });

  testWidgets('plans show their details, say payment is only on the website, '
      'and a plan opens the website after asking', (tester) async {
    await _pump(tester, _api(), const SubscriptionScreen());

    expect(find.text('₹499 / month'), findsOneWidget);
    expect(
      find.textContaining('Payment is only on the InsureFlowAI website'),
      findsOneWidget,
    );
    // Pro and Pro+, not Basic (the current, free plan).
    expect(find.text('Choose on website'), findsNWidgets(2));

    await tester.tap(find.text('Choose on website').first);
    await tester.pumpAndSettle();
    expect(find.text('Get Pro'), findsOneWidget);
    expect(
      find.textContaining(
        'Payment can only be made on the InsureFlowAI '
        'website',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('same email or Google account'), findsOneWidget);

    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(opened, isEmpty);

    await tester.tap(find.text('Choose on website').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open website'));
    await tester.pumpAndSettle();
    expect(opened, [AppConfig.webPlansUrl('pro')]);
    expect(
      opened.single,
      'https://insureflowai.com/billing/plans/?plan=pro#plan-pro',
    );
  });

  testWidgets('opening the plans re-reads the profile', (tester) async {
    final repo = await _pump(tester, _api(), const SubscriptionScreen());
    // Once on sign-in, once more as the screen opened.
    expect(repo.profileReads, 2);
  });

  testWidgets('an admin account says why it is always Pro+', (tester) async {
    final api = _api();
    api.routes['GET ${AppConfig.subscriptionCurrent}'] =
        (_, __) => {
          'subscription': {
            ..._plan('advanced', 'Pro+', ''),
            'status': 'active',
            'is_admin_override': true,
          },
        };
    await _pump(tester, api, const SubscriptionScreen());
    expect(find.textContaining('This is an admin account'), findsOneWidget);
  });

  testWidgets('pulling down after paying re-reads the plan', (tester) async {
    final repo = await _pump(tester, _api(), const SubscriptionScreen());
    final before = repo.profileReads;
    // A slow pull, as a finger does; a fast fling only scrolls.
    final g = await tester.startGesture(tester.getCenter(find.text('Plans')));
    for (var i = 0; i < 20; i++) {
      await g.moveBy(const Offset(0, 30));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await tester.pumpAndSettle();
    expect(repo.profileReads, before + 1);
  });

  testWidgets('a limit notification has See plans, which opens the plans', (
    tester,
  ) async {
    final api = _api();
    await _pump(tester, api, const NotificationsScreen());

    // Only the usage notice, not the welcome one.
    expect(find.text('See plans'), findsOneWidget);
    expect(
      find.text('Payment is only on the InsureFlowAI website.'),
      findsOneWidget,
    );

    await tester.tap(find.text('See plans'));
    await tester.pumpAndSettle();
    expect(find.text('Subscription'), findsOneWidget);
    expect(find.text('Choose on website'), findsNWidgets(2));
    expect(api.callsTo('POST', AppConfig.notificationRead(1)), hasLength(1));
  });

  testWidgets('an offer from the server shows on its plan only', (
    tester,
  ) async {
    final api = _api();
    api.routes['GET ${AppConfig.subscriptionPlans}'] =
        (_, __) => {
          'plans': [
            {..._plan('basic', 'Basic', 'Free'), 'offer': null},
            {
              ..._plan('pro', 'Pro', '₹300 / month'),
              'offer': {
                'percent': 50,
                'label': '50% off',
                'price_label': '₹150',
                'terms': 'for the first month, then ₹300 a month',
              },
            },
            _plan('advanced', 'Pro+', '₹600 / month'),
          ],
        };
    await _pump(tester, api, const SubscriptionScreen());

    expect(find.text('50% off'), findsOneWidget);
    expect(
      find.text('₹150 for the first month, then ₹300 a month'),
      findsOneWidget,
    );
    TextDecoration? decoration(String text) =>
        tester.widget<Text>(find.text(text)).style?.decoration;
    expect(decoration('₹300 / month'), TextDecoration.lineThrough);
    expect(decoration('₹600 / month'), isNull);
  });

  testWidgets('an offer notification opens the plans; other billing ones '
      'do not', (tester) async {
    final api = _api();
    api.routes['GET ${AppConfig.notifications}'] =
        (_, __) => {
          'unread_count': 2,
          'notifications': [
            {
              'id': 1,
              'type': 'billing',
              'title': '50% off Pro',
              'message': 'Pro is ₹150 for the first month.',
              'link': '/billing/plans/?plan=pro&offer=1',
              'is_read': false,
            },
            {
              'id': 2,
              'type': 'billing',
              'title': 'Payment received',
              'message': 'Renewed.',
              'link': '/billing/plans/',
              'is_read': false,
            },
          ],
        };
    await _pump(tester, api, const NotificationsScreen());

    expect(find.text('See plans'), findsOneWidget);
    await tester.tap(find.text('See plans'));
    await tester.pumpAndSettle();
    expect(find.text('Choose on website'), findsNWidgets(2));
    expect(api.callsTo('POST', AppConfig.notificationRead(1)), hasLength(1));
  });
}
