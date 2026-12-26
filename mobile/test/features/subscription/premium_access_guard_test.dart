import 'package:flutter_test/flutter_test.dart';

import 'package:peerup/core/config/app_routes.dart';
import 'package:peerup/core/network/api_url.dart';
import 'package:peerup/core/subscription/premium_access_guard.dart';
import 'package:peerup/features/premium/subscription_repository.dart';

import '../../support/fakes.dart';

void main() {
  late StubApiClient api;
  late SubscriptionRepository repo;
  late PremiumAccessGuard guard;

  setUp(() {
    api = StubApiClient();
    repo = SubscriptionRepository(api);
    guard = PremiumAccessGuard(
      subscriptionRepository: repo,
      pushToPremium: (String path, {Object? extra}) async {},
    );
  });

  test('hasActivePremium is false for a free user', () async {
    api.onGet = (path, _) async {
      expect(path, APIURL.subscriptionsMe);
      return {
        'plan': 'FREE',
        'status': 'INACTIVE',
        'features': {},
      };
    };

    expect(await guard.hasActivePremium(), isFalse);
  });

  test('hasActivePremium is true for an active Premium user', () async {
    api.onGet = (path, _) async {
      expect(path, APIURL.subscriptionsMe);
      return {
        'plan': 'PREMIUM',
        'status': 'ACTIVE',
        'renewsAt':
            DateTime.now().add(const Duration(days: 30)).toIso8601String(),
        'features': {},
      };
    };

    expect(await guard.hasActivePremium(), isTrue);
  });

  test('hasActivePremium is false for an expired Premium user', () async {
    api.onGet = (path, _) async {
      expect(path, APIURL.subscriptionsMe);
      return {
        'plan': 'PREMIUM',
        'status': 'ACTIVE',
        'renewsAt':
            DateTime.now().subtract(const Duration(days: 1)).toIso8601String(),
        'features': {},
      };
    };

    expect(await guard.hasActivePremium(), isFalse);
  });

  test('network failure does not grant Premium', () async {
    api.onGet = (path, _) async {
      throw Exception('network down');
    };

    expect(await guard.hasActivePremium(), isFalse);
  });

  test('hasActivePremium caches within TTL', () async {
    var calls = 0;
    api.onGet = (path, _) async {
      calls++;
      return {
        'plan': 'PREMIUM',
        'status': 'ACTIVE',
        'renewsAt':
            DateTime.now().add(const Duration(days: 30)).toIso8601String(),
        'features': {},
      };
    };

    expect(await guard.hasActivePremium(), isTrue);
    expect(await guard.hasActivePremium(), isTrue);
    expect(calls, 1); // second call served from cache
  });

  test('redirectIfPremiumRequired returns /premium for free user on AI route',
      () async {
    api.onGet = (path, _) async {
      return {
        'plan': 'FREE',
        'status': 'INACTIVE',
        'features': {},
      };
    };

    final result =
        await guard.redirectIfPremiumRequired(AppRoutes.aiChat);
    expect(result, AppRoutes.premium);
  });

  test('redirectIfPremiumRequired returns null for Premium user on AI route',
      () async {
    api.onGet = (path, _) async {
      return {
        'plan': 'PREMIUM',
        'status': 'ACTIVE',
        'renewsAt':
            DateTime.now().add(const Duration(days: 30)).toIso8601String(),
        'features': {},
      };
    };

    final result =
        await guard.redirectIfPremiumRequired(AppRoutes.aiChat);
    expect(result, isNull);
  });

  test('redirectIfPremiumRequired redirects free user on AI feedback route',
      () async {
    api.onGet = (path, _) async {
      return {
        'plan': 'FREE',
        'status': 'INACTIVE',
        'features': {},
      };
    };

    final result = await guard.redirectIfPremiumRequired(
        '/ai/feedback/session-123');
    expect(result, AppRoutes.premium);
  });

  test('redirectIfPremiumRequired does not redirect free user on call route',
      () async {
    api.onGet = (path, _) async {
      return {
        'plan': 'FREE',
        'status': 'INACTIVE',
        'features': {},
      };
    };

    // Ordinary voice calling must remain unrestricted.
    final result = await guard.redirectIfPremiumRequired(AppRoutes.call);
    expect(result, isNull);
  });

  test('redirectIfPremiumRequired does not redirect /premium itself',
      () async {
    api.onGet = (path, _) async {
      return {
        'plan': 'FREE',
        'status': 'INACTIVE',
        'features': {},
      };
    };

    // Avoid redirect loops on the subscription screen itself.
    final result = await guard.redirectIfPremiumRequired(AppRoutes.premium);
    expect(result, isNull);
  });

  test('redirectIfPremiumRequired does not redirect /subscription itself',
      () async {
    api.onGet = (path, _) async {
      return {
        'plan': 'FREE',
        'status': 'INACTIVE',
        'features': {},
      };
    };

    final result = await guard.redirectIfPremiumRequired(
        AppRoutes.subscription);
    expect(result, isNull);
  });

  test('navigateToPremium deduplicates concurrent calls', () async {
    var pushCount = 0;
    guard = PremiumAccessGuard(
      subscriptionRepository: repo,
      pushToPremium: (path, {extra}) async {
        pushCount++;
      },
    );

    // Fire three concurrent navigations; only the first should push.
    await Future.wait([
      guard.navigateToPremium(),
      guard.navigateToPremium(),
      guard.navigateToPremium(),
    ]);

    expect(pushCount, 1);
  });

  test('navigateToPremium allows navigation after previous completes',
      () async {
    var pushCount = 0;
    guard = PremiumAccessGuard(
      subscriptionRepository: repo,
      pushToPremium: (path, {extra}) async {
        pushCount++;
      },
    );

    await guard.navigateToPremium();
    expect(pushCount, 1);

    // After the first navigation completes, _navigatingToPremium is reset.
    await guard.navigateToPremium();
    expect(pushCount, 2);
  });
}
