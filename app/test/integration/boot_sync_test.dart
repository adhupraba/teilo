import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/api/api.dart' as api;
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/auth/auth_gateway.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/sync/notice_controller.dart';
import 'package:teilo/core/sync/outbox.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/sync/sync_state.dart';

import '../core/sync/sync_test_helpers.dart';
import '../support/fake_backend.dart';
import '../support/scripted_api_server.dart';

const AuthSession _session = AuthSession(
  userId: 'user-1',
  accessToken: 'access-token-1',
  refreshToken: 'refresh-token-1',
  email: 'demo@example.com',
);

api.BootstrapResponse _emptyBootstrap({int cursor = 10}) {
  return testBootstrapResponse(
    cursor: cursor,
    me: testProfile(id: 'user-1'),
  );
}

api.GroupWithMemberships _groupWithMembership({
  String id = 'g1',
  String name = 'Trip',
  int version = 1,
}) {
  return testGroupWithMemberships(
    group: testGroupDto(
      id: id,
      name: name,
      createdBy: 'user-1',
      version: version,
    ),
    memberships: <api.GroupMember>[
      testMemberDto(groupId: id, userId: 'user-1', version: version),
    ],
  );
}

Future<void> _waitForSseConnected(FakeBackend backend) async {
  await backend.server.waitForSseClients();
  await waitFor(
    () => backend.clock.timers.activeTimerCount == 0,
    description: 'SSE connected cancels fallback polling timer',
  );
}

void main() {
  group('boot and sync integration', () {
    test('boot signed out, sign in, bootstrap, create group pushes and clears '
        'outbox', () async {
      await runWithFakeBackend((backend) async {
        final server = backend.server
          ..onRequest(
            'GET',
            '/v1/sync/bootstrap',
            (_) => ScriptedHttpResponse.json(_emptyBootstrap().toJson()),
          )
          ..onRequest(
            'GET',
            '/v1/sync',
            (_) => ScriptedHttpResponse.json(
              const api.SyncPullResponse(
                cursor: 10,
                hasMore: false,
                changes: <api.SyncChange>[],
              ).toJson(),
            ),
          );

        final groupRequestSeen = Completer<void>();
        final releaseGroupResponse = Completer<void>();
        addTearDown(() {
          if (!releaseGroupResponse.isCompleted) {
            releaseGroupResponse.complete();
          }
        });
        server.onRequest('POST', '/v1/groups', (request) async {
          if (!groupRequestSeen.isCompleted) {
            groupRequestSeen.complete();
          }
          await releaseGroupResponse.future;
          final body = request.decodedBody! as Map<String, dynamic>;
          final group = testGroupDto(
            id: body['id'] as String,
            name: body['name'] as String,
            currency: body['currency'] as String,
            icon: body['icon'] as String,
            color: body['color'] as int,
            simplifyDebts: body['simplify_debts'] as bool,
            createdBy: 'user-1',
          );
          return ScriptedHttpResponse.json(group.toJson(), statusCode: 201);
        });

        await backend.boot();
        expect(backend.bootState, const BootState.readySignedOut());
        expect(backend.authState, const AuthState.signedOut());
        expect(server.recordedRequests.map((request) => request.path), <String>[
          '/v1/config',
        ]);

        await backend.signIn();
        await waitFor(
          () => backend.bootState is BootReadyAuthenticated,
          description: 'interactive sign-in completes bootstrap',
        );
        expect(backend.authState, const AuthState.signedIn('user-1'));
        expect(backend.syncState.bootstrapped, isTrue);
        expect(
          await backend.db.localMetaDao.get(LocalMetaKeys.bootstrapDone),
          'true',
        );
        expect(await backend.db.localMetaDao.get(LocalMetaKeys.cursor), '10');

        final bootstrapRequest = server.recordedRequests
            .where(
              (request) =>
                  request.method == 'GET' &&
                  request.path == '/v1/sync/bootstrap',
            )
            .single;
        expect(bootstrapRequest.query, isEmpty);
        expect(bootstrapRequest.authorization, 'Bearer access-token-1');

        await _waitForSseConnected(backend);
        backend.keepAlive(mutationWriterProvider);
        final writer = backend.container.read(mutationWriterProvider);
        await writer.createGroup(
          const api.CreateGroupRequest(
            id: 'g1',
            name: 'Trip',
            currency: 'EUR',
            icon: 'plane',
            color: 2,
            simplifyDebts: true,
          ),
        );

        await groupRequestSeen.future.timeout(const Duration(seconds: 5));
        final pending = await backend.db.outboxDao.get('group:g1');
        expect(pending, isNotNull);
        expect(pending!.inFlight, isTrue);

        final groupRequests = server.recordedRequests
            .where(
              (request) =>
                  request.method == 'POST' && request.path == '/v1/groups',
            )
            .toList();
        expect(groupRequests, hasLength(1));
        final recorded = groupRequests.single;
        expect(recorded.query, isEmpty);
        expect(recorded.authorization, 'Bearer access-token-1');
        expect(recorded.contentType, contains('application/json'));
        expect(recorded.idempotencyKey, pending.opId);
        expect(recorded.decodedBody, <String, dynamic>{
          'id': 'g1',
          'name': 'Trip',
          'currency': 'EUR',
          'icon': 'plane',
          'color': 2,
          'simplify_debts': true,
        });

        releaseGroupResponse.complete();
        await waitFor(() async {
          final rows = await backend.db.outboxDao.getAll();
          final group = await backend.db.groupsDao.getGroup('g1');
          return rows.isEmpty &&
              group != null &&
              group.serverVersion == 1 &&
              backend.syncState.pendingCount == 0 &&
              backend.syncState.status == const SyncStatus.idle() &&
              backend.syncState.lastSyncedAt != null;
        }, description: 'outbox cleared and entity version stored');

        final groupRow = await backend.db.groupsDao.getGroup('g1');
        expect(groupRow!.name, 'Trip');
        expect(groupRow.serverVersion, 1);
        expect(await backend.db.outboxDao.getAll(), isEmpty);

        final pull = server.recordedRequests
            .where(
              (request) =>
                  request.method == 'GET' && request.path == '/v1/sync',
            )
            .single;
        expect(pull.query, <String, String>{'cursor': '10', 'limit': '500'});
        expect(pull.authorization, 'Bearer access-token-1');
        expect(
          server.recordedRequests
              .where(
                (request) =>
                    request.path == '/v1/config' ||
                    request.path == '/v1/sync/bootstrap' ||
                    request.path == '/v1/groups' ||
                    request.path == '/v1/sync',
              )
              .map((request) => '${request.method} ${request.path}')
              .toList(),
          <String>[
            'GET /v1/config',
            'GET /v1/sync/bootstrap',
            'POST /v1/groups',
            'GET /v1/sync',
          ],
        );
        expect(server.handlerErrors, isEmpty);
      });
    });

    test(
      'offline local change pushes on reconnect then pull updates watcher',
      () async {
        await runWithFakeBackend(restoredSession: _session, (backend) async {
          final server = backend.server;
          const localName = 'Local Rename';
          const serverName = 'Server Rename';
          server
            ..onRequest(
              'GET',
              '/v1/sync/bootstrap',
              (_) => ScriptedHttpResponse.json(
                testBootstrapResponse(
                  me: testProfile(id: 'user-1'),
                  groups: <api.GroupWithMemberships>[_groupWithMembership()],
                ).toJson(),
              ),
            )
            ..onRequest('PATCH', '/v1/groups/g1', (request) async {
              final body = request.decodedBody! as Map<String, dynamic>;
              return ScriptedHttpResponse.json(
                testGroupDto(
                  name: body['name'] as String,
                  currency: body['currency'] as String,
                  icon: body['icon'] as String,
                  color: body['color'] as int,
                  simplifyDebts: body['simplify_debts'] as bool,
                  createdBy: 'user-1',
                  version: 2,
                ).toJson(),
              );
            })
            ..onRequest(
              'GET',
              '/v1/sync',
              (_) => ScriptedHttpResponse.json(
                api.SyncPullResponse(
                  cursor: 11,
                  hasMore: false,
                  changes: <api.SyncChange>[
                    testSyncChange(
                      seq: 11,
                      type: 'group',
                      id: 'g1',
                      version: 3,
                      data: testGroupDto(
                        name: serverName,
                        createdBy: 'user-1',
                        version: 3,
                      ).toJson(),
                    ),
                  ],
                ).toJson(),
              ),
            );

          await backend.boot();
          await waitFor(
            () => backend.bootState is BootReadyAuthenticated,
            description: 'signed-in boot ready',
          );
          expect(backend.syncState.bootstrapped, isTrue);
          await _waitForSseConnected(backend);

          final emissions = <List<Group>>[];
          final subscription = backend.db.watchGroups().listen(emissions.add);
          addTearDown(subscription.cancel);
          await waitFor(
            () =>
                emissions.isNotEmpty &&
                emissions.last.any((group) => group.id == 'g1'),
            description: 'initial group watcher emission',
          );
          expect(emissions.last.single.name, 'Trip');

          backend.connectivity.emitOffline();
          await waitFor(
            () => backend.syncState.status == const SyncStatus.offline(),
            description: 'offline status',
          );
          backend.keepAlive(mutationWriterProvider);
          final writer = backend.container.read(mutationWriterProvider);
          await writer.updateGroup(
            'g1',
            const api.UpdateGroupRequest(
              name: localName,
              currency: 'EUR',
              icon: 'plane',
              color: 2,
              simplifyDebts: true,
              baseVersion: 1,
            ),
          );
          await waitFor(
            () => emissions.any(
              (groups) => groups.any((group) => group.name == localName),
            ),
            description: 'local optimistic group emission',
          );
          await backend.syncNow();
          expect(backend.syncState.status, const SyncStatus.offline());
          final pending = await backend.db.outboxDao.get('group:g1');
          expect(pending, isNotNull);
          expect(pending!.inFlight, isFalse);
          expect(
            server.recordedRequests.where(
              (request) => request.method == 'PATCH',
            ),
            isEmpty,
          );
          final expectedKey = pending.opId;

          backend.connectivity.emitOnline();
          await waitFor(() async {
            final rows = await backend.db.outboxDao.getAll();
            return rows.isEmpty &&
                emissions.last.any(
                  (group) =>
                      group.id == 'g1' &&
                      group.name == serverName &&
                      group.serverVersion == 3,
                ) &&
                backend.syncState.status == const SyncStatus.idle() &&
                backend.syncState.lastSyncedAt != null;
          }, description: 'reconnect pushes and pull updates watcher');

          final patch = server.recordedRequests
              .where(
                (request) =>
                    request.method == 'PATCH' &&
                    request.path == '/v1/groups/g1',
              )
              .single;
          expect(patch.authorization, 'Bearer access-token-1');
          expect(patch.idempotencyKey, expectedKey);
          expect(patch.decodedBody, <String, dynamic>{
            'name': localName,
            'currency': 'EUR',
            'icon': 'plane',
            'color': 2,
            'simplify_debts': true,
            'base_version': 1,
          });

          final pull = server.recordedRequests
              .where(
                (request) =>
                    request.method == 'GET' && request.path == '/v1/sync',
              )
              .single;
          expect(pull.query, <String, String>{'cursor': '10', 'limit': '500'});
          expect(
            server.recordedRequests.indexOf(patch),
            lessThan(server.recordedRequests.indexOf(pull)),
          );
          expect(await backend.db.outboxDao.getAll(), isEmpty);
          final group = await backend.db.groupsDao.getGroup('g1');
          expect(group!.name, serverName);
          expect(group.serverVersion, 3);
          expect(await backend.db.localMetaDao.get(LocalMetaKeys.cursor), '11');
          expect(emissions.last.single.name, serverName);
          expect(backend.syncState.pendingCount, 0);
          expect(server.handlerErrors, isEmpty);
        });
      },
    );

    test(
      'conflict 409 maps problem metadata to typed notice with no detail',
      () async {
        await runWithFakeBackend(restoredSession: _session, (backend) async {
          final server = backend.server;
          final patchSeen = Completer<void>();
          final releasePatch = Completer<void>();
          addTearDown(() {
            if (!releasePatch.isCompleted) {
              releasePatch.complete();
            }
          });
          server
            ..onRequest(
              'GET',
              '/v1/sync/bootstrap',
              (_) => ScriptedHttpResponse.json(
                testBootstrapResponse(
                  me: testProfile(id: 'user-1'),
                  groups: <api.GroupWithMemberships>[_groupWithMembership()],
                ).toJson(),
              ),
            )
            ..onRequest('PATCH', '/v1/groups/g1', (request) async {
              if (!patchSeen.isCompleted) {
                patchSeen.complete();
              }
              await releasePatch.future;
              return ScriptedHttpResponse.problem(<String, dynamic>{
                'type': 'https://teilo.example.com/problems/conflict',
                'title': 'Conflict',
                'status': 409,
                'code': 'conflict_version',
                'detail': 'Stale version detail',
                'actor_id': 'user-2',
                'current_version': 4,
                'current_deleted': false,
              }, statusCode: 409);
            })
            ..onRequest(
              'GET',
              '/v1/groups/g1/snapshot',
              (_) => ScriptedHttpResponse.json(
                testSnapshotResponse(
                  cursor: 11,
                  group: _groupWithMembership(name: 'Server Group', version: 4),
                ).toJson(),
              ),
            )
            ..onRequest(
              'GET',
              '/v1/sync',
              (_) => ScriptedHttpResponse.json(
                api.SyncPullResponse(
                  cursor: 11,
                  hasMore: false,
                  changes: <api.SyncChange>[
                    testSyncChange(
                      seq: 11,
                      type: 'group',
                      id: 'g1',
                      version: 4,
                      data: testGroupDto(
                        name: 'Server Group',
                        createdBy: 'user-1',
                        version: 4,
                      ).toJson(),
                    ),
                  ],
                ).toJson(),
              ),
            );

          await backend.boot();
          await waitFor(
            () => backend.bootState is BootReadyAuthenticated,
            description: 'signed-in boot ready',
          );
          await _waitForSseConnected(backend);

          backend.keepAlive(mutationWriterProvider);
          final writer = backend.container.read(mutationWriterProvider);
          await writer.updateGroup(
            'g1',
            const api.UpdateGroupRequest(
              name: 'Local Attempt',
              currency: 'EUR',
              icon: 'plane',
              color: 2,
              simplifyDebts: true,
              baseVersion: 1,
            ),
          );

          await patchSeen.future.timeout(const Duration(seconds: 5));
          final pending = await backend.db.outboxDao.get('group:g1');
          expect(pending, isNotNull);
          final patch = server.recordedRequests
              .where(
                (request) =>
                    request.method == 'PATCH' &&
                    request.path == '/v1/groups/g1',
              )
              .single;
          expect(patch.authorization, 'Bearer access-token-1');
          expect(patch.idempotencyKey, pending!.opId);
          expect(patch.decodedBody, <String, dynamic>{
            'name': 'Local Attempt',
            'currency': 'EUR',
            'icon': 'plane',
            'color': 2,
            'simplify_debts': true,
            'base_version': 1,
          });

          releasePatch.complete();
          const expectedNotice = NoticeEvent.conflict(
            entityType: 'group',
            actorUserId: 'user-2',
            currentVersion: 4,
            currentDeleted: false,
            groupId: 'g1',
            entityId: 'g1',
            problemCode: 'conflict_version',
          );
          await waitFor(() async {
            final rows = await backend.db.outboxDao.getAll();
            final notice = backend.container
                .read(noticeControllerProvider)
                .current;
            return rows.isEmpty &&
                notice == expectedNotice &&
                backend.syncState.status == const SyncStatus.idle() &&
                backend.syncState.lastSyncedAt != null;
          }, description: 'conflict notice and snapshot refresh');

          final noticeState = backend.container.read(noticeControllerProvider);
          expect(noticeState.current, expectedNotice);
          expect(noticeState.queue, isEmpty);
          expect(noticeState.current, isA<ConflictNotice>());
          expect(
            noticeState.current.toString(),
            isNot(contains('Stale version detail')),
          );
          expect(
            noticeState.current.toString(),
            isNot(contains('demo@example.com')),
          );

          final snapshot = server.recordedRequests
              .where(
                (request) =>
                    request.method == 'GET' &&
                    request.path == '/v1/groups/g1/snapshot',
              )
              .single;
          expect(snapshot.authorization, 'Bearer access-token-1');
          final group = await backend.db.groupsDao.getGroup('g1');
          expect(group!.name, 'Server Group');
          expect(group.serverVersion, 4);
          expect(server.handlerErrors, isEmpty);
        });
      },
    );

    test(
      'SSE connected suppresses fallback polling and cursor triggers pull',
      () async {
        await runWithFakeBackend(restoredSession: _session, (backend) async {
          final server = backend.server
            ..onRequest(
              'GET',
              '/v1/sync/bootstrap',
              (_) => ScriptedHttpResponse.json(_emptyBootstrap().toJson()),
            )
            ..onRequest(
              'GET',
              '/v1/sync',
              (_) => ScriptedHttpResponse.json(
                const api.SyncPullResponse(
                  cursor: 10,
                  hasMore: false,
                  changes: <api.SyncChange>[],
                ).toJson(),
              ),
            );

          await backend.boot();
          await waitFor(
            () => backend.bootState is BootReadyAuthenticated,
            description: 'signed-in boot ready',
          );
          await _waitForSseConnected(backend);
          expect(server.activeSseClientCount, 1);

          int pullCount() => server.recordedRequests
              .where(
                (request) =>
                    request.method == 'GET' && request.path == '/v1/sync',
              )
              .length;
          expect(pullCount(), 0);

          await server.emitSseConnected();
          await server.emitSseHeartbeat();
          await Future<void>.delayed(const Duration(milliseconds: 20));
          backend.clock.advance(const Duration(minutes: 5));
          await Future<void>.delayed(const Duration(milliseconds: 30));
          expect(pullCount(), 0);
          expect(backend.clock.timers.activeTimerCount, 0);

          await server.emitSseCursor(11);
          await waitFor(
            () => pullCount() == 1,
            description: 'SSE cursor triggers one pull',
          );
          final pull = server.recordedRequests
              .where(
                (request) =>
                    request.method == 'GET' && request.path == '/v1/sync',
              )
              .single;
          expect(pull.query, <String, String>{'cursor': '10', 'limit': '500'});
          expect(pull.authorization, 'Bearer access-token-1');
          expect(server.handlerErrors, isEmpty);
        });
      },
    );

    test(
      'SSE disconnect falls back to 30s foreground polling with fake timers',
      () async {
        await runWithFakeBackend(restoredSession: _session, (backend) async {
          final server = backend.server
            ..onRequest(
              'GET',
              '/v1/sync/bootstrap',
              (_) => ScriptedHttpResponse.json(_emptyBootstrap().toJson()),
            )
            ..onRequest(
              'GET',
              '/v1/sync',
              (_) => ScriptedHttpResponse.json(
                const api.SyncPullResponse(
                  cursor: 10,
                  hasMore: false,
                  changes: <api.SyncChange>[],
                ).toJson(),
              ),
            );

          await backend.boot();
          await waitFor(
            () => backend.bootState is BootReadyAuthenticated,
            description: 'signed-in boot ready',
          );
          await _waitForSseConnected(backend);

          int pullCount() => server.recordedRequests
              .where(
                (request) =>
                    request.method == 'GET' && request.path == '/v1/sync',
              )
              .length;
          int watchRequestCount() => server.recordedRequests
              .where(
                (request) =>
                    request.method == 'GET' && request.path == '/v1/sync/watch',
              )
              .length;
          expect(pullCount(), 0);
          expect(watchRequestCount(), 1);

          server.setSseUnavailable(true);
          await server.disconnectSseClients();
          await waitFor(
            () => backend.clock.timers.activeTimerCount >= 2,
            description: 'fallback and reconnect timers scheduled',
          );

          backend.clock.advance(const Duration(seconds: 29));
          await waitFor(
            () => watchRequestCount() >= 2,
            description: 'SSE reconnect attempted while unavailable',
          );
          await waitFor(
            () => backend.clock.timers.activeTimerCount >= 2,
            description: 'failed reconnect schedules next backoff timer',
          );
          expect(pullCount(), 0);

          backend.clock.advance(const Duration(seconds: 1));
          await waitFor(
            () => pullCount() == 1,
            description: 'fallback poll at 30 seconds',
          );
          backend.clock.advance(const Duration(seconds: 30));
          await waitFor(
            () => pullCount() == 2,
            description: 'second fallback poll at 60 seconds',
          );
          final pulls = server.recordedRequests
              .where(
                (request) =>
                    request.method == 'GET' && request.path == '/v1/sync',
              )
              .toList();
          expect(pulls, hasLength(2));
          expect(pulls.first.query, <String, String>{
            'cursor': '10',
            'limit': '500',
          });
          expect(server.handlerErrors, isEmpty);
        });
      },
    );

    test('concurrent triggers coalesce into one follow-up sync run', () async {
      await runWithFakeBackend(restoredSession: _session, (backend) async {
        final firstPullStarted = Completer<void>();
        final releaseFirstPull = Completer<void>();
        addTearDown(() {
          if (!releaseFirstPull.isCompleted) {
            releaseFirstPull.complete();
          }
        });
        var pulls = 0;
        final server = backend.server
          ..onRequest(
            'GET',
            '/v1/sync/bootstrap',
            (_) => ScriptedHttpResponse.json(_emptyBootstrap().toJson()),
          )
          ..onRequest('GET', '/v1/sync', (request) async {
            pulls++;
            if (pulls == 1) {
              if (!firstPullStarted.isCompleted) {
                firstPullStarted.complete();
              }
              await releaseFirstPull.future;
            }
            return ScriptedHttpResponse.json(
              const api.SyncPullResponse(
                cursor: 10,
                hasMore: false,
                changes: <api.SyncChange>[],
              ).toJson(),
            );
          });

        await backend.boot();
        await waitFor(
          () => backend.bootState is BootReadyAuthenticated,
          description: 'signed-in boot ready',
        );
        await _waitForSseConnected(backend);

        final controller = backend.container.read(
          syncControllerProvider.notifier,
        );
        final first = controller.kick();
        await firstPullStarted.future.timeout(const Duration(seconds: 5));
        final second = controller.kick();
        final third = controller.syncNow();
        backend.connectivity.emitOnline();
        controller.handleFcmData(const <String, Object?>{'type': 'sync'});
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(identical(first, second), isTrue);
        expect(identical(first, third), isTrue);
        expect(
          server.recordedRequests
              .where(
                (request) =>
                    request.method == 'GET' && request.path == '/v1/sync',
              )
              .length,
          1,
        );

        releaseFirstPull.complete();
        await first.timeout(const Duration(seconds: 5));
        await waitFor(
          () =>
              backend.syncState.status == const SyncStatus.idle() &&
              backend.syncState.lastSyncedAt != null &&
              server.recordedRequests
                      .where(
                        (request) =>
                            request.method == 'GET' &&
                            request.path == '/v1/sync',
                      )
                      .length ==
                  2,
          description: 'one coalesced follow-up run',
        );
        await Future<void>.delayed(const Duration(milliseconds: 30));
        expect(
          server.recordedRequests
              .where(
                (request) =>
                    request.method == 'GET' && request.path == '/v1/sync',
              )
              .length,
          2,
        );
        expect(server.handlerErrors, isEmpty);
      });
    });
  });

  group('restart simulation', () {
    test('close/reopen preserves file data, resets in-flight flags and replays '
        'attempt snapshot', () async {
      await runWithFakeBackend(
        useFileDatabase: true,
        restoredSession: _session,
        (backend) async {
          final server = backend.server
            ..onRequest(
              'GET',
              '/v1/sync/bootstrap',
              (_) => ScriptedHttpResponse.json(
                testBootstrapResponse(
                  me: testProfile(id: 'user-1'),
                  groups: <api.GroupWithMemberships>[_groupWithMembership()],
                ).toJson(),
              ),
            )
            ..onRequest('PATCH', '/v1/groups/g1', (request) async {
              final body = request.decodedBody! as Map<String, dynamic>;
              return ScriptedHttpResponse.json(
                testGroupDto(
                  name: body['name'] as String,
                  currency: body['currency'] as String,
                  icon: body['icon'] as String,
                  color: body['color'] as int,
                  simplifyDebts: body['simplify_debts'] as bool,
                  createdBy: 'user-1',
                  version: 2,
                ).toJson(),
              );
            })
            ..onRequest(
              'GET',
              '/v1/sync',
              (_) => ScriptedHttpResponse.json(
                const api.SyncPullResponse(
                  cursor: 11,
                  hasMore: false,
                  changes: <api.SyncChange>[],
                ).toJson(),
              ),
            );

          await backend.boot();
          await waitFor(
            () => backend.bootState is BootReadyAuthenticated,
            description: 'signed-in boot ready',
          );
          expect(backend.syncState.bootstrapped, isTrue);
          expect(await backend.db.groupsDao.getGroup('g1'), isNotNull);
          await _waitForSseConnected(backend);

          backend.connectivity.emitOffline();
          await waitFor(
            () => backend.syncState.status == const SyncStatus.offline(),
            description: 'offline status',
          );
          backend.keepAlive(mutationWriterProvider);
          final writer = backend.container.read(mutationWriterProvider);
          await writer.updateGroup(
            'g1',
            const api.UpdateGroupRequest(
              name: 'Survives restart',
              currency: 'EUR',
              icon: 'plane',
              color: 2,
              simplifyDebts: true,
              baseVersion: 1,
            ),
          );
          await backend.syncNow();
          final pendingBefore = await backend.db.outboxDao.get('group:g1');
          expect(pendingBefore, isNotNull);
          final started = await backend.db.outboxDao.markAttemptStarted(
            'group:g1',
          );
          expect(started!.inFlight, isTrue);
          final inFlightOpId = started.inFlightOpId;
          expect(inFlightOpId, isNotNull);
          expect(inFlightOpId, pendingBefore!.opId);
          final bootstrapCountBefore = server.recordedRequests
              .where((request) => request.path == '/v1/sync/bootstrap')
              .length;
          final oldClock = backend.clock;

          await backend.restart();
          await waitFor(
            () => backend.bootState is BootReadyAuthenticated,
            description: 'restart boots restored session',
          );
          expect(backend.isClosed, isFalse);
          expect(identical(backend.clock, oldClock), isFalse);
          expect(oldClock.timers.activeTimerCount, 0);
          expect(backend.server, same(server));
          expect(backend.syncState.bootstrapped, isTrue);

          final recovered = await backend.db.outboxDao.get('group:g1');
          expect(recovered, isNotNull);
          expect(recovered!.inFlight, isFalse);
          expect(recovered.opId, pendingBefore.opId);
          expect(recovered.inFlightOpId, inFlightOpId);
          expect(recovered.toOutboxEntry().attempt, isNotNull);
          final localGroup = await backend.db.groupsDao.getGroup('g1');
          expect(localGroup!.name, 'Survives restart');
          expect(
            server.recordedRequests
                .where((request) => request.path == '/v1/sync/bootstrap')
                .length,
            bootstrapCountBefore,
          );

          backend.connectivity.emitOnline();
          await waitFor(() async {
            final rows = await backend.db.outboxDao.getAll();
            final group = await backend.db.groupsDao.getGroup('g1');
            return rows.isEmpty &&
                group != null &&
                group.serverVersion == 2 &&
                backend.syncState.status == const SyncStatus.idle() &&
                backend.syncState.lastSyncedAt != null;
          }, description: 'recovered snapshot pushes after restart');
          final patch = server.recordedRequests
              .where(
                (request) =>
                    request.method == 'PATCH' &&
                    request.path == '/v1/groups/g1',
              )
              .single;
          expect(patch.authorization, 'Bearer access-token-1');
          expect(patch.idempotencyKey, inFlightOpId);
          expect(patch.decodedBody, <String, dynamic>{
            'name': 'Survives restart',
            'currency': 'EUR',
            'icon': 'plane',
            'color': 2,
            'simplify_debts': true,
            'base_version': 1,
          });
          final pulled = server.recordedRequests
              .where(
                (request) =>
                    request.method == 'GET' && request.path == '/v1/sync',
              )
              .single;
          expect(pulled.query, <String, String>{
            'cursor': '10',
            'limit': '500',
          });
          expect(server.handlerErrors, isEmpty);
        },
      );
    });
  });

  group('cleanup', () {
    test('close tears down timers, SSE sockets and database cleanly', () async {
      final backend = await FakeBackend.start(
        useFileDatabase: true,
        restoredSession: _session,
      );
      addTearDown(() async {
        if (!backend.isClosed) {
          await backend.close();
        }
      });
      final server = backend.server
        ..onRequest(
          'GET',
          '/v1/sync/bootstrap',
          (_) => ScriptedHttpResponse.json(_emptyBootstrap().toJson()),
        )
        ..onRequest(
          'GET',
          '/v1/sync',
          (_) => ScriptedHttpResponse.json(
            const api.SyncPullResponse(
              cursor: 10,
              hasMore: false,
              changes: <api.SyncChange>[],
            ).toJson(),
          ),
        );

      await backend.boot();
      await waitFor(
        () => backend.bootState is BootReadyAuthenticated,
        description: 'signed-in boot ready',
      );
      await _waitForSseConnected(backend);
      expect(server.activeSseClientCount, 1);
      final databasePath = backend.databasePath;
      expect(databasePath, isNotNull);
      expect(File(databasePath!).existsSync(), isTrue);
      final clock = backend.clock;

      await backend.close().timeout(const Duration(seconds: 3));

      expect(backend.isClosed, isTrue);
      expect(server.isClosed, isTrue);
      expect(server.activeSseClientCount, 0);
      expect(clock.timers.activeTimerCount, 0);
      expect(File(databasePath).existsSync(), isFalse);
      expect(server.handlerErrors, isEmpty);
      await backend.close();
    });
  });
}
