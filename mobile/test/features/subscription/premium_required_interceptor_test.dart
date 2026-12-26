import 'package:flutter_test/flutter_test.dart';

import 'package:peerup/core/network/api_exception.dart';
import 'package:peerup/core/network/api_url.dart';
import 'package:peerup/features/ai/bloc/ai_session_cubit.dart';
import 'package:peerup/features/ai/ai_repository.dart';

import '../../support/fakes.dart';

void main() {
  late StubApiClient api;
  late AIRepository repo;
  late AISessionCubit cubit;

  setUp(() {
    api = StubApiClient();
    repo = AIRepository(api);
    cubit = AISessionCubit(repo: repo);
  });

  tearDown(() async {
    await cubit.close();
  });

  test('ApiException.isPremiumRequired is true for PREMIUM_REQUIRED code',
      () async {
    final exception = ApiException(
      'PREMIUM_REQUIRED',
      'An active Premium subscription is required.',
      statusCode: 403,
    );
    expect(exception.isPremiumRequired, isTrue);
  });

  test('ApiException.isPremiumRequired is false for other 403 errors',
      () async {
    final exception = ApiException(
      'FORBIDDEN',
      'Access denied.',
      statusCode: 403,
    );
    expect(exception.isPremiumRequired, isFalse);
  });

  test('ApiException.isPremiumRequired is false for 401 errors',
      () async {
    final exception = ApiException(
      'UNAUTHORIZED',
      'Token expired.',
      statusCode: 401,
    );
    expect(exception.isPremiumRequired, isFalse);
  });

  test('ApiException.isPremiumRequired is false for non-403 errors',
      () async {
    final exception = ApiException(
      'NOT_FOUND',
      'Not found.',
      statusCode: 404,
    );
    expect(exception.isPremiumRequired, isFalse);
  });

  test('AISessionCubit.start does not emit error on PREMIUM_REQUIRED',
      () async {
    api.onPost = (path, _) async {
      expect(path, APIURL.aiSessions);
      throw ApiException(
        'PREMIUM_REQUIRED',
        'An active Premium subscription is required.',
        statusCode: 403,
      );
    };

    await cubit.start(characterId: 'char-1');

    // No error state should be emitted; the interceptor navigates to /premium.
    expect(cubit.state.error, isNull);
    expect(cubit.state.sessionId, isNull);
  });

  test('AISessionCubit.start emits error for non-PREMIUM_REQUIRED API errors',
      () async {
    api.onPost = (path, _) async {
      throw ApiException(
        'SERVER_ERROR',
        'Internal server error.',
        statusCode: 500,
      );
    };

    await cubit.start(characterId: 'char-1');

    expect(cubit.state.error, 'Internal server error.');
    expect(cubit.state.sessionId, isNull);
  });

  test('AISessionCubit.send does not emit error on PREMIUM_REQUIRED',
      () async {
    // First, start a session successfully.
    api.onPost = (path, data) async {
      if (path == APIURL.aiSessions) {
        return {
          'session': {
            'id': 'session-1',
            'characterId': 'char-1',
            'status': 'ACTIVE',
            'transcript': [],
            'wordCount': 0,
          },
          'resumed': false,
        };
      }
      if (path == APIURL.aiSessionMessage('session-1')) {
        throw ApiException(
          'PREMIUM_REQUIRED',
          'Premium required.',
          statusCode: 403,
        );
      }
      throw StateError('Unexpected path: $path');
    };

    await cubit.start(characterId: 'char-1');
    await cubit.send('Hello');

    // No error state should be emitted.
    expect(cubit.state.error, isNull);
    expect(cubit.state.sessionId, 'session-1');
  });

  test('AISessionCubit.start emits error for network failures',
      () async {
    api.onPost = (path, _) async {
      throw Exception('Network error');
    };

    await cubit.start(characterId: 'char-1');

    expect(cubit.state.error, contains('Network error'));
    expect(cubit.state.sessionId, isNull);
  });
}
