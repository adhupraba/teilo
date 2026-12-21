import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/api/api.dart' as api;
import 'package:teilo/core/auth/auth_gateway.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/features/auth/presentation/sign_in_screen.dart';
import 'package:teilo/features/auth/presentation/welcome_screen.dart';
import 'package:teilo/features/groups/data/invites_repository.dart';
import 'package:teilo/features/groups/presentation/group_detail_screen.dart';
import 'package:teilo/features/groups/presentation/groups_screen.dart';
import 'package:teilo/features/invites/presentation/invite_expired_screen.dart';
import 'package:teilo/features/invites/presentation/join_preview_screen.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

import '../../app/router_test_helpers.dart';
import '../../support/fake_backend.dart';
import '../../support/scripted_api_server.dart';
import '../../support/seed.dart';
import 'integration_helpers.dart';

const AuthSession _session = AuthSession(
  userId: seedSelfId,
  accessToken: 'access-token-1',
  refreshToken: 'refresh-token-1',
  email: 'alice@example.com',
);

const String _orchardGroupId = 'g-orchard';
const String _orchardGroupName = 'Orchard House';
const String _flowToken = 'synthetic-invite-token-flow';
const String _joinToken = 'synthetic-join-token-flow';
const String _expiredToken = 'synthetic-expired-token';
const String _revokedToken = 'synthetic-revoked-token';
const String _missingToken = 'synthetic-missing-token';
final DateTime _stamp = DateTime.utc(2026, 12, 19, 12);

api.BootstrapResponse _emptyBootstrap() {
  return api.BootstrapResponse(
    cursor: 10,
    me: seedSelfProfile(),
    groups: const <api.GroupWithMemberships>[],
    profiles: const <api.PublicProfile>[],
    expenses: const <api.Expense>[],
    settlements: const <api.Settlement>[],
    comments: const <api.Comment>[],
    activity: const <api.Activity>[],
  );
}

api.InvitePreview _orchardPreview() {
  return api.InvitePreview(
    groupId: _orchardGroupId,
    groupName: _orchardGroupName,
    inviter: seedBobProfile(),
    members: <api.PublicProfile>[seedBobProfile(), seedCaraProfile()],
    memberCount: 2,
    currency: 'EUR',
  );
}

api.InviteAcceptResponse _orchardAccept() {
  return api.InviteAcceptResponse(
    groupId: _orchardGroupId,
    membership: api.GroupMember(
      groupId: _orchardGroupId,
      userId: seedSelfId,
      role: 'member',
      muted: false,
      joinedAt: _stamp,
      leftAt: null,
      version: 1,
      updatedAt: _stamp,
    ),
  );
}

api.SnapshotResponse _orchardSnapshot() {
  api.GroupMember member(String userId, String role) {
    return api.GroupMember(
      groupId: _orchardGroupId,
      userId: userId,
      role: role,
      muted: false,
      joinedAt: _stamp,
      leftAt: null,
      version: 1,
      updatedAt: _stamp,
    );
  }

  final group = api.GroupWithMemberships(
    id: _orchardGroupId,
    name: _orchardGroupName,
    currency: 'EUR',
    icon: 'home',
    color: 2,
    simplifyDebts: true,
    createdBy: seedBobId,
    version: 1,
    createdAt: _stamp,
    updatedAt: _stamp,
    memberships: <api.GroupMember>[
      member(seedBobId, 'owner'),
      member(seedCaraId, 'member'),
      member(seedSelfId, 'member'),
    ],
  );
  final expense = api.Expense(
    id: 'e-orchard-deposit',
    groupId: _orchardGroupId,
    description: 'Orchard deposit',
    amountMinor: 1200,
    currency: 'EUR',
    category: 'lodging',
    expenseDate: '2026-12-18',
    notes: null,
    splitMode: 'equal',
    createdBy: seedBobId,
    version: 1,
    createdAt: _stamp,
    updatedAt: _stamp,
    payers: const <api.ExpensePayer>[
      api.ExpensePayer(userId: seedBobId, amountMinor: 1200),
    ],
    splits: const <api.ExpenseSplit>[
      api.ExpenseSplit(userId: seedBobId, amountMinor: 600, inputValue: null),
      api.ExpenseSplit(userId: seedCaraId, amountMinor: 600, inputValue: null),
    ],
  );
  return api.SnapshotResponse(
    cursor: 11,
    group: group,
    profiles: seedGroupWithPlan().publicProfiles(),
    expenses: <api.Expense>[expense],
    settlements: const <api.Settlement>[],
    comments: const <api.Comment>[],
    activity: <api.Activity>[
      api.Activity(
        id: 'a-orchard-1',
        groupId: _orchardGroupId,
        type: 'expense_added',
        actorId: seedBobId,
        expenseId: 'e-orchard-deposit',
        settlementId: null,
        commentId: null,
        payload: const <String, dynamic>{
          'amount_minor': 1200,
          'description': 'Orchard deposit',
        },
        createdAt: _stamp,
      ),
    ],
  );
}

List<String> _captureDebugPrint() {
  final logs = <String>[];
  final previous = debugPrint;
  debugPrint = (message, {wrapWidth}) {
    logs.add(message ?? '');
  };
  addTearDown(() {
    debugPrint = previous;
  });
  return logs;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'signed-out invite deep link signs in, previews, joins, merges snapshot '
    'and opens the group',
    (tester) async {
      final logs = _captureDebugPrint();
      final listener = TestAppLinkListener(
        initial: Uri.parse('teilo://invite/$_flowToken'),
      );
      addTearDown(listener.dispose);
      final backend = await startWidgetBackend(
        tester,
        appLinkListener: listener,
      );
      final server = backend.server
        ..onRequest(
          'GET',
          '/v1/sync/bootstrap',
          (_) => ScriptedHttpResponse.json(_emptyBootstrap().toJson()),
        )
        ..onRequest(
          'GET',
          '/v1/invites/$_flowToken',
          (_) => ScriptedHttpResponse.json(_orchardPreview().toJson()),
        )
        ..onRequest('POST', '/v1/invites/$_flowToken/accept', (request) async {
          expect(request.idempotencyKey, isNotNull);
          expect(request.idempotencyKey, isNotEmpty);
          return ScriptedHttpResponse.json(
            _orchardAccept().toJson(),
            statusCode: 201,
          );
        })
        ..onRequest(
          'GET',
          '/v1/groups/$_orchardGroupId/snapshot',
          (_) => ScriptedHttpResponse.json(_orchardSnapshot().toJson()),
        )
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

      await runBackendAction(tester, backend.boot);
      await pumpBackendUntil(
        tester,
        () => backend.bootState is BootReadySignedOut,
        description: 'signed-out boot ready',
      );
      await pumpBackendApp(tester, backend);
      await pumpBackendUntil(
        tester,
        () =>
            backendRouterPath(backend) == '/welcome' &&
            backendRouterUri(backend).queryParameters['redirect'] ==
                '/invite/$_flowToken',
        description: 'signed-out invite redirect preserved',
      );
      await pumpFrames(tester);
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(find.textContaining(_flowToken), findsNothing);

      await tester.tap(find.byKey(const Key('welcome-sign-in')));
      await pumpFrames(tester);
      expect(find.byType(SignInScreen), findsOneWidget);
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'alice@example.com');
      await tester.enterText(fields.at(1), 'synthetic-password');
      await tester.tap(find.byKey(const Key('sign-in-cta')));
      await pumpFrames(tester, frames: 4);
      await pumpBackendUntil(
        tester,
        () =>
            backend.bootState is BootReadyAuthenticated &&
            backendRouterPath(backend) == '/invite/$_flowToken' &&
            find.byType(JoinPreviewScreen).evaluate().isNotEmpty &&
            find.text(_orchardGroupName).evaluate().isNotEmpty,
        description: 'invite preview loads after sign-in',
      );
      await pumpFrames(tester);
      expect(backend.authGateway.signInEmails, <String>['alice@example.com']);
      expect(find.text('Bob invited you to join this group.'), findsOneWidget);
      expect(find.text('3 MEMBERS AFTER YOU JOIN'), findsOneWidget);
      expect(find.text('EUR · ONE CURRENCY FOR THIS GROUP'), findsOneWidget);
      expect(find.text('JOIN ORCHARD HOUSE'), findsOneWidget);
      expect(find.byKey(const Key('join-not-now')), findsOneWidget);
      expect(find.textContaining(_flowToken), findsNothing);

      await tester.tap(find.byKey(const Key('join-cta')));
      await pumpFrames(tester, frames: 4);
      await pumpBackendUntil(
        tester,
        () async =>
            backendRouterPath(backend) == '/groups/$_orchardGroupId' &&
            find.byType(GroupDetailScreen).evaluate().isNotEmpty &&
            await backend.db.groupsDao.getGroup(_orchardGroupId) != null,
        description: 'joined group detail opens after snapshot merge',
      );
      await pumpFrames(tester, frames: 12);
      expect(find.byType(GroupDetailScreen), findsOneWidget);
      expect(find.text(_orchardGroupName), findsWidgets);
      expect(find.text('Orchard deposit'), findsOneWidget);
      expect(find.textContaining(_flowToken), findsNothing);

      final group = await backend.db.groupsDao.getGroup(_orchardGroupId);
      expect(group, isNotNull);
      expect(group!.name, _orchardGroupName);
      final member = await backend.db.groupMembersDao.getMember(
        _orchardGroupId,
        seedSelfId,
      );
      expect(member, isNotNull);
      expect(member!.leftAt, isNull);
      expect(member.role, 'member');
      expect(await backend.db.profilesDao.getProfile(seedBobId), isNotNull);
      expect(await backend.db.profilesDao.getProfile(seedCaraId), isNotNull);
      expect(
        await backend.db.expensesDao.getExpense('e-orchard-deposit'),
        isNotNull,
      );
      expect(await backend.db.select(backend.db.localInvites).get(), isEmpty);
      expect(await backend.db.outboxDao.getAll(), isEmpty);

      final accept = server.recordedRequests
          .where(
            (request) =>
                request.method == 'POST' &&
                request.path == '/v1/invites/$_flowToken/accept',
          )
          .single;
      expect(accept.idempotencyKey, isNotNull);
      final snapshot = server.recordedRequests
          .where(
            (request) =>
                request.method == 'GET' &&
                request.path == '/v1/groups/$_orchardGroupId/snapshot',
          )
          .single;
      expect(
        server.recordedRequests.indexOf(accept),
        lessThan(server.recordedRequests.indexOf(snapshot)),
      );
      expect(logs.join('\n'), isNot(contains(_flowToken)));
      expect(server.handlerErrors, isEmpty);
    },
  );

  testWidgets(
    'signed-in /join/:token opens preview and Not now returns to Groups',
    (tester) async {
      final logs = _captureDebugPrint();
      final backend = await startWidgetBackend(
        tester,
        restoredSession: _session,
      );
      final server = backend.server
        ..onRequest(
          'GET',
          '/v1/sync/bootstrap',
          (_) => ScriptedHttpResponse.json(
            seedGroupWithPlan().bootstrap().toJson(),
          ),
        )
        ..onRequest(
          'GET',
          '/v1/invites/$_joinToken',
          (_) => ScriptedHttpResponse.json(_orchardPreview().toJson()),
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

      await runBackendAction(tester, backend.boot);
      await pumpBackendUntil(
        tester,
        () => backend.bootState is BootReadyAuthenticated,
        description: 'signed-in boot ready',
      );
      await pumpBackendApp(tester, backend, location: '/join/$_joinToken');
      await pumpBackendUntil(
        tester,
        () =>
            backendRouterPath(backend) == '/join/$_joinToken' &&
            find.byType(JoinPreviewScreen).evaluate().isNotEmpty &&
            find.text(_orchardGroupName).evaluate().isNotEmpty,
        description: 'signed-in join preview loads',
      );
      await pumpFrames(tester);
      expect(find.byType(JoinPreviewScreen), findsOneWidget);
      expect(find.text('JOIN ORCHARD HOUSE'), findsOneWidget);
      expect(find.textContaining(_joinToken), findsNothing);

      await tester.tap(find.byKey(const Key('join-not-now')));
      await pumpFrames(tester);
      await pumpBackendUntil(
        tester,
        () =>
            backendRouterPath(backend) == '/groups' &&
            find.byType(GroupsScreen).evaluate().isNotEmpty,
        description: 'Not now returns to Groups',
      );
      expect(find.byType(GroupDetailScreen), findsNothing);
      expect(logs.join('\n'), isNot(contains(_joinToken)));
      expect(server.handlerErrors, isEmpty);
    },
  );

  testWidgets(
    'expired, revoked and unknown invites show generic errors without '
    'leaking group data or tokens',
    (tester) async {
      final logs = _captureDebugPrint();
      final backend = await startWidgetBackend(
        tester,
        restoredSession: _session,
      );
      final server = backend.server
        ..onRequest(
          'GET',
          '/v1/sync/bootstrap',
          (_) => ScriptedHttpResponse.json(
            seedGroupWithPlan().bootstrap().toJson(),
          ),
        )
        ..onRequest('GET', '/v1/invites/$_expiredToken', (_) async {
          return ScriptedHttpResponse.problem(<String, dynamic>{
            'type': 'https://teilo.example.com/problems/invite_expired',
            'title': 'Invite expired',
            'status': 410,
            'code': 'invite_expired',
            'detail': 'Expired for $_orchardGroupName by Bob',
          }, statusCode: 410);
        })
        ..onRequest('GET', '/v1/invites/$_revokedToken', (_) async {
          return ScriptedHttpResponse.problem(<String, dynamic>{
            'type': 'about:blank',
            'title': 'Not found',
            'status': 404,
            'code': 'invite_revoked',
          }, statusCode: 404);
        })
        ..onRequest('GET', '/v1/invites/$_missingToken', (_) async {
          return ScriptedHttpResponse.problem(<String, dynamic>{
            'type': 'about:blank',
            'title': 'Not found',
            'status': 404,
            'code': 'not_found',
          }, statusCode: 404);
        })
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

      await runBackendAction(tester, backend.boot);
      await pumpBackendUntil(
        tester,
        () => backend.bootState is BootReadyAuthenticated,
        description: 'signed-in boot ready',
      );
      await pumpBackendApp(tester, backend, location: '/invite/$_expiredToken');
      await pumpBackendUntil(
        tester,
        () =>
            find.byType(InviteExpiredScreen).evaluate().isNotEmpty &&
            find.text('This invite has expired').evaluate().isNotEmpty,
        description: 'expired invite generic error',
      );
      await pumpFrames(tester);
      final l10n = lookupAppLocalizations(const Locale('en'));
      expect(find.text(l10n.inviteExpiredTitle), findsOneWidget);
      expect(find.text(l10n.inviteExpiredBody), findsOneWidget);
      expect(find.textContaining(_orchardGroupName), findsNothing);
      expect(find.textContaining('Bob'), findsNothing);
      expect(find.textContaining(_expiredToken), findsNothing);

      await goBackend(tester, backend, '/invite/$_revokedToken');
      await pumpBackendUntil(
        tester,
        () =>
            find.byType(InviteExpiredScreen).evaluate().isNotEmpty &&
            find.text(l10n.inviteExpiredTitle).evaluate().isNotEmpty,
        description: 'revoked invite generic error',
      );
      await pumpFrames(tester);
      expect(find.text(l10n.inviteExpiredTitle), findsOneWidget);
      expect(find.text(l10n.inviteExpiredBody), findsOneWidget);
      expect(find.textContaining(_orchardGroupName), findsNothing);
      expect(find.textContaining('Bob'), findsNothing);
      expect(find.textContaining(_revokedToken), findsNothing);

      await goBackend(tester, backend, '/invite/$_missingToken');
      await pumpBackendUntil(
        tester,
        () =>
            find.byType(InviteExpiredScreen).evaluate().isNotEmpty &&
            find.text(l10n.inviteInvalidTitle).evaluate().isNotEmpty,
        description: 'unknown invite invalid error',
      );
      await pumpFrames(tester);
      expect(find.text(l10n.inviteInvalidTitle), findsOneWidget);
      expect(find.text(l10n.inviteInvalidBody), findsOneWidget);
      expect(find.byKey(const Key('invite-error-retry')), findsOneWidget);
      final joinedLogs = logs.join('\n');
      expect(joinedLogs, isNot(contains(_expiredToken)));
      expect(joinedLogs, isNot(contains(_revokedToken)));
      expect(joinedLogs, isNot(contains(_missingToken)));
      expect(joinedLogs, isNot(contains(_orchardGroupName)));
      expect(joinedLogs, isNot(contains('Bob')));
      expect(server.handlerErrors, isEmpty);
    },
  );

  test(
    'invite links persist across restart, keep local URLs and prune stale or '
    'cross-device metadata',
    () async {
      final previousOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
      addTearDown(() {
        HttpOverrides.global = previousOverrides;
      });
      await runWithFakeBackend(
        useFileDatabase: true,
        restoredSession: _session,
        (backend) async {
          final fixture = seedGroupWithPlan();
          final server = backend.server;
          final created = api.InviteCreateResponse(
            id: 'inv-local',
            token: 'invite-token-local',
            url: 'https://teilo.app/join/invite-token-local',
            expiresAt: DateTime.utc(2026, 6, 8, 12),
            maxUses: 10,
            uses: 0,
          );
          final localItem = api.InviteListItem(
            id: 'inv-local',
            expiresAt: DateTime.utc(2026, 6, 8, 12),
            maxUses: 10,
            uses: 0,
            createdAt: DateTime.utc(2026, 6, 1, 12),
          );
          final otherDeviceItem = api.InviteListItem(
            id: 'inv-other',
            expiresAt: DateTime.utc(2026, 6, 9, 12),
            maxUses: 10,
            uses: 1,
            createdAt: DateTime.utc(2026, 6, 2, 12),
          );
          var listedInvites = <api.InviteListItem>[];
          server
            ..onRequest(
              'GET',
              '/v1/sync/bootstrap',
              (_) => ScriptedHttpResponse.json(fixture.bootstrap().toJson()),
            )
            ..onRequest(
              'POST',
              '/v1/groups/$seedGroupId/invites',
              (_) =>
                  ScriptedHttpResponse.json(created.toJson(), statusCode: 201),
            )
            ..onRequest(
              'GET',
              '/v1/groups/$seedGroupId/invites',
              (_) => ScriptedHttpResponse.json(
                api.InviteListResponse(invites: listedInvites).toJson(),
              ),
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
          backend.keepAlive(invitesRepositoryProvider);
          final repository = backend.container.read(invitesRepositoryProvider);
          final link = await repository.createLink(seedGroupId);
          expect(link.id, 'inv-local');
          expect(link.url, created.url);
          expect(link.toString(), isNot(contains('invite-token-local')));
          expect(link.toString(), isNot(contains(created.url)));

          const staleUrl = 'https://teilo.app/join/invite-token-stale';
          await backend.db.localInvitesDao.upsert(
            LocalInvitesCompanion.insert(
              id: 'inv-stale',
              groupId: seedGroupId,
              url: const Value(staleUrl),
              expiresAt: DateTime.utc(2026, 6, 8, 12),
              maxUses: 10,
              uses: 0,
              createdAt: DateTime.utc(2026, 6, 1, 11),
              revoked: const Value(false),
            ),
          );
          listedInvites = <api.InviteListItem>[otherDeviceItem, localItem];
          final active = await repository.listActive(seedGroupId);
          final activeById = <String, InviteLink>{
            for (final entry in active) entry.id: entry,
          };
          expect(activeById.keys, hasLength(2));
          expect(activeById['inv-local']!.url, created.url);
          expect(activeById['inv-other']!.url, isNull);
          expect(activeById['inv-other']!.hasLocalUrl, isFalse);
          final stale = await backend.db.localInvitesDao.getById('inv-stale');
          expect(stale, isNotNull);
          expect(stale!.revoked, isTrue);
          expect(stale.url, isNull);

          final cachedBefore = await repository.cachedActive(seedGroupId);
          expect(cachedBefore.map((entry) => entry.id).toSet(), <String>{
            'inv-local',
            'inv-other',
          });
          expect(
            cachedBefore.firstWhere((entry) => entry.id == 'inv-local').url,
            created.url,
          );

          await backend.restart();
          await waitFor(
            () => backend.bootState is BootReadyAuthenticated,
            description: 'restarted signed-in boot ready',
          );
          backend.keepAlive(invitesRepositoryProvider);
          final restarted = backend.container.read(invitesRepositoryProvider);
          final cachedAfter = await restarted.cachedActive(seedGroupId);
          expect(cachedAfter.map((entry) => entry.id).toSet(), <String>{
            'inv-local',
            'inv-other',
          });
          expect(
            cachedAfter.firstWhere((entry) => entry.id == 'inv-local').url,
            created.url,
          );
          expect(
            cachedAfter.firstWhere((entry) => entry.id == 'inv-other').url,
            isNull,
          );
          expect(cachedAfter.any((entry) => entry.id == 'inv-stale'), isFalse);

          listedInvites = <api.InviteListItem>[otherDeviceItem];
          final refreshed = await restarted.listActive(seedGroupId);
          expect(refreshed.map((entry) => entry.id), <String>['inv-other']);
          expect(refreshed.single.url, isNull);
          final revokedLocal = await backend.db.localInvitesDao.getById(
            'inv-local',
          );
          expect(revokedLocal!.revoked, isTrue);
          expect(revokedLocal.url, isNull);
          expect(server.handlerErrors, isEmpty);
        },
      );
    },
  );
}
