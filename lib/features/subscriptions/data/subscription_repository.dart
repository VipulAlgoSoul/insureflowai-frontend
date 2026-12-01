import 'package:flutter/foundation.dart';

import '../../../core/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../domain/subscription.dart';
import '../domain/subscription_plan.dart';

/// Reads the signed-in user's subscription.
///
/// This is the seam for tomorrow's work. Right now the backend has no
/// subscription endpoints - the plan lives on the user row as
/// `subscription_plan` - so [fetchCurrent] takes the plan it is handed from
/// the already-loaded profile and wraps it.
///
/// When `/subscriptions/current/` ships, flip [useRemoteEndpoints] to true.
/// The remote path is written and compiled; it is gated rather than deleted so
/// the switch is one boolean and a contract check, not a rewrite. Everything
/// above this class already consumes [Subscription], so nothing else changes.
class SubscriptionRepository {
  SubscriptionRepository({required ApiClient client}) : _client = client;

  final ApiClient _client;

  /// Set true once the endpoints in [AppConfig] exist and their response
  /// shape has been checked against [Subscription.fromJson].
  static const bool useRemoteEndpoints = false;

  /// [fallbackPlan] is the plan from `GET /auth/profile/`, which is
  /// authoritative today and a sane default even once the richer endpoint
  /// exists - a failed subscription call should not downgrade the UI below
  /// what the profile already proved.
  Future<Subscription> fetchCurrent({
    required SubscriptionPlan fallbackPlan,
  }) async {
    if (!useRemoteEndpoints) {
      return Subscription.fromPlan(fallbackPlan);
    }

    try {
      final response = await _client.get(AppConfig.subscriptionCurrent);
      // Tolerate both a bare object and a {status, data} envelope - the other
      // endpoints in this API use the latter.
      final payload = response['data'] ?? response['subscription'] ?? response;
      if (payload is Map) {
        return Subscription.fromJson(Map<String, dynamic>.from(payload));
      }
      return Subscription.fromPlan(fallbackPlan);
    } on ApiException catch (e) {
      // 404 means the endpoint is not deployed yet; fall back quietly rather
      // than showing the user an error for a feature mid-rollout.
      if (e.statusCode == 404) {
        debugPrint(
          'Subscription endpoint not available yet; '
          'falling back to the profile plan.',
        );
        return Subscription.fromPlan(fallbackPlan);
      }
      rethrow;
    }
  }

  /// `GET /subscriptions/usage/` - the month's counters.
  ///
  /// Returns null while the endpoint is unavailable. The backend model
  /// (`SubscriptionUsage`) already exists, so this is only waiting on a view.
  Future<SubscriptionUsage?> fetchUsage() async {
    if (!useRemoteEndpoints) return null;
    try {
      final response = await _client.get(AppConfig.subscriptionUsage);
      final payload = response['data'] ?? response['usage'] ?? response;
      if (payload is Map) {
        return SubscriptionUsage.fromJson(Map<String, dynamic>.from(payload));
      }
      return null;
    } on ApiException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }
  }

  /// `GET /subscriptions/plans/` - the sellable plans and their pricing.
  ///
  /// Until it exists, the three plans the Django model defines are returned
  /// with no pricing attached. Prices are deliberately not hardcoded here:
  /// a wrong price shown to a user is worse than no price.
  Future<List<SubscriptionPlan>> fetchAvailablePlans() async {
    if (!useRemoteEndpoints) return SubscriptionPlan.values;
    try {
      final response = await _client.get(AppConfig.subscriptionPlans);
      final payload = response['data'] ?? response['plans'];
      if (payload is List) {
        return payload
            .map(
              (raw) => SubscriptionPlan.fromApi(
                raw is Map ? raw['plan'] as String? : raw as String?,
              ),
            )
            .toList();
      }
      return SubscriptionPlan.values;
    } on ApiException catch (e) {
      if (e.statusCode == 404) return SubscriptionPlan.values;
      rethrow;
    }
  }
}
