import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/api/api.dart';
import 'package:teilo/core/sync/conflict.dart';
import 'package:teilo/core/sync/outbox.dart';
import 'package:teilo/core/sync/sync_policy.dart';

OutboxEntry entry({
  String scopeKey = 'expense:g1:e1',
  String entityType = 'expense',
  String entityId = 'e1',
  String? groupId = 'g1',
  OutboxOp op = OutboxOp.update,
  String? payload = '{"description":"old"}',
  int? baseVersion = 3,
  String opId = 'op-pending',
  int localSeq = 10,
  int attempts = 0,
  DateTime? nextAttemptAt,
  String? lastError,
  bool inFlight = false,
  OutboxAttempt? attempt,
}) {
  return OutboxEntry(
    scopeKey: scopeKey,
    entityType: entityType,
    entityId: entityId,
    groupId: groupId,
    op: op,
    payload: payload,
    baseVersion: baseVersion,
    opId: opId,
    localSeq: localSeq,
    attempts: attempts,
    nextAttemptAt: nextAttemptAt,
    lastError: lastError,
    inFlight: inFlight,
    attempt: attempt,
  );
}

void main() {
  group('coalesceOutbox', () {
    test('inserts a new create with null baseVersion and fresh key/seq', () {
      final action = coalesceOutbox(
        existing: null,
        incoming: const OutboxMutation(
          scopeKey: 'expense:g1:e1',
          entityType: 'expense',
          entityId: 'e1',
          groupId: 'g1',
          op: OutboxOp.create,
          payload: '{"description":"new"}',
          baseVersion: 9,
        ),
        localSeq: 1,
        freshOpId: 'op-1',
      );

      expect(action.kind, OutboxCoalesceKind.insert);
      final row = action.entry!;
      expect(row.op, OutboxOp.create);
      expect(row.baseVersion, isNull);
      expect(row.opId, 'op-1');
      expect(row.localSeq, 1);
      expect(row.payload, '{"description":"new"}');
      expect(row.attempts, 0);
      expect(row.inFlight, isFalse);
      expect(row.attempt, isNull);
    });

    test('inserts a new update preserving requested baseVersion', () {
      final action = coalesceOutbox(
        existing: null,
        incoming: const OutboxMutation(
          scopeKey: 'profile:u1',
          entityType: 'profile',
          entityId: 'u1',
          op: OutboxOp.update,
          payload: '{"display_name":"Ava"}',
          baseVersion: 3,
        ),
        localSeq: 4,
        freshOpId: 'op-4',
      );

      expect(action.kind, OutboxCoalesceKind.insert);
      expect(action.entry!.baseVersion, 3);
      expect(action.entry!.groupId, isNull);
      expect(action.entry!.opId, 'op-4');
      expect(action.entry!.localSeq, 4);
    });

    test('create followed by edit stays create with null baseVersion', () {
      final existing = entry(
        op: OutboxOp.create,
        payload: '{"description":"first"}',
        baseVersion: null,
        opId: 'op-old',
        localSeq: 1,
      );
      final action = coalesceOutbox(
        existing: existing,
        incoming: const OutboxMutation(
          scopeKey: 'expense:g1:e1',
          entityType: 'expense',
          entityId: 'e1',
          groupId: 'g1',
          op: OutboxOp.update,
          payload: '{"description":"second"}',
          baseVersion: 7,
        ),
        localSeq: 2,
        freshOpId: 'op-new',
      );

      expect(action.kind, OutboxCoalesceKind.update);
      final row = action.entry!;
      expect(row.op, OutboxOp.create);
      expect(row.baseVersion, isNull);
      expect(row.payload, '{"description":"second"}');
      expect(row.opId, 'op-new');
      expect(row.localSeq, 2);
      expect(row.attempt, isNull);
    });

    test('update onto create preserves id and strips base_version', () {
      final existing = entry(
        op: OutboxOp.create,
        payload: jsonEncode(<String, dynamic>{
          'id': 's1',
          'group_id': 'g1',
          'from_user_id': 'u1',
          'to_user_id': 'u2',
          'amount_minor': 1000,
          'settlement_date': '2026-01-01',
          'note': 'old',
        }),
        baseVersion: null,
        opId: 'op-old',
        localSeq: 1,
      );
      final action = coalesceOutbox(
        existing: existing,
        incoming: const OutboxMutation(
          scopeKey: 'settlement:g1:s1',
          entityType: 'settlement',
          entityId: 's1',
          groupId: 'g1',
          op: OutboxOp.update,
          payload:
              '{"group_id":"g1","from_user_id":"u1","to_user_id":"u2",'
              '"amount_minor":2500,"settlement_date":"2026-01-02",'
              '"base_version":1,"note":"new"}',
          baseVersion: 1,
        ),
        localSeq: 2,
        freshOpId: 'op-new',
      );

      expect(action.kind, OutboxCoalesceKind.update);
      final row = action.entry!;
      expect(row.op, OutboxOp.create);
      expect(row.baseVersion, isNull);
      final payload = jsonDecode(row.payload!) as Map<String, dynamic>;
      expect(payload['id'], 's1');
      expect(payload['amount_minor'], 2500);
      expect(payload['settlement_date'], '2026-01-02');
      expect(payload['note'], 'new');
      expect(payload.containsKey('base_version'), isFalse);
    });

    test('update onto create falls back when payload is malformed JSON', () {
      for (final malformed in <({String? create, String? update})>[
        (create: '{not-json', update: '{"description":"second"}'),
        (create: '{"id":"e1"}', update: '{not-json'),
      ]) {
        final existing = entry(
          op: OutboxOp.create,
          payload: malformed.create,
          baseVersion: null,
          opId: 'op-old',
          localSeq: 1,
        );
        final action = coalesceOutbox(
          existing: existing,
          incoming: OutboxMutation(
            scopeKey: 'expense:g1:e1',
            entityType: 'expense',
            entityId: 'e1',
            groupId: 'g1',
            op: OutboxOp.update,
            payload: malformed.update,
            baseVersion: 7,
          ),
          localSeq: 2,
          freshOpId: 'op-new',
        );

        expect(action.kind, OutboxCoalesceKind.update);
        final row = action.entry!;
        expect(row.op, OutboxOp.create);
        expect(row.baseVersion, isNull);
        expect(row.payload, malformed.update);
      }
    });

    test('update onto create falls back when payload is not a JSON object', () {
      for (final nonMap in <({String? create, String? update})>[
        (create: '[]', update: '{"description":"second"}'),
        (create: '{"id":"e1"}', update: '[]'),
      ]) {
        final existing = entry(
          op: OutboxOp.create,
          payload: nonMap.create,
          baseVersion: null,
          opId: 'op-old',
          localSeq: 1,
        );
        final action = coalesceOutbox(
          existing: existing,
          incoming: OutboxMutation(
            scopeKey: 'expense:g1:e1',
            entityType: 'expense',
            entityId: 'e1',
            groupId: 'g1',
            op: OutboxOp.update,
            payload: nonMap.update,
            baseVersion: 7,
          ),
          localSeq: 2,
          freshOpId: 'op-new',
        );

        final row = action.entry!;
        expect(row.op, OutboxOp.create);
        expect(row.baseVersion, isNull);
        expect(row.payload, nonMap.update);
      }
    });

    test('update onto create falls back when either payload is null', () {
      final nullCreate = entry(
        op: OutboxOp.create,
        payload: null,
        baseVersion: null,
        opId: 'op-old',
        localSeq: 1,
      );
      final fromNullCreate = coalesceOutbox(
        existing: nullCreate,
        incoming: const OutboxMutation(
          scopeKey: 'expense:g1:e1',
          entityType: 'expense',
          entityId: 'e1',
          groupId: 'g1',
          op: OutboxOp.update,
          payload: '{"description":"second"}',
          baseVersion: 7,
        ),
        localSeq: 2,
        freshOpId: 'op-new',
      );
      expect(fromNullCreate.entry!.payload, '{"description":"second"}');

      final validCreate = entry(
        op: OutboxOp.create,
        payload: '{"id":"e1"}',
        baseVersion: null,
        opId: 'op-old',
        localSeq: 1,
      );
      final fromNullUpdate = coalesceOutbox(
        existing: validCreate,
        incoming: const OutboxMutation(
          scopeKey: 'expense:g1:e1',
          entityType: 'expense',
          entityId: 'e1',
          groupId: 'g1',
          op: OutboxOp.update,
          baseVersion: 7,
        ),
        localSeq: 2,
        freshOpId: 'op-new',
      );
      expect(fromNullUpdate.entry!.payload, isNull);
    });

    test('acknowledged create keeps server baseVersion on newer edit', () {
      final existing = entry(
        op: OutboxOp.create,
        payload: '{"description":"first"}',
        baseVersion: 4,
        opId: 'op-old',
        localSeq: 2,
      );
      final action = coalesceOutbox(
        existing: existing,
        incoming: const OutboxMutation(
          scopeKey: 'expense:g1:e1',
          entityType: 'expense',
          entityId: 'e1',
          groupId: 'g1',
          op: OutboxOp.update,
          payload: '{"description":"second"}',
          baseVersion: 9,
        ),
        localSeq: 3,
        freshOpId: 'op-new',
      );

      expect(action.entry!.op, OutboxOp.create);
      expect(action.entry!.baseVersion, 4);
    });

    test('edit followed by edit preserves original baseVersion and date', () {
      final nextAttemptAt = DateTime.utc(2026, 6, 1, 12, 5);
      final existing = entry(
        opId: 'op-old',
        localSeq: 5,
        attempts: 2,
        nextAttemptAt: nextAttemptAt,
        lastError: 'api.timeout',
        inFlight: true,
        attempt: const OutboxAttempt(
          localSeq: 4,
          opId: 'op-attempt',
          payload: '{"description":"sent"}',
          op: OutboxOp.update,
          baseVersion: 3,
        ),
      );
      final action = coalesceOutbox(
        existing: existing,
        incoming: const OutboxMutation(
          scopeKey: 'expense:g1:e1',
          entityType: 'expense',
          entityId: 'e1',
          groupId: 'g1',
          op: OutboxOp.update,
          payload: '{"description":"newer"}',
          baseVersion: 8,
        ),
        localSeq: 6,
        freshOpId: 'op-new',
      );

      expect(action.kind, OutboxCoalesceKind.update);
      final row = action.entry!;
      expect(row.op, OutboxOp.update);
      expect(row.baseVersion, 3);
      expect(row.payload, '{"description":"newer"}');
      expect(row.opId, 'op-new');
      expect(row.localSeq, 6);
      expect(row.attempts, 2);
      expect(row.nextAttemptAt, nextAttemptAt);
      expect(row.lastError, 'api.timeout');
      expect(row.inFlight, isTrue);
      expect(row.attempt!.localSeq, 4);
      expect(row.attempt!.opId, 'op-attempt');
      expect(row.attempt!.payload, '{"description":"sent"}');
      expect(row.attempt!.op, OutboxOp.update);
      expect(row.attempt!.baseVersion, 3);
    });

    test('edit followed by delete replaces upsert and clears payload', () {
      final existing = entry(
        payload: '{"body":"old"}',
        baseVersion: 4,
        opId: 'op-old',
        localSeq: 1,
      );
      final action = coalesceOutbox(
        existing: existing,
        incoming: const OutboxMutation(
          scopeKey: 'comment:g1:c1',
          entityType: 'comment',
          entityId: 'c1',
          groupId: 'g1',
          op: OutboxOp.delete,
          baseVersion: 4,
        ),
        localSeq: 2,
        freshOpId: 'op-new',
      );

      expect(action.kind, OutboxCoalesceKind.update);
      final row = action.entry!;
      expect(row.op, OutboxOp.delete);
      expect(row.baseVersion, 4);
      expect(row.payload, isNull);
      expect(row.opId, 'op-new');
      expect(row.localSeq, 2);
    });

    test('delete followed by delete keeps delete and fresh key', () {
      final existing = entry(
        op: OutboxOp.delete,
        payload: null,
        baseVersion: 2,
        opId: 'op-old',
        localSeq: 1,
      );
      final action = coalesceOutbox(
        existing: existing,
        incoming: const OutboxMutation(
          scopeKey: 'expense:g1:e1',
          entityType: 'expense',
          entityId: 'e1',
          groupId: 'g1',
          op: OutboxOp.delete,
          baseVersion: 5,
        ),
        localSeq: 2,
        freshOpId: 'op-new',
      );

      expect(action.entry!.op, OutboxOp.delete);
      expect(action.entry!.baseVersion, 2);
    });

    test('other operation combinations replace pending op fields', () {
      final existing = entry(
        op: OutboxOp.delete,
        payload: null,
        baseVersion: 2,
        opId: 'op-old',
        localSeq: 1,
      );
      final action = coalesceOutbox(
        existing: existing,
        incoming: const OutboxMutation(
          scopeKey: 'expense:g1:e1',
          entityType: 'expense',
          entityId: 'e1',
          groupId: 'g1',
          op: OutboxOp.update,
          payload: '{"description":"back"}',
          baseVersion: 2,
        ),
        localSeq: 2,
        freshOpId: 'op-new',
      );

      expect(action.entry!.op, OutboxOp.update);
      expect(action.entry!.baseVersion, 2);
      expect(action.entry!.payload, '{"description":"back"}');
    });

    test('incoming create replaces existing update op and base fallback', () {
      final existing = entry(baseVersion: null, opId: 'op-old', localSeq: 1);
      final action = coalesceOutbox(
        existing: existing,
        incoming: const OutboxMutation(
          scopeKey: 'expense:g1:e1',
          entityType: 'expense',
          entityId: 'e1',
          groupId: 'g1',
          op: OutboxOp.create,
          payload: '{"description":"reset"}',
          baseVersion: 6,
        ),
        localSeq: 2,
        freshOpId: 'op-new',
      );

      expect(action.entry!.op, OutboxOp.create);
      expect(action.entry!.baseVersion, 6);
    });

    test('create followed by unsent delete removes local entity and row', () {
      final existing = entry(
        op: OutboxOp.create,
        payload: '{"description":"new"}',
        baseVersion: null,
        opId: 'op-old',
        localSeq: 1,
      );
      final action = coalesceOutbox(
        existing: existing,
        incoming: const OutboxMutation(
          scopeKey: 'expense:g1:e1',
          entityType: 'expense',
          entityId: 'e1',
          groupId: 'g1',
          op: OutboxOp.delete,
          baseVersion: 1,
        ),
        localSeq: 2,
        freshOpId: 'op-new',
      );

      expect(action.kind, OutboxCoalesceKind.remove);
      expect(action.entry, isNull);
    });

    test(
      'delete during in-flight create keeps attempt and schedules delete',
      () {
        final existing = entry(
          op: OutboxOp.create,
          payload: '{"description":"new"}',
          baseVersion: null,
          opId: 'op-old',
          localSeq: 2,
          inFlight: true,
          attempt: const OutboxAttempt(
            localSeq: 1,
            opId: 'op-attempt',
            payload: '{"description":"sent"}',
            op: OutboxOp.create,
            baseVersion: null,
          ),
        );
        final action = coalesceOutbox(
          existing: existing,
          incoming: const OutboxMutation(
            scopeKey: 'expense:g1:e1',
            entityType: 'expense',
            entityId: 'e1',
            groupId: 'g1',
            op: OutboxOp.delete,
          ),
          localSeq: 3,
          freshOpId: 'op-new',
        );

        expect(action.kind, OutboxCoalesceKind.update);
        final row = action.entry!;
        expect(row.op, OutboxOp.delete);
        expect(row.baseVersion, isNull);
        expect(row.payload, isNull);
        expect(row.opId, 'op-new');
        expect(row.localSeq, 3);
        expect(row.attempt!.op, OutboxOp.create);
        expect(row.attempt!.opId, 'op-attempt');
        expect(row.inFlight, isTrue);
      },
    );

    test(
      'delete during in-flight update keeps snapshot and pending delete',
      () {
        final existing = entry(
          payload: '{"description":"edited"}',
          opId: 'op-old',
          localSeq: 2,
          attempts: 1,
          inFlight: true,
          attempt: const OutboxAttempt(
            localSeq: 1,
            opId: 'op-attempt',
            payload: '{"description":"sent"}',
            op: OutboxOp.update,
            baseVersion: 3,
          ),
        );
        final action = coalesceOutbox(
          existing: existing,
          incoming: const OutboxMutation(
            scopeKey: 'expense:g1:e1',
            entityType: 'expense',
            entityId: 'e1',
            groupId: 'g1',
            op: OutboxOp.delete,
            baseVersion: 3,
          ),
          localSeq: 3,
          freshOpId: 'op-new',
        );

        expect(action.kind, OutboxCoalesceKind.update);
        final row = action.entry!;
        expect(row.op, OutboxOp.delete);
        expect(row.baseVersion, 3);
        expect(row.payload, isNull);
        expect(row.opId, 'op-new');
        expect(row.localSeq, 3);
        expect(row.attempts, 1);
        expect(row.inFlight, isTrue);
        expect(row.attempt!.localSeq, 1);
        expect(row.attempt!.opId, 'op-attempt');
        expect(row.attempt!.payload, '{"description":"sent"}');
        expect(row.attempt!.op, OutboxOp.update);
        expect(row.attempt!.baseVersion, 3);
      },
    );

    test(
      'create followed by delete after acknowledgement deletes remotely',
      () {
        final existing = entry(
          op: OutboxOp.create,
          payload: '{"description":"new"}',
          baseVersion: 1,
          opId: 'op-old',
          localSeq: 2,
        );
        final action = coalesceOutbox(
          existing: existing,
          incoming: const OutboxMutation(
            scopeKey: 'expense:g1:e1',
            entityType: 'expense',
            entityId: 'e1',
            groupId: 'g1',
            op: OutboxOp.delete,
            baseVersion: 9,
          ),
          localSeq: 3,
          freshOpId: 'op-new',
        );

        expect(action.kind, OutboxCoalesceKind.update);
        expect(action.entry!.op, OutboxOp.delete);
        expect(action.entry!.baseVersion, 1);
      },
    );
  });

  group('onPushSuccess', () {
    test('deletes the outbox row when pending matches the attempt', () {
      final row = entry(
        opId: 'op-1',
        localSeq: 5,
        attempt: const OutboxAttempt(
          localSeq: 5,
          opId: 'op-1',
          payload: '{"description":"old"}',
          op: OutboxOp.update,
          baseVersion: 3,
        ),
      );

      final decision = onPushSuccess(row: row, serverVersion: 4);

      expect(decision.deleteRow, isTrue);
      expect(decision.nextRow, isNull);
    });

    test(
      'retains newer pending edit with returned version and fresh attempt',
      () {
        final row = entry(
          payload: '{"description":"newer"}',
          opId: 'op-new',
          localSeq: 6,
          attempts: 2,
          nextAttemptAt: DateTime.utc(2026, 6, 1, 12, 5),
          lastError: 'api.network',
          inFlight: true,
          attempt: const OutboxAttempt(
            localSeq: 5,
            opId: 'op-old',
            payload: '{"description":"old"}',
            op: OutboxOp.update,
            baseVersion: 3,
          ),
        );

        final decision = onPushSuccess(row: row, serverVersion: 4);

        expect(decision.deleteRow, isFalse);
        final next = decision.nextRow!;
        expect(next.payload, '{"description":"newer"}');
        expect(next.op, OutboxOp.update);
        expect(next.baseVersion, 4);
        expect(next.opId, 'op-new');
        expect(next.localSeq, 6);
        expect(next.attempts, 0);
        expect(next.nextAttemptAt, isNull);
        expect(next.lastError, isNull);
        expect(next.inFlight, isFalse);
        expect(next.attempt, isNull);
      },
    );
  });

  group('onPushFailure', () {
    final now = DateTime.utc(2026, 6, 1, 12);

    test('transient failures retry with backoff and increment attempts', () {
      final failures = <ApiFailure>[
        const NetworkFailure(),
        const TimeoutFailure(),
        const ServerFailure(statusCode: 503),
        const UnknownFailure(),
        const CursorExpiredFailure(),
      ];
      for (final failure in failures) {
        final decision = onPushFailure(
          row: entry(),
          failure: failure,
          now: now,
        );
        expect(decision.disposition, PushFailureDisposition.retry);
        expect(decision.attempts, 1);
        expect(decision.nextAttemptAt, now.add(const Duration(seconds: 2)));
      }
    });

    test('backoff sequence is 2, 5, 15, 30, 60 and caps at 60', () {
      const delays = <int>[2, 5, 15, 30, 60];
      for (var index = 0; index < delays.length; index++) {
        final decision = onPushFailure(
          row: entry(attempts: index),
          failure: const NetworkFailure(),
          now: now,
        );
        expect(decision.attempts, index + 1);
        expect(
          decision.nextAttemptAt,
          now.add(Duration(seconds: delays[index])),
        );
      }
      expect(outboxBackoffForAttempt(1), const Duration(seconds: 2));
      expect(outboxBackoffForAttempt(5), const Duration(seconds: 60));
      expect(outboxBackoffForAttempt(12), const Duration(seconds: 60));
    });

    test('rate limiting honors Retry-After and falls back to backoff', () {
      final withHeader = onPushFailure(
        row: entry(),
        failure: const RateLimitedFailure(retryAfter: Duration(seconds: 30)),
        now: now,
      );
      expect(withHeader.disposition, PushFailureDisposition.rateLimited);
      expect(withHeader.attempts, 1);
      expect(withHeader.nextAttemptAt, now.add(const Duration(seconds: 30)));

      final withoutHeader = onPushFailure(
        row: entry(attempts: 1),
        failure: const RateLimitedFailure(),
        now: now,
      );
      expect(withoutHeader.disposition, PushFailureDisposition.rateLimited);
      expect(withoutHeader.attempts, 2);
      expect(withoutHeader.nextAttemptAt, now.add(const Duration(seconds: 5)));
    });

    test('auth failure requires auth recovery without retry schedule', () {
      final decision = onPushFailure(
        row: entry(attempts: 2),
        failure: const AuthFailure(),
        now: now,
      );
      expect(decision.disposition, PushFailureDisposition.authRequired);
      expect(decision.nextAttemptAt, isNull);
    });

    test('rejection failures are routed to reject without schedule', () {
      final failures = <ApiFailure>[
        const ConflictFailure(
          problem: Problem(
            type: 'about:blank',
            title: 'Conflict',
            status: 409,
            code: 'conflict_version',
          ),
        ),
        const ValidationFailure(
          problem: Problem(
            type: 'about:blank',
            title: 'Validation',
            status: 422,
            code: 'validation_error',
          ),
        ),
        const ForbiddenFailure(),
        const AlreadyExistsFailure(),
        const MemberFailure(),
        const NotFoundFailure(code: 'not_found'),
      ];
      for (final failure in failures) {
        final decision = onPushFailure(
          row: entry(attempts: 1),
          failure: failure,
          now: now,
        );
        expect(decision.disposition, PushFailureDisposition.reject);
        expect(decision.nextAttemptAt, isNull);
        expect(decision.attempts, 0);
      }
    });
  });

  group('onRejection', () {
    test('conflict carries typed metadata and refreshes group snapshot', () {
      const problem = Problem(
        type: 'https://teilo.app/problems/conflict_version',
        title: 'Conflict',
        status: 409,
        code: 'conflict_version',
        actorId: 'actor-2',
        currentVersion: 4,
        currentDeleted: false,
      );
      final decision = onRejection(
        row: entry(),
        failure: const ConflictFailure(
          problem: problem,
          actorId: 'actor-2',
          currentVersion: 4,
          currentDeleted: false,
        ),
      );

      expect(decision.kind, RejectionKind.conflict);
      expect(decision.dropGroupRows, isFalse);
      expect(decision.restore, RestoreTarget.groupSnapshot);
      final notice = decision.notice as ConflictNotice;
      expect(notice.entityType, 'expense');
      expect(notice.actorUserId, 'actor-2');
      expect(notice.currentVersion, 4);
      expect(notice.currentDeleted, isFalse);
      expect(notice.groupId, 'g1');
      expect(notice.entityId, 'e1');
      expect(notice.problemCode, 'conflict_version');
    });

    test('profile conflict and validation restore via getMe', () {
      for (final failure in <ApiFailure>[
        const ConflictFailure(
          problem: Problem(
            type: 'about:blank',
            title: 'Conflict',
            status: 409,
            code: 'conflict_version',
          ),
        ),
        const ValidationFailure(
          problem: Problem(
            type: 'about:blank',
            title: 'Validation',
            status: 422,
            code: 'validation_error',
          ),
        ),
      ]) {
        final decision = onRejection(
          row: entry(
            scopeKey: 'profile:u1',
            entityType: 'profile',
            entityId: 'u1',
            groupId: null,
          ),
          failure: failure,
        );
        expect(decision.restore, RestoreTarget.profile);
      }
    });

    test('group-scoped conflict without groupId restores nothing', () {
      final decision = onRejection(
        row: entry(entityType: 'group', groupId: null, entityId: 'g1'),
        failure: const ConflictFailure(
          problem: Problem(
            type: 'about:blank',
            title: 'Conflict',
            status: 409,
            code: 'conflict_version',
          ),
        ),
      );
      expect(decision.restore, RestoreTarget.none);
    });

    test('validation rejection produces typed notice and snapshot refresh', () {
      final decision = onRejection(
        row: entry(entityType: 'settlement', entityId: 's1'),
        failure: const ValidationFailure(
          problem: Problem(
            type: 'about:blank',
            title: 'Validation',
            status: 422,
            code: 'validation_error',
          ),
        ),
      );

      expect(decision.kind, RejectionKind.validationRejected);
      expect(decision.restore, RestoreTarget.groupSnapshot);
      expect(decision.dropGroupRows, isFalse);
      final notice = decision.notice as ValidationRejectedNotice;
      expect(notice.entityType, 'settlement');
      expect(notice.groupId, 'g1');
      expect(notice.entityId, 's1');
      expect(notice.problemCode, 'validation_error');
    });

    test('forbidden drops row and restores group only when group scoped', () {
      final groupDecision = onRejection(
        row: entry(),
        failure: const ForbiddenFailure(),
      );
      expect(groupDecision.kind, RejectionKind.forbidden);
      expect(groupDecision.restore, RestoreTarget.groupSnapshot);
      expect(groupDecision.dropGroupRows, isFalse);
      expect(groupDecision.notice, isA<ForbiddenNotice>());

      final profileDecision = onRejection(
        row: entry(
          scopeKey: 'profile:u1',
          entityType: 'profile',
          entityId: 'u1',
          groupId: null,
        ),
        failure: const ForbiddenFailure(),
      );
      expect(profileDecision.restore, RestoreTarget.none);

      final unscopedDecision = onRejection(
        row: entry(entityType: 'group', groupId: null),
        failure: const ForbiddenFailure(),
      );
      expect(unscopedDecision.restore, RestoreTarget.none);
    });

    test(
      'already exists emits typed notice and refreshes group when scoped',
      () {
        final decision = onRejection(
          row: entry(entityType: 'comment', entityId: 'c1'),
          failure: const AlreadyExistsFailure(),
        );
        expect(decision.kind, RejectionKind.alreadyExists);
        expect(decision.restore, RestoreTarget.groupSnapshot);
        final notice = decision.notice as AlreadyExistsNotice;
        expect(notice.entityType, 'comment');
        expect(notice.groupId, 'g1');
        expect(notice.entityId, 'c1');

        final unscoped = onRejection(
          row: entry(entityType: 'profile', groupId: null),
          failure: const AlreadyExistsFailure(),
        );
        expect(unscoped.restore, RestoreTarget.none);
      },
    );

    test('membership rejection marks group left and drops all group rows', () {
      final decision = onRejection(
        row: entry(
          scopeKey: 'group_member_mute:g1:u1',
          entityType: 'group_member',
          entityId: 'u1',
        ),
        failure: const MemberFailure(),
      );
      expect(decision.kind, RejectionKind.membership);
      expect(decision.dropGroupRows, isTrue);
      expect(decision.restore, RestoreTarget.markGroupLeft);
      final notice = decision.notice as LeftGroupNotice;
      expect(notice.groupId, 'g1');
      expect(notice.entityType, 'group_member');
      expect(notice.entityId, 'u1');
    });

    test(
      'non-membership NotFoundFailure drops only the row and refreshes group',
      () {
        final decision = onRejection(
          row: entry(
            scopeKey: 'group_member_add:g1:u3',
            entityType: 'group_member',
            entityId: 'u3',
          ),
          failure: const NotFoundFailure(code: 'not_found'),
        );
        expect(decision.kind, RejectionKind.notFound);
        expect(decision.dropGroupRows, isFalse);
        expect(decision.restore, RestoreTarget.groupSnapshot);
        final notice = decision.notice as NotFoundNotice;
        expect(notice.entityType, 'group_member');
        expect(notice.groupId, 'g1');
        expect(notice.entityId, 'u3');
        expect(notice.code, 'not_found');
      },
    );

    test('non-membership NotFoundFailure outside a group restores nothing', () {
      final decision = onRejection(
        row: entry(entityType: 'profile', entityId: 'u1', groupId: null),
        failure: const NotFoundFailure(code: 'not_found'),
      );
      expect(decision.kind, RejectionKind.notFound);
      expect(decision.dropGroupRows, isFalse);
      expect(decision.restore, RestoreTarget.none);
      final notice = decision.notice as NotFoundNotice;
      expect(notice.groupId, isNull);
    });

    test(
      'non-rejection failure passed to onRejection throws ArgumentError',
      () {
        expect(
          () => onRejection(row: entry(), failure: const NetworkFailure()),
          throwsArgumentError,
        );
      },
    );
  });
}
