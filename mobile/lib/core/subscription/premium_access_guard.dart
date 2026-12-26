import 'package:flutter/material.dart';

import '../config/app_routes.dart';
import '../network/api_exception.dart';
import '../network/api_url.dart';
import '../../features/premium/subscription_repository.dart';
import '../../models/subscription.dart';

/// Callback type used to navigate to the subscription screen.
typedef PushRoute = Future<dynamic> Function(String path, {Object? extra});

/// Centralized Premium access control.
///
/// Determines whether the authenticated user has an active, non-expired
/// Premium subscription and gates access to paid AI features accordingly.
///
/// The guard is intentionally *not* a BLoC: it reuses the existing
/// [SubscriptionRepository] architecture already provided by the application,
/// avoiding duplicate state management.
///
/// Usage:
///   final guard = context.read<PremiumAccessGuard>();
///   await guard.requirePremium(context, onGranted: () { ... start AI ... });
class PremiumAccessGuard {
  PremiumAccessGuard({
    required SubscriptionRepository subscriptionRepository,
    required PushRoute pushToPremium,
  }) : _repo = subscriptionRepository,
       _pushToPremium = pushToPremium;

  final SubscriptionRepository _repo;
  final PushRoute _pushToPremium;

  // Short-lived cache so the GoRouter redirect (which runs on every route
  // change) does not hammer the subscription API on every rebuild.
  SubscriptionStatusResult? _cachedStatus;
  DateTime? _cachedAt;
  static const _cacheDuration = Duration(seconds: 30);

  // Prevents pushing /premium multiple times when a user taps rapidly.
  bool _navigatingToPremium = false;

  /// Returns `true` when the user has an active, non-expired Premium
  /// subscription.
  ///
  /// Set [forceRefresh] to `true` for user-initiated taps (e.g. after
  /// returning from the subscription screen) so the check always hits the
  /// backend. The default (cached) path is used by the router redirect.
  Future<bool> hasActivePremium({bool forceRefresh = false}) async {
    final now = DateTime.now();
    if (!forceRefresh &&
        _cachedStatus != null &&
        _cachedAt != null &&
        now.difference(_cachedAt!) < _cacheDuration) {
      return _cachedStatus!.isPremiumActive;
    }

    try {
      final status = await _repo.status();
      _cachedStatus = status;
      _cachedAt = now;
      return status.isPremiumActive;
    } on ApiException {
      // Network or auth errors: deny access safely, never grant Premium.
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Clears the cached subscription status so the next check fetches fresh
  /// data from the backend. Call this after the user completes a purchase.
  void refresh() {
    _cachedStatus = null;
    _cachedAt = null;
  }

  /// Navigates to `/premium` without a [BuildContext] or snackbar.
  ///
  /// Used by the Dio interceptor when a `PREMIUM_REQUIRED` error is detected
  /// on any protected AI API call. Guards against duplicate navigation with
  /// the same `_navigatingToPremium` flag used by [requirePremium].
  Future<void> navigateToPremium() async {
    if (_navigatingToPremium) return;
    _navigatingToPremium = true;

    await _pushToPremium(AppRoutes.premium);

    _navigatingToPremium = false;
  }

  /// Checks Premium access and either grants it or navigates to `/premium`.
  ///
  /// - If the user has active Premium: calls [onGranted] and returns.
  /// - If Premium is inactive: shows a snackbar and navigates to
  ///   `AppRoutes.premium` (once, to avoid duplicate pushes).
  ///
  /// Returns `true` when access was granted, `false` when the user was
  /// redirected to the subscription screen.
  Future<bool> requirePremium(
    BuildContext context, {
    required VoidCallback onGranted,
    String? message,
  }) async {
    // Force a fresh check on user-initiated taps so a subscription just
    // purchased is recognized immediately.
    final hasPremium = await hasActivePremium(forceRefresh: true);

    if (hasPremium) {
      onGranted.call();
      return true;
    }

    if (_navigatingToPremium) return false;
    _navigatingToPremium = true;

    if (!context.mounted) return false;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message ??
              'A Premium subscription is required to use this AI feature.',
        ),
      ),
    );

    if (!context.mounted) {
      _navigatingToPremium = false;
      return false;
    }

    await _pushToPremium(AppRoutes.premium);

    if (context.mounted) {
      _navigatingToPremium = false;
    }
    return false;
  }

  /// GoRouter-compatible redirect guard for Premium-only AI routes.
  ///
  /// Returns `/premium` when the route is a protected AI route and the user
  /// does not have active Premium. Returns `null` to allow the navigation.
  ///
  /// Uses the cached subscription status so repeated route changes do not
  /// trigger redundant API calls.
  Future<String?> redirectIfPremiumRequired(String location) async {
    final aiRoutes = {
      AppRoutes.aiChat,
      AppRoutes.aiFeedback.replaceFirst(':sessionId', ''),
    };

    final isAiRoute = aiRoutes.any(
      (r) => location == r || location.startsWith(r),
    );

    if (!isAiRoute) return null;

    // Never redirect to /premium when already on /premium or /subscription
    // (the purchase flow), to avoid redirect loops.
    if (location == AppRoutes.premium || location == AppRoutes.subscription) {
      return null;
    }

    final hasPremium = await hasActivePremium();
    if (hasPremium) return null;

    return AppRoutes.premium;
  }
}
