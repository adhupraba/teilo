import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/api/api.dart';

import 'test_fixtures.dart';
import 'test_helpers.dart';

({
  DioClient client,
  DioApiClient api,
  ScriptedTokenProvider tokens,
  TestApiAdapter adapter,
  List<int> signOuts,
})
_buildClient({bool refreshResult = false}) {
  final adapter = TestApiAdapter();
  final tokens = ScriptedTokenProvider(
    token: 'access-token-secret',
    refreshResult: refreshResult,
  );
  final signOuts = <int>[];
  final client = DioClient(
    baseUrl: 'https://api.example.com',
    tokenProvider: tokens,
    onSignOut: () async {
      signOuts.add(1);
    },
    adapter: adapter,
    debugLogging: false,
  );
  return (
    client: client,
    api: DioApiClient(client),
    tokens: tokens,
    adapter: adapter,
    signOuts: signOuts,
  );
}

Map<String, dynamic> _problem(
  int status,
  String code, {
  Map<String, dynamic>? extra,
}) {
  return <String, dynamic>{
    'type': 'https://teilo.app/problems/$code',
    'title': 'Error',
    'status': status,
    'code': code,
    'detail': 'Generic safe detail',
    ...?extra,
  };
}

Future<ApiFailure> _captureFailure(Future<Object?> future) async {
  try {
    await future;
  } on ApiFailure catch (failure) {
    return failure;
  }
  fail('Expected an ApiFailure');
}

void main() {
  group('problem mapping by status and code', () {
    final cases =
        <
          ({
            String code,
            int status,
            Matcher matcher,
            void Function(ApiFailure)? check,
          })
        >[
          (
            code: 'validation_error',
            status: 422,
            matcher: isA<ValidationFailure>(),
            check: (failure) => expect(
              (failure as ValidationFailure).problem.errors!.single.field,
              'base_version',
            ),
          ),
          (
            code: 'unauthorized',
            status: 401,
            matcher: isA<AuthFailure>(),
            check: null,
          ),
          (
            code: 'forbidden',
            status: 403,
            matcher: isA<ForbiddenFailure>(),
            check: null,
          ),
          (
            code: 'not_found',
            status: 404,
            matcher: isA<NotFoundFailure>(),
            check: (failure) =>
                expect((failure as NotFoundFailure).code, 'not_found'),
          ),
          (
            code: 'not_member',
            status: 404,
            matcher: isA<MemberFailure>(),
            check: null,
          ),
          (
            code: 'conflict_version',
            status: 409,
            matcher: isA<ConflictFailure>(),
            check: (failure) {
              final conflict = failure as ConflictFailure;
              expect(conflict.problem.code, 'conflict_version');
              expect(conflict.actorId, problemJson['actor_id']);
              expect(conflict.currentVersion, 3);
              expect(conflict.currentDeleted, isFalse);
            },
          ),
          (
            code: 'group_currency_locked',
            status: 409,
            matcher: isA<ConflictFailure>(),
            check: null,
          ),
          (
            code: 'group_not_empty',
            status: 409,
            matcher: isA<ConflictFailure>(),
            check: null,
          ),
          (
            code: 'balance_not_zero',
            status: 409,
            matcher: isA<ConflictFailure>(),
            check: null,
          ),
          (
            code: 'member_limit_reached',
            status: 409,
            matcher: isA<ConflictFailure>(),
            check: null,
          ),
          (
            code: 'already_exists',
            status: 409,
            matcher: isA<AlreadyExistsFailure>(),
            check: null,
          ),
          (
            code: 'allocation_mismatch',
            status: 422,
            matcher: isA<ValidationFailure>(),
            check: null,
          ),
          (
            code: 'invite_expired',
            status: 410,
            matcher: isA<NotFoundFailure>(),
            check: (failure) =>
                expect((failure as NotFoundFailure).code, 'invite_expired'),
          ),
          (
            code: 'invite_exhausted',
            status: 410,
            matcher: isA<NotFoundFailure>(),
            check: null,
          ),
          (
            code: 'idempotency_key_reused',
            status: 422,
            matcher: isA<ValidationFailure>(),
            check: null,
          ),
          (
            code: 'cursor_expired',
            status: 410,
            matcher: isA<CursorExpiredFailure>(),
            check: null,
          ),
          (
            code: 'rate_limited',
            status: 429,
            matcher: isA<RateLimitedFailure>(),
            check: (failure) => expect(
              (failure as RateLimitedFailure).retryAfter,
              const Duration(seconds: 12),
            ),
          ),
          (
            code: 'payload_too_large',
            status: 413,
            matcher: isA<ValidationFailure>(),
            check: null,
          ),
          (
            code: 'internal_error',
            status: 500,
            matcher: isA<ServerFailure>(),
            check: null,
          ),
          (
            code: 'service_unavailable',
            status: 503,
            matcher: isA<ServerFailure>(),
            check: null,
          ),
        ];

    for (final testCase in cases) {
      test('maps ${testCase.status} ${testCase.code}', () async {
        final env = _buildClient();
        final problem = testCase.code == 'conflict_version'
            ? problemJson
            : _problem(
                testCase.status,
                testCase.code,
                extra: testCase.code == 'validation_error'
                    ? {
                        'errors': [
                          {'field': 'base_version', 'message': 'Out of date'},
                        ],
                      }
                    : null,
              );
        env.adapter.enqueueProblem(
          problem,
          headers: testCase.code == 'rate_limited'
              ? {'Retry-After': '12'}
              : null,
        );

        final failure = await _captureFailure(env.api.getMe());

        expect(failure, testCase.matcher);
        testCase.check?.call(failure);
        expect(failure.messageKey, isNotEmpty);
        expect(failure.message, isNotEmpty);
        if (testCase.status != 401) {
          expect(env.tokens.refreshCalls, 0);
          expect(env.signOuts, isEmpty);
        }
      });
    }

    test('400 validation_error maps to ValidationFailure', () async {
      final env = _buildClient();
      env.adapter.enqueueProblem(_problem(400, 'validation_error'));

      final failure = await _captureFailure(env.api.getMe());

      expect(failure, isA<ValidationFailure>());
    });

    test('429 without Retry-After leaves retryAfter null', () async {
      final env = _buildClient();
      env.adapter.enqueueProblem(_problem(429, 'rate_limited'));

      final failure = await _captureFailure(env.api.getMe());

      expect(failure, isA<RateLimitedFailure>());
      expect((failure as RateLimitedFailure).retryAfter, isNull);
    });

    test(
      'conflict metadata contains no PII and ignores unknown fields',
      () async {
        final env = _buildClient();
        env.adapter.enqueueProblem({
          ...problemJson,
          'email': fixtureEmail,
          'description': 'Private dinner description',
          'amount_minor': 987654,
        });

        final failure = await _captureFailure(env.api.getMe());

        expect(failure, isA<ConflictFailure>());
        final conflict = failure as ConflictFailure;
        expect(conflict.actorId, problemJson['actor_id']);
        expect(conflict.currentVersion, 3);
        expect(conflict.currentDeleted, isFalse);
        expect(conflict.message, isNot(contains(fixtureEmail)));
        expect(conflict.message, isNot(contains('Private dinner')));
        expect(conflict.message, isNot(contains('987654')));
        final problemMap = conflict.problem.toJson();
        expect(problemMap.containsKey('email'), isFalse);
        expect(problemMap.containsKey('description'), isFalse);
        expect(problemMap.containsKey('amount_minor'), isFalse);
      },
    );

    test('conflict without optional metadata yields null metadata', () async {
      final env = _buildClient();
      env.adapter.enqueueProblem(_problem(409, 'group_currency_locked'));

      final failure = await _captureFailure(env.api.getMe());

      expect(failure, isA<ConflictFailure>());
      final conflict = failure as ConflictFailure;
      expect(conflict.actorId, isNull);
      expect(conflict.currentVersion, isNull);
      expect(conflict.currentDeleted, isNull);
    });

    test('unknown status maps to UnknownFailure', () async {
      final env = _buildClient();
      env.adapter.enqueueProblem(_problem(418, 'teapot'));

      final failure = await _captureFailure(env.api.getMe());

      expect(failure, isA<UnknownFailure>());
    });

    test('non-JSON problem response falls back by status code', () async {
      final env = _buildClient();
      env.adapter.enqueueText('<html>gateway error</html>', statusCode: 500);

      final failure = await _captureFailure(env.api.getMe());

      expect(failure, isA<ServerFailure>());
    });
  });

  group('transport failures', () {
    test('connection timeout maps to TimeoutFailure', () async {
      final env = _buildClient();
      env.adapter.enqueueThrow(DioExceptionType.connectionTimeout);

      expect(await _captureFailure(env.api.getMe()), isA<TimeoutFailure>());
    });

    test('send timeout maps to TimeoutFailure', () async {
      final env = _buildClient();
      env.adapter.enqueueThrow(DioExceptionType.sendTimeout);

      expect(await _captureFailure(env.api.getMe()), isA<TimeoutFailure>());
    });

    test('receive timeout maps to TimeoutFailure', () async {
      final env = _buildClient();
      env.adapter.enqueueThrow(DioExceptionType.receiveTimeout);

      expect(await _captureFailure(env.api.getMe()), isA<TimeoutFailure>());
    });

    test('connection error maps to NetworkFailure', () async {
      final env = _buildClient();
      env.adapter.enqueueThrow(
        DioExceptionType.connectionError,
        error: const SocketException('offline'),
      );

      expect(await _captureFailure(env.api.getMe()), isA<NetworkFailure>());
    });

    test('unknown transport error maps to UnknownFailure', () async {
      final env = _buildClient();
      env.adapter.enqueueThrow(
        DioExceptionType.unknown,
        error: StateError('unexpected'),
      );

      final failure = await _captureFailure(env.api.getMe());
      expect(failure, isA<UnknownFailure>());
      expect(failure.message, isNot(contains('unexpected')));
    });
  });
}
