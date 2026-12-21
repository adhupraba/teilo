import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/api/api.dart' as api;
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/auth/auth_gateway.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/sync/sync_state.dart';
import 'package:teilo/features/expenses/data/expenses_repository.dart';
import 'package:teilo/features/expenses/domain/expense_draft.dart';
import 'package:teilo/features/groups/data/groups_repository.dart';
import 'package:teilo/features/settle/data/settle_repository.dart';

import '../../support/fake_backend.dart';
import '../../support/scripted_api_server.dart';
import '../../support/seed.dart';

const AuthSession _session = AuthSession(
  userId: seedSelfId,
  accessToken: 'access-token-1',
  refreshToken: 'refresh-token-1',
  email: 'alice@example.com',
);

final DateTime _stamp = DateTime.utc(2026, 12, 19, 12);

api.Expense _pulledExpense() {
  return api.Expense(
    id: 'e-pulled',
    groupId: seedGroupId,
    description: 'Pulled trail snacks',
    amountMinor: 900,
    currency: 'EUR',
    category: 'groceries',
    expenseDate: '2026-12-19',
    notes: null,
    splitMode: 'equal',
    createdBy: seedBobId,
    version: 1,
    createdAt: _stamp,
    updatedAt: _stamp,
    payers: const <api.ExpensePayer>[
      api.ExpensePayer(userId: seedBobId, amountMinor: 900),
    ],
    splits: const <api.ExpenseSplit>[
      api.ExpenseSplit(userId: seedBobId, amountMinor: 300, inputValue: null),
      api.ExpenseSplit(userId: seedCaraId, amountMinor: 300, inputValue: null),
      api.ExpenseSplit(userId: seedSelfId, amountMinor: 300, inputValue: null),
    ],
  );
}

List<api.ExpensePayer> _payersFromBody(Map<String, dynamic> body) {
  final raw = body['payers']! as List<dynamic>;
  return <api.ExpensePayer>[
    for (final entry in raw)
      api.ExpensePayer(
        userId: (entry as Map<String, dynamic>)['user_id'] as String,
        amountMinor: entry['amount_minor'] as int,
      ),
  ];
}

List<api.ExpenseSplit> _splitsFromBody(Map<String, dynamic> body) {
  final raw = body['splits']! as List<dynamic>;
  return <api.ExpenseSplit>[
    for (final entry in raw)
      api.ExpenseSplit(
        userId: (entry as Map<String, dynamic>)['user_id'] as String,
        amountMinor: entry['amount_minor'] as int,
        inputValue: entry['input_value'] as int?,
      ),
  ];
}

api.Expense _expenseFromBody(
  Map<String, dynamic> body, {
  required int version,
  String? id,
}) {
  return api.Expense(
    id: id ?? body['id'] as String,
    groupId: body['group_id'] as String,
    description: body['description'] as String,
    amountMinor: body['amount_minor'] as int,
    currency: 'EUR',
    category: body['category'] as String,
    expenseDate: body['expense_date'] as String,
    notes: body['notes'] as String?,
    splitMode: body['split_mode'] as String,
    createdBy: seedSelfId,
    version: version,
    createdAt: _stamp,
    updatedAt: _stamp,
    payers: _payersFromBody(body),
    splits: _splitsFromBody(body),
  );
}

void main() {
  test(
    'offline mutations survive restart and drain once in localSeq order',
    () async {
      await runWithFakeBackend(
        useFileDatabase: true,
        restoredSession: _session,
        (backend) async {
          final fixture = seedGroupWithPlan();
          final server = backend.server;
          const newExpenseId = 'e-new';
          late final String commentId;
          late final String settlementId;

          server
            ..onRequest(
              'GET',
              '/v1/sync/bootstrap',
              (_) => ScriptedHttpResponse.json(fixture.bootstrap().toJson()),
            )
            ..onRequest('POST', '/v1/expenses', (request) async {
              final body = request.decodedBody! as Map<String, dynamic>;
              return ScriptedHttpResponse.json(
                _expenseFromBody(body, version: 1).toJson(),
                statusCode: 201,
              );
            })
            ..onRequest('PATCH', '/v1/expenses/$seedGroceriesId', (
              request,
            ) async {
              final body = request.decodedBody! as Map<String, dynamic>;
              return ScriptedHttpResponse.json(
                _expenseFromBody(
                  body,
                  id: seedGroceriesId,
                  version: 2,
                ).toJson(),
              );
            })
            ..onRequest('DELETE', '/v1/expenses/$seedTrainId', (request) async {
              expect(request.query, <String, String>{'base_version': '1'});
              return ScriptedHttpResponse.json(
                const api.DeletedEntity(
                  id: seedTrainId,
                  deleted: true,
                  version: 2,
                ).toJson(),
              );
            })
            ..onRequest('POST', '/v1/expenses/$seedGroceriesId/comments', (
              request,
            ) async {
              final body = request.decodedBody! as Map<String, dynamic>;
              return ScriptedHttpResponse.json(
                api.Comment(
                  id: body['id'] as String,
                  groupId: seedGroupId,
                  expenseId: seedGroceriesId,
                  authorId: seedSelfId,
                  body: body['body'] as String,
                  version: 1,
                  createdAt: _stamp,
                  updatedAt: _stamp,
                ).toJson(),
                statusCode: 201,
              );
            })
            ..onRequest('POST', '/v1/settlements', (request) async {
              final body = request.decodedBody! as Map<String, dynamic>;
              return ScriptedHttpResponse.json(
                api.Settlement(
                  id: body['id'] as String,
                  groupId: body['group_id'] as String,
                  fromUserId: body['from_user_id'] as String,
                  toUserId: body['to_user_id'] as String,
                  amountMinor: body['amount_minor'] as int,
                  currency: 'EUR',
                  settlementDate: body['settlement_date'] as String,
                  note: body['note'] as String?,
                  createdBy: seedSelfId,
                  version: 1,
                  createdAt: _stamp,
                  updatedAt: _stamp,
                ).toJson(),
                statusCode: 201,
              );
            })
            ..onRequest('PATCH', '/v1/groups/$seedGroupId', (request) async {
              final body = request.decodedBody! as Map<String, dynamic>;
              expect(body['base_version'], 1);
              return ScriptedHttpResponse.json(
                api.Group(
                  id: seedGroupId,
                  name: body['name'] as String,
                  currency: body['currency'] as String,
                  icon: body['icon'] as String,
                  color: body['color'] as int,
                  simplifyDebts: body['simplify_debts'] as bool,
                  createdBy: seedSelfId,
                  version: 2,
                  createdAt: _stamp,
                  updatedAt: _stamp,
                ).toJson(),
              );
            })
            ..onRequest('GET', '/v1/sync', (request) async {
              return ScriptedHttpResponse.json(
                api.SyncPullResponse(
                  cursor: 20,
                  hasMore: false,
                  changes: <api.SyncChange>[
                    api.SyncChange(
                      seq: 11,
                      type: 'expense',
                      id: 'e-pulled',
                      groupId: seedGroupId,
                      op: 'upsert',
                      version: 1,
                      data: _pulledExpense().toJson(),
                    ),
                  ],
                ).toJson(),
              );
            });

          await backend.boot();
          await waitFor(
            () => backend.bootState is BootReadyAuthenticated,
            description: 'signed-in boot ready',
          );
          expect(backend.syncState.bootstrapped, isTrue);
          expect(
            await backend.db.expensesDao.getExpenses(seedGroupId),
            hasLength(2),
          );

          backend.connectivity.emitOffline();
          await waitFor(
            () => backend.syncState.status == const SyncStatus.offline(),
            description: 'offline status',
          );

          backend
            ..keepAlive(mutationWriterProvider)
            ..keepAlive(expensesRepositoryProvider)
            ..keepAlive(settleRepositoryProvider)
            ..keepAlive(groupsRepositoryProvider);
          final expenses = backend.container.read(expensesRepositoryProvider);
          final settle = backend.container.read(settleRepositoryProvider);
          final groups = backend.container.read(groupsRepositoryProvider);

          final createDraft = ExpenseDraft.newExpense(
            groupId: seedGroupId,
            memberIds: const <String>[seedSelfId, seedBobId, seedCaraId],
            currentUserId: seedSelfId,
            date: '2026-12-19',
            id: newExpenseId,
            category: 'general',
          ).withTitle('New firewood').withAmountMinor(1800);
          final createdId = await expenses.create(createDraft);
          expect(createdId, newExpenseId);

          final groceries = (await backend.db.expensesDao.getExpense(
            seedGroceriesId,
          ))!;
          final groceriesPayers = <String, int>{
            for (final payer in await backend.db.expensesDao.getPayers(
              seedGroceriesId,
            ))
              payer.userId: payer.amountMinor,
          };
          final groceriesSplits = <String, int>{
            for (final split in await backend.db.expensesDao.getSplits(
              seedGroceriesId,
            ))
              split.userId: split.amountMinor,
          };
          final updateDraft = ExpenseDraft.fromExpense(
            expense: groceries,
            payers: groceriesPayers,
            splits: groceriesSplits,
            memberIds: const <String>[seedSelfId, seedBobId, seedCaraId],
            currentUserId: seedSelfId,
          );
          await expenses.update(
            seedGroceriesId,
            updateDraft.withTitle('Cabin groceries stale'),
            1,
          );
          await expenses.update(
            seedGroceriesId,
            updateDraft.withTitle('Cabin groceries final'),
            1,
          );

          await expenses.delete(seedTrainId, 1);
          commentId = await expenses.createComment(
            seedGroceriesId,
            'Bring board games',
          );
          settlementId = await settle.recordCustom(
            groupId: seedGroupId,
            fromUserId: seedBobId,
            toUserId: seedSelfId,
            amountMinor: 500,
            settlementDate: '2026-12-18',
            note: 'Cash',
          );
          await groups.setSimplify(seedGroupId, false);
          await backend.syncNow();
          expect(backend.syncState.status, const SyncStatus.offline());

          final expectedScopes = <String>[
            OutboxScopeKeys.expense(seedGroupId, newExpenseId),
            OutboxScopeKeys.expense(seedGroupId, seedGroceriesId),
            OutboxScopeKeys.expense(seedGroupId, seedTrainId),
            OutboxScopeKeys.comment(seedGroupId, commentId),
            OutboxScopeKeys.settlement(seedGroupId, settlementId),
            OutboxScopeKeys.group(seedGroupId),
          ];
          final pendingBefore = await backend.db.outboxDao.getAll();
          expect(
            pendingBefore.map((row) => row.scopeKey).toList(),
            expectedScopes,
          );
          expect(pendingBefore.map((row) => row.localSeq).toList(), <int>[
            1,
            3,
            4,
            5,
            6,
            7,
          ]);
          expect(
            pendingBefore.map((row) => row.opId).toSet(),
            hasLength(expectedScopes.length),
          );
          final opIds = <String, String>{
            for (final row in pendingBefore) row.scopeKey: row.opId,
          };

          final localNew = await backend.db.expensesDao.getExpense(
            newExpenseId,
          );
          expect(localNew!.description, 'New firewood');
          expect(localNew.amountMinor, 1800);
          expect(localNew.serverVersion, 1);
          final localUpdated = await backend.db.expensesDao.getExpense(
            seedGroceriesId,
          );
          expect(localUpdated!.description, 'Cabin groceries final');
          expect(localUpdated.serverVersion, 1);
          expect(await backend.db.expensesDao.getExpense(seedTrainId), isNull);
          final deletedRow = await (backend.db.select(
            backend.db.expenses,
          )..where((row) => row.id.equals(seedTrainId))).getSingle();
          expect(deletedRow.deleted, isTrue);
          expect(
            await backend.db.settlementsDao.getSettlements(seedGroupId),
            hasLength(1),
          );
          expect(
            await backend.db.commentsDao.getComments(seedGroupId),
            hasLength(1),
          );
          expect(
            (await backend.db.groupsDao.getGroup(seedGroupId))!.simplifyDebts,
            isFalse,
          );
          await waitFor(
            () => backend.syncState.pendingCount == 6,
            description: 'pending count reflects six outbox rows',
          );
          expect(
            server.recordedRequests.where((request) => request.method != 'GET'),
            isEmpty,
          );
          final bootstrapCountBefore = server.recordedRequests
              .where((request) => request.path == '/v1/sync/bootstrap')
              .length;

          await backend.restart();
          await waitFor(
            () => backend.bootState is BootReadyAuthenticated,
            description: 'restart boots restored session',
          );
          expect(backend.authState, const AuthState.signedIn(seedSelfId));
          expect(backend.syncState.bootstrapped, isTrue);
          await waitFor(
            () =>
                backend.syncState.pendingCount == 6 &&
                backend.syncState.status == const SyncStatus.idle(),
            description: 'pending markers remain after restart',
          );
          expect(
            server.recordedRequests
                .where((request) => request.path == '/v1/sync/bootstrap')
                .length,
            bootstrapCountBefore,
          );
          final pendingAfterRestart = await backend.db.outboxDao.getAll();
          expect(
            pendingAfterRestart.map((row) => row.scopeKey).toList(),
            expectedScopes,
          );
          expect(pendingAfterRestart.map((row) => row.opId).toList(), <String>[
            for (final scope in expectedScopes) opIds[scope]!,
          ]);
          expect(pendingAfterRestart.every((row) => !row.inFlight), isTrue);
          expect(
            (await backend.db.expensesDao.getExpense(seedGroceriesId))!
                .description,
            'Cabin groceries final',
          );
          expect(await backend.db.expensesDao.getExpense(seedTrainId), isNull);
          expect(
            (await backend.db.groupsDao.getGroup(seedGroupId))!.simplifyDebts,
            isFalse,
          );

          backend.connectivity.emitOnline();
          await waitFor(() async {
            final rows = await backend.db.outboxDao.getAll();
            final pulled = await backend.db.expensesDao.getExpense('e-pulled');
            final updated = await backend.db.expensesDao.getExpense(
              seedGroceriesId,
            );
            final group = await backend.db.groupsDao.getGroup(seedGroupId);
            return rows.isEmpty &&
                pulled != null &&
                updated != null &&
                updated.serverVersion == 2 &&
                group != null &&
                group.serverVersion == 2 &&
                backend.syncState.pendingCount == 0 &&
                backend.syncState.status == const SyncStatus.idle() &&
                backend.syncState.lastSyncedAt != null;
          }, description: 'reconnect drains outbox and pulls changes');

          final mutations = server.recordedRequests
              .where((request) => request.method != 'GET')
              .toList();
          expect(
            mutations
                .map((request) => '${request.method} ${request.path}')
                .toList(),
            <String>[
              'POST /v1/expenses',
              'PATCH /v1/expenses/$seedGroceriesId',
              'DELETE /v1/expenses/$seedTrainId',
              'POST /v1/expenses/$seedGroceriesId/comments',
              'POST /v1/settlements',
              'PATCH /v1/groups/$seedGroupId',
            ],
          );
          expect(
            mutations.map((request) => request.idempotencyKey).toList(),
            <String>[for (final scope in expectedScopes) opIds[scope]!],
          );
          expect(
            mutations.every(
              (request) => request.authorization == 'Bearer access-token-1',
            ),
            isTrue,
          );

          final createExpenseBody =
              mutations[0].decodedBody! as Map<String, dynamic>;
          expect(createExpenseBody, <String, dynamic>{
            'id': newExpenseId,
            'group_id': seedGroupId,
            'description': 'New firewood',
            'amount_minor': 1800,
            'category': 'general',
            'expense_date': '2026-12-19',
            'split_mode': 'equal',
            'payers': <Map<String, dynamic>>[
              <String, dynamic>{'user_id': seedSelfId, 'amount_minor': 1800},
            ],
            'splits': <Map<String, dynamic>>[
              <String, dynamic>{'user_id': seedBobId, 'amount_minor': 600},
              <String, dynamic>{'user_id': seedCaraId, 'amount_minor': 600},
              <String, dynamic>{'user_id': seedSelfId, 'amount_minor': 600},
            ],
            'notes': null,
          });

          final updateExpenseBody =
              mutations[1].decodedBody! as Map<String, dynamic>;
          expect(updateExpenseBody['group_id'], seedGroupId);
          expect(updateExpenseBody['description'], 'Cabin groceries final');
          expect(updateExpenseBody['amount_minor'], 3000);
          expect(updateExpenseBody['base_version'], 1);

          final deleteQuery = mutations[2].query;
          expect(deleteQuery, <String, String>{'base_version': '1'});

          expect(mutations[3].decodedBody, <String, dynamic>{
            'id': commentId,
            'body': 'Bring board games',
          });
          expect(mutations[4].decodedBody, <String, dynamic>{
            'id': settlementId,
            'group_id': seedGroupId,
            'from_user_id': seedBobId,
            'to_user_id': seedSelfId,
            'amount_minor': 500,
            'settlement_date': '2026-12-18',
            'note': 'Cash',
          });
          expect(mutations[5].decodedBody, <String, dynamic>{
            'name': seedGroupName,
            'currency': 'EUR',
            'icon': 'home',
            'color': 1,
            'simplify_debts': false,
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
            server.recordedRequests.indexOf(mutations.last),
            lessThan(server.recordedRequests.indexOf(pull)),
          );

          final finalNew = await backend.db.expensesDao.getExpense(
            newExpenseId,
          );
          expect(finalNew!.serverVersion, 1);
          expect(finalNew.description, 'New firewood');
          final finalGroceries = await backend.db.expensesDao.getExpense(
            seedGroceriesId,
          );
          expect(finalGroceries!.description, 'Cabin groceries final');
          expect(finalGroceries.serverVersion, 2);
          final finalTrainRow = await (backend.db.select(
            backend.db.expenses,
          )..where((row) => row.id.equals(seedTrainId))).getSingle();
          expect(finalTrainRow.deleted, isTrue);
          expect(finalTrainRow.serverVersion, 2);
          final finalComment = (await backend.db.commentsDao.getComments(
            seedGroupId,
          )).single;
          expect(finalComment.id, commentId);
          expect(finalComment.body, 'Bring board games');
          final finalSettlement =
              (await backend.db.settlementsDao.getSettlements(seedGroupId))
                  .single;
          expect(finalSettlement.id, settlementId);
          expect(finalSettlement.fromUserId, seedBobId);
          expect(finalSettlement.toUserId, seedSelfId);
          expect(finalSettlement.amountMinor, 500);
          expect(finalSettlement.note, 'Cash');
          final finalGroup = await backend.db.groupsDao.getGroup(seedGroupId);
          expect(finalGroup!.simplifyDebts, isFalse);
          expect(finalGroup.serverVersion, 2);
          expect(
            await backend.db.expensesDao.getExpense('e-pulled'),
            isNotNull,
          );
          expect(await backend.db.localMetaDao.get(LocalMetaKeys.cursor), '20');
          expect(server.handlerErrors, isEmpty);
        },
      );
    },
  );
}
