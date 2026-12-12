import 'package:flutter/foundation.dart';

import '../../../core/network/api_exception.dart';
import '../../home/presentation/dashboard_controller.dart' show LoadState;
import '../data/subscription_repository.dart';
import '../domain/entitlements.dart';
import '../domain/subscription.dart';
import '../domain/subscription_plan.dart';

/// Holds the current subscription and the entitlements derived from it.
///
/// Reads the plan from the signed-in user today; once the subscription
/// endpoints exist, [SubscriptionRepository] starts returning the richer
/// object and this controller needs no change.
class SubscriptionController extends ChangeNotifier {
  SubscriptionController({required SubscriptionRepository repository})
    : _repository = repository;

  final SubscriptionRepository _repository;

  LoadState _state = LoadState.idle;
  Subscription _subscription = Subscription.fromPlan(SubscriptionPlan.basic);
  SubscriptionUsage? _usage;
  List<PlanDetails> _plans = const [];
  String? _errorMessage;

  LoadState get state => _state;
  Subscription get subscription => _subscription;
  SubscriptionUsage? get usage => _usage;

  /// Every plan as the admin set it; empty until loaded or if unavailable.
  List<PlanDetails> get plans => _plans;

  /// A monthly limit for the current plan: the admin's value when the server
  /// sent it (null = unlimited), else the built-in fallback.
  int? limitFor(String usageKey) {
    final limits = _subscription.details?.limits;
    if (limits != null && limits.containsKey(usageKey)) return limits[usageKey];
    return entitlements.limitFor(usageKey);
  }

  String? get errorMessage => _errorMessage;
  bool get isLoading => _state == LoadState.loading;

  SubscriptionPlan get plan => _subscription.plan;

  /// Gating helper. Remember this is advisory - the backend enforces the real
  /// rule; see [Entitlements].
  Entitlements get entitlements => Entitlements(_subscription.plan);

  bool allows(Feature feature) => entitlements.allows(feature);

  /// [planFromProfile] comes from the signed-in [AppUser], which is the
  /// authoritative source today and the fallback once the endpoints land.
  Future<void> load({required SubscriptionPlan planFromProfile}) async {
    if (_state == LoadState.loading) return;

    _state = LoadState.loading;
    _errorMessage = null;
    notifyListeners();

    try {
      _subscription = await _repository.fetchCurrent(
        fallbackPlan: planFromProfile,
      );
      _usage = await _repository.fetchUsage();
      _plans = await _repository.fetchPlans();
      _state = LoadState.ready;
    } on ApiException catch (e) {
      // Keep the profile's plan rather than dropping to basic: a failed
      // network call must not silently revoke a paid user's features.
      _subscription = Subscription.fromPlan(planFromProfile);
      _errorMessage = e.message;
      _state = LoadState.error;
    } finally {
      notifyListeners();
    }
  }

  bool _refreshingUsage = false;

  /// Only the month's usage and allowance: cheap enough to call each time the
  /// profile menu opens. Errors keep the last known figures.
  Future<void> refreshUsage() async {
    if (_refreshingUsage) return;
    _refreshingUsage = true;
    try {
      final usage = await _repository.fetchUsage();
      if (usage != null) {
        _usage = usage;
        notifyListeners();
      }
    } on ApiException {
      // Keep what we had; the menu shows it.
    } finally {
      _refreshingUsage = false;
    }
  }

  void reset() {
    _subscription = Subscription.fromPlan(SubscriptionPlan.basic);
    _usage = null;
    _plans = const [];
    _state = LoadState.idle;
    _errorMessage = null;
    notifyListeners();
  }
}
