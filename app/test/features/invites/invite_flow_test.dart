import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/routes.dart';
import 'package:teilo/core/api/api.dart';
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/push/push_permission_gate.dart';
import 'package:teilo/core/sync/notice_controller.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/common/presentation/notice_copy.dart';
import 'package:teilo/features/groups/presentation/group_detail_screen.dart';
import 'package:teilo/features/groups/presentation/groups_screen.dart';
import 'package:teilo/features/invites/data/invite_flow_repository.dart';
import 'package:teilo/features/invites/presentation/invite_expired_screen.dart';
import 'package:teilo/features/invites/presentation/join_preview_screen.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

import '../../app/router_test_helpers.dart';
import '../../support/fake_api.dart';
import '../../support/fake_push_service.dart';
import '../../support/golden.dart';
import 'invite_test_helpers.dart';

const Problem _memberLimitProblem = Problem(
  type: 'about:blank',
  title: 'Member limit',
  status: 409,
  code: 'member_limit_reached',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('InviteFlowRepository', () {
    test('preview returns InvitePreview from the API client', () async {
      final db = openInviteTestDb();
      final api = FakeApi()
        ..enqueueResult('previewInvite', fixtureInvitePreview());
      final repository = InviteFlowRepository(api: api, db: db);

      final preview = await repository.preview(secretInviteToken);

      expect(preview.groupName, 'Porto Spring');
      expect(preview.inviter.displayName, 'Bob');
      expect(api.calls.single.operation, 'previewInvite');
      expect(api.calls.single.path, '/v1/invites/$secretInviteToken');
    });

    test('maps expired, exhausted and revoked variants to expired', () async {
      final db = openInviteTestDb();
      for (final code in <String>[
        'invite_expired',
        'invite_exhausted',
        'invite_revoked',
        'revoked',
      ]) {
        final api = FakeApi()
          ..enqueueError('previewInvite', NotFoundFailure(code: code));
        final repository = InviteFlowRepository(api: api, db: db);

        await expectLater(
          repository.preview(secretInviteToken),
          throwsA(isA<InviteExpiredException>()),
        );
      }

      final api = FakeApi()
        ..enqueueError(
          'acceptInvite',
          const NotFoundFailure(code: 'invite_expired'),
        );
      final repository = InviteFlowRepository(api: api, db: db);
      await expectLater(
        repository.accept(secretInviteToken),
        throwsA(isA<InviteExpiredException>()),
      );
    });

    test('maps not_found and unavailable links to generic invalid', () async {
      final db = openInviteTestDb();
      final api = FakeApi()
        ..enqueueError(
          'previewInvite',
          const NotFoundFailure(code: 'not_found'),
        );
      final repository = InviteFlowRepository(api: api, db: db);
      await expectLater(
        repository.preview(secretInviteToken),
        throwsA(isA<InviteInvalidException>()),
      );

      final forbidden = FakeApi()
        ..enqueueError('previewInvite', const ForbiddenFailure());
      await expectLater(
        InviteFlowRepository(api: forbidden, db: db).preview(secretInviteToken),
        throwsA(isA<InviteInvalidException>()),
      );
    });

    test(
      'maps member_limit_reached on accept to a typed limit failure',
      () async {
        final db = openInviteTestDb();
        final api = FakeApi()
          ..enqueueError(
            'acceptInvite',
            const ConflictFailure(problem: _memberLimitProblem),
          );
        final repository = InviteFlowRepository(api: api, db: db);

        await expectLater(
          repository.accept(secretInviteToken),
          throwsA(isA<InviteMemberLimitException>()),
        );
      },
    );

    test(
      'maps network, timeout, server and rate failures to retryable errors',
      () async {
        final db = openInviteTestDb();
        for (final failure in <ApiFailure>[
          const NetworkFailure(),
          const TimeoutFailure(),
          const ServerFailure(statusCode: 503),
          const RateLimitedFailure(),
        ]) {
          final api = FakeApi()..enqueueError('previewInvite', failure);
          final repository = InviteFlowRepository(api: api, db: db);
          await expectLater(
            repository.preview(secretInviteToken),
            throwsA(isA<InviteNetworkException>()),
          );
        }
      },
    );

    test(
      'accept persists the accepted membership without invite rows',
      () async {
        final db = openInviteTestDb();
        final api = FakeApi()
          ..enqueueResult('acceptInvite', fixtureAcceptResponse());
        final repository = InviteFlowRepository(api: api, db: db);

        final accepted = await repository.accept(secretInviteToken);

        expect(accepted.groupId, 'g-porto');
        final call = api.calls.single;
        expect(call.operation, 'acceptInvite');
        expect(call.idempotencyKey, isNotNull);
        expect(call.idempotencyKey, isNotEmpty);
        final member = await db.groupMembersDao.getMember('g-porto', 'user-1');
        expect(member, isNotNull);
        expect(member!.leftAt, isNull);
        expect(await db.select(db.localInvites).get(), isEmpty);
        expect(await db.outboxDao.getAll(), isEmpty);
      },
    );

    test('accept triggers the first-group push permission gate once', () async {
      final db = openInviteTestDb();
      final push = FakePushService();
      addTearDown(push.dispose);
      final api = FakeApi()
        ..enqueueResult('acceptInvite', fixtureAcceptResponse());
      final repository = InviteFlowRepository(
        api: api,
        db: db,
        permissionGate: PushPermissionGate(
          db: db,
          pushService: push,
          isSignedIn: () => true,
        ),
      );

      await repository.accept(secretInviteToken);
      await pumpEventQueue();

      expect(push.requestPermissionCalls, 1);
      expect(
        await db.localMetaDao.get(LocalMetaKeys.pushPromptRequested),
        'true',
      );
    });

    test(
      'retries the same token with one idempotency key until completion',
      () async {
        final db = openInviteTestDb();
        final api = FakeApi()
          ..enqueueError('acceptInvite', const NetworkFailure())
          ..enqueueError('acceptInvite', const TimeoutFailure())
          ..enqueueResult('acceptInvite', fixtureAcceptResponse());
        final repository = InviteFlowRepository(api: api, db: db);

        await expectLater(
          repository.accept(secretInviteToken),
          throwsA(isA<InviteNetworkException>()),
        );
        await expectLater(
          repository.accept(secretInviteToken),
          throwsA(isA<InviteNetworkException>()),
        );
        final accepted = await repository.accept(secretInviteToken);

        expect(accepted.groupId, 'g-porto');
        expect(api.calls, hasLength(3));
        expect(api.calls[0].idempotencyKey, api.calls[1].idempotencyKey);
        expect(api.calls[1].idempotencyKey, api.calls[2].idempotencyKey);
        expect(api.calls[0].idempotencyKey, isNotEmpty);
      },
    );

    test('a different token starts a fresh idempotency key', () async {
      final db = openInviteTestDb();
      final api = FakeApi()
        ..enqueueError('acceptInvite', const NetworkFailure())
        ..enqueueError('acceptInvite', const NetworkFailure());
      final repository = InviteFlowRepository(api: api, db: db);

      await expectLater(
        repository.accept('token-a'),
        throwsA(isA<InviteNetworkException>()),
      );
      await expectLater(
        repository.accept('token-b'),
        throwsA(isA<InviteNetworkException>()),
      );

      expect(api.calls, hasLength(2));
      expect(api.calls[0].idempotencyKey, isNot(api.calls[1].idempotencyKey));
    });

    test('exceptions never stringify the invite token', () async {
      final db = openInviteTestDb();
      final api = FakeApi()
        ..enqueueError(
          'previewInvite',
          const NotFoundFailure(code: 'invite_expired'),
        );
      final repository = InviteFlowRepository(api: api, db: db);
      try {
        await repository.preview(secretInviteToken);
        fail('expected an exception');
      } on InviteFlowException catch (error) {
        expect(error.toString(), isNot(contains(secretInviteToken)));
        expect(error.toString(), isNot(contains('secret-')));
      }
    });
  });

  group('JoinPreviewScreen', () {
    testWidgets('shows inline loading then full preview content', (
      tester,
    ) async {
      final db = openInviteTestDb();
      final gate = Completer<InvitePreview>();
      final repository = FakeInviteFlowRepository(
        onPreview: (_) => gate.future,
      );
      await pumpJoinPreviewScreen(
        tester,
        db: db,
        repository: repository,
        settle: false,
      );

      expect(find.byKey(const Key('join-preview-loading')), findsOneWidget);
      expect(find.byKey(const Key('join-preview-screen')), findsOneWidget);
      expect(find.text('Loading invite…'.toUpperCase()), findsOneWidget);

      gate.complete(fixtureInvitePreview());
      await tester.pumpAndSettle();

      final l10n = AppLocalizations.of(
        tester.element(find.byType(JoinPreviewScreen)),
      )!;
      expect(find.byKey(const Key('join-preview-screen')), findsOneWidget);
      expect(find.text(l10n.joinInvitedTitle.toUpperCase()), findsOneWidget);
      expect(find.text('Porto Spring'), findsOneWidget);
      expect(find.byKey(const Key('join-group-tile')), findsOneWidget);
      expect(find.text('PS'), findsOneWidget);
      expect(find.text('Bob invited you to join this group.'), findsOneWidget);
      expect(find.text('MEMBERS'), findsOneWidget);
      expect(find.text('3 MEMBERS AFTER YOU JOIN'), findsOneWidget);
      expect(find.text('CURRENCY'), findsOneWidget);
      expect(find.text('EUR · ONE CURRENCY FOR THIS GROUP'), findsOneWidget);
      expect(find.text('SIGNED IN AS'), findsOneWidget);
      expect(find.text('ALICE@EXAMPLE.COM'), findsOneWidget);
      expect(find.text('JOIN PORTO SPRING'), findsOneWidget);
      expect(find.text('NOT NOW'), findsOneWidget);
      expect(
        find.text(
          'Joining makes you an active member. You’ll see expenses, balances '
          'and payments in EUR only.',
        ),
        findsOneWidget,
      );
      expect(find.byType(TeiloAvatar), findsNWidgets(2));
      expect(
        find.descendant(
          of: find.byKey(const Key('join-avatar-stack')),
          matching: find.byType(TeiloAvatar),
        ),
        findsNWidgets(2),
      );
      expect(
        tester.getSize(find.byKey(const Key('join-cta'))).height,
        greaterThanOrEqualTo(TeiloSizes.minTouchTarget),
      );
      expect(
        tester.getSize(find.byKey(const Key('join-not-now'))).height,
        greaterThanOrEqualTo(TeiloSizes.minTouchTarget),
      );
      expect(find.textContaining(secretInviteToken), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('caps the avatar stack and adds the joiner to member count', (
      tester,
    ) async {
      final db = openInviteTestDb();
      final inviter = fixturePublicProfile(id: 'bob', displayName: 'Bob');
      final members = <PublicProfile>[
        inviter,
        for (var i = 0; i < 9; i++)
          fixturePublicProfile(
            id: 'member-$i',
            displayName: 'Member $i',
            avatarColor: i,
          ),
      ];
      final repository = FakeInviteFlowRepository(
        previewResult: fixtureInvitePreview(memberCount: 10, members: members),
      );
      await pumpJoinPreviewScreen(tester, db: db, repository: repository);

      expect(find.byType(TeiloAvatar), findsNWidgets(5));
      expect(find.text('11 MEMBERS AFTER YOU JOIN'), findsOneWidget);
    });

    testWidgets('uses singular member copy and already-member count', (
      tester,
    ) async {
      final db = openInviteTestDb();
      final inviter = fixturePublicProfile(id: 'user-1', displayName: 'Alice');
      await pumpJoinPreviewScreen(
        tester,
        db: db,
        repository: FakeInviteFlowRepository(
          previewResult: fixtureInvitePreview(
            inviterId: 'user-1',
            inviterName: 'Alice',
            memberCount: 1,
            members: <PublicProfile>[inviter],
          ),
        ),
      );

      expect(find.text('1 MEMBER AFTER YOU JOIN'), findsOneWidget);
      expect(
        find.text('Alice invited you to join this group.'),
        findsOneWidget,
      );
    });

    testWidgets('offline preview shows inline error card with working retry', (
      tester,
    ) async {
      final db = openInviteTestDb();
      var attempts = 0;
      final repository = FakeInviteFlowRepository(
        onPreview: (_) async {
          attempts++;
          if (attempts == 1) {
            throw const InviteNetworkException(offline: true);
          }
          return fixtureInvitePreview();
        },
      );
      await pumpJoinPreviewScreen(tester, db: db, repository: repository);

      final l10n = AppLocalizations.of(
        tester.element(find.byType(JoinPreviewScreen)),
      )!;
      expect(find.byKey(const Key('join-network-error')), findsOneWidget);
      expect(find.text(l10n.joinNetworkError), findsOneWidget);
      expect(find.byKey(const Key('join-retry')), findsOneWidget);
      expect(find.byKey(const Key('join-not-now')), findsOneWidget);
      expect(find.text('Porto Spring'), findsNothing);

      await tester.tap(find.byKey(const Key('join-retry')));
      await tester.pumpAndSettle();

      expect(repository.previewTokens, hasLength(2));
      expect(find.text('Porto Spring'), findsOneWidget);
      expect(find.text('JOIN PORTO SPRING'), findsOneWidget);
    });

    testWidgets('invalid link shows generic invalid screen and Retry reloads', (
      tester,
    ) async {
      final db = openInviteTestDb();
      var attempts = 0;
      final repository = FakeInviteFlowRepository(
        onPreview: (_) async {
          attempts++;
          if (attempts == 1) {
            throw const InviteInvalidException();
          }
          return fixtureInvitePreview();
        },
      );
      await pumpJoinPreviewScreen(tester, db: db, repository: repository);

      final l10n = AppLocalizations.of(
        tester.element(find.byType(InviteExpiredScreen)),
      )!;
      expect(find.byType(InviteExpiredScreen), findsOneWidget);
      expect(find.text(l10n.inviteInvalidTitle), findsOneWidget);
      expect(find.text(l10n.inviteInvalidBody), findsOneWidget);
      expect(find.byKey(const Key('invite-error-retry')), findsOneWidget);
      expect(
        find.byKey(const Key('invite-back-groups-secondary')),
        findsOneWidget,
      );
      expect(find.text('Porto Spring'), findsNothing);
      expect(find.text('Bob'), findsNothing);
      expect(find.textContaining(secretInviteToken), findsNothing);

      await tester.tap(find.byKey(const Key('invite-error-retry')));
      await tester.pumpAndSettle();

      expect(repository.previewTokens, hasLength(2));
      expect(find.byType(JoinPreviewScreen), findsOneWidget);
      expect(find.text('Porto Spring'), findsOneWidget);
    });

    testWidgets('expired preview shows generic error with no group data', (
      tester,
    ) async {
      final db = openInviteTestDb();
      await pumpJoinPreviewScreen(
        tester,
        db: db,
        repository: FakeInviteFlowRepository(
          previewError: const InviteExpiredException(),
        ),
      );

      final l10n = AppLocalizations.of(
        tester.element(find.byType(InviteExpiredScreen)),
      )!;
      expect(find.byType(InviteExpiredScreen), findsOneWidget);
      expect(find.text(l10n.inviteExpiredTitle), findsOneWidget);
      expect(find.text(l10n.inviteExpiredBody), findsOneWidget);
      expect(
        find.text(
          'The link is expired, revoked or has reached its maximum number of '
          'uses. Ask a group member for a new link.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Bob'), findsNothing);
      expect(find.textContaining('Porto'), findsNothing);
      expect(find.textContaining(secretInviteToken), findsNothing);
    });

    testWidgets('expired accept clears preview data and shows generic error', (
      tester,
    ) async {
      final db = openInviteTestDb();
      await pumpJoinPreviewScreen(
        tester,
        db: db,
        repository: FakeInviteFlowRepository(
          previewResult: fixtureInvitePreview(),
          acceptError: const InviteExpiredException(),
        ),
      );
      expect(find.text('Porto Spring'), findsOneWidget);

      await tester.tap(find.byKey(const Key('join-cta')));
      await tester.pumpAndSettle();

      final l10n = AppLocalizations.of(
        tester.element(find.byType(InviteExpiredScreen)),
      )!;
      expect(find.byType(InviteExpiredScreen), findsOneWidget);
      expect(find.text(l10n.inviteExpiredTitle), findsOneWidget);
      expect(find.text('Porto Spring'), findsNothing);
      expect(find.text('Bob'), findsNothing);
    });

    testWidgets('accept conflict member limit keeps preview and emits notice', (
      tester,
    ) async {
      final db = openInviteTestDb();
      final repository = FakeInviteFlowRepository(
        previewResult: fixtureInvitePreview(),
        acceptError: const InviteMemberLimitException(),
      );
      final container = await pumpJoinPreviewScreen(
        tester,
        db: db,
        repository: repository,
      );

      await tester.tap(find.byKey(const Key('join-cta')));
      await tester.pumpAndSettle();

      expect(find.byType(JoinPreviewScreen), findsOneWidget);
      expect(find.byType(InviteExpiredScreen), findsNothing);
      expect(find.text('Porto Spring'), findsOneWidget);
      expect(repository.acceptTokens, hasLength(1));
      final notice = container.read(noticeControllerProvider).current;
      expect(
        notice,
        const NoticeEvent.conflict(
          entityType: 'group_member',
          groupId: 'g-porto',
          problemCode: 'member_limit_reached',
        ),
      );
      final l10n = AppLocalizations.of(
        tester.element(find.byType(JoinPreviewScreen)),
      )!;
      expect(
        noticeCopyForEvent(l10n, notice!),
        'This group has reached its member limit.',
      );
    });

    testWidgets('joining CTA is busy and ignores double taps', (tester) async {
      final db = openInviteTestDb();
      final gate = Completer<InviteAcceptResponse>();
      final repository = FakeInviteFlowRepository(
        previewResult: fixtureInvitePreview(),
        onAccept: (_) => gate.future,
      );
      await pumpJoinPreviewScreen(tester, db: db, repository: repository);

      await tester.tap(find.byKey(const Key('join-cta')));
      await tester.pump();

      final cta = tester.widget<TeiloCta>(find.byKey(const Key('join-cta')));
      expect(cta.state, TeiloCtaState.busy);
      expect(find.text('JOINING…'), findsOneWidget);
      final notNow = tester.widget<TeiloKey>(
        find.byKey(const Key('join-not-now')),
      );
      expect(notNow.enabled, isFalse);

      await tester.tap(find.byKey(const Key('join-cta')));
      await tester.pump();
      expect(repository.acceptTokens, hasLength(1));

      gate.complete(fixtureAcceptResponse());
      await tester.pumpAndSettle();
      expect(repository.acceptTokens, hasLength(1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('accept network error shows inline retryable join error', (
      tester,
    ) async {
      final db = openInviteTestDb();
      var attempts = 0;
      final repository = FakeInviteFlowRepository(
        previewResult: fixtureInvitePreview(),
        onAccept: (_) async {
          attempts++;
          if (attempts == 1) {
            throw const InviteNetworkException(offline: true);
          }
          return fixtureAcceptResponse();
        },
      );
      await pumpJoinPreviewScreen(tester, db: db, repository: repository);
      await tester.tap(find.byKey(const Key('join-cta')));
      await tester.pumpAndSettle();

      final l10n = AppLocalizations.of(
        tester.element(find.byType(JoinPreviewScreen)),
      )!;
      expect(find.byKey(const Key('join-error-card')), findsOneWidget);
      expect(find.text(l10n.joinJoinError), findsOneWidget);
      expect(find.text('Porto Spring'), findsOneWidget);
      expect(repository.acceptTokens, hasLength(1));

      await tester.tap(find.byKey(const Key('join-cta')));
      await tester.pumpAndSettle();
      expect(repository.acceptTokens, hasLength(2));
    });

    testWidgets('accept refreshes unknown group snapshot and caches member', (
      tester,
    ) async {
      final db = openInviteTestDb();
      final refresher = RecordingSnapshotRefresher(
        handler: (groupId) async {
          await db.writeSnapshotEntities(
            fixtureJoinSnapshot(groupId: groupId),
            userId: 'user-1',
          );
        },
      );
      final repository = FakeInviteFlowRepository(
        previewResult: fixtureInvitePreview(),
        acceptResult: fixtureAcceptResponse(),
      );
      await pumpJoinPreviewScreen(
        tester,
        db: db,
        repository: repository,
        snapshotRefresher: refresher,
      );

      await tester.tap(find.byKey(const Key('join-cta')));
      await tester.pumpAndSettle();

      expect(repository.acceptTokens, hasLength(1));
      expect(refresher.calls, <String>['g-porto']);
      expect(await db.groupsDao.getGroup('g-porto'), isNotNull);
      expect(
        (await db.groupMembersDao.getMember('g-porto', 'user-1'))!.leftAt,
        isNull,
      );
      expect(await db.select(db.localInvites).get(), isEmpty);
      expect(await db.outboxDao.getAll(), isEmpty);
    });

    testWidgets('accept skips snapshot refresh when the group is known', (
      tester,
    ) async {
      final db = openInviteTestDb();
      await seedKnownJoinGroup(db);
      final refresher = RecordingSnapshotRefresher();
      final api = FakeApi()
        ..enqueueResult('previewInvite', fixtureInvitePreview())
        ..enqueueResult('acceptInvite', fixtureAcceptResponse());
      final repository = InviteFlowRepository(api: api, db: db);
      await pumpJoinPreviewScreen(
        tester,
        db: db,
        repository: repository,
        snapshotRefresher: refresher,
      );

      await tester.tap(find.byKey(const Key('join-cta')));
      await tester.pumpAndSettle();

      expect(refresher.calls, isEmpty);
      final member = await db.groupMembersDao.getMember('g-porto', 'user-1');
      expect(member, isNotNull);
      expect(member!.leftAt, isNull);
      expect(await db.select(db.localInvites).get(), isEmpty);
    });

    testWidgets('snapshot refresh failure after accept does not crash', (
      tester,
    ) async {
      final db = openInviteTestDb();
      final refresher = RecordingSnapshotRefresher(
        handler: (_) async => throw const NetworkFailure(),
      );
      await pumpJoinPreviewScreen(
        tester,
        db: db,
        repository: FakeInviteFlowRepository(
          previewResult: fixtureInvitePreview(),
          acceptResult: fixtureAcceptResponse(),
        ),
        snapshotRefresher: refresher,
      );

      await tester.tap(find.byKey(const Key('join-cta')));
      await tester.pumpAndSettle();

      expect(refresher.calls, <String>['g-porto']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ignores a stale preview when the token changes in flight', (
      tester,
    ) async {
      final db = openInviteTestDb();
      final first = Completer<InvitePreview>();
      final second = Completer<InvitePreview>();
      final repository = FakeInviteFlowRepository(
        onPreview: (token) => token == 'token-a' ? first.future : second.future,
      );
      final harness = await pumpSwitchableJoinPreviewScreen(
        tester,
        db: db,
        repository: repository,
        initialToken: 'token-a',
        settle: false,
      );
      expect(repository.previewTokens, <String>['token-a']);

      harness.token.value = 'token-b';
      await tester.pump();
      expect(repository.previewTokens, <String>['token-a', 'token-b']);

      second.complete(fixtureInvitePreview(groupName: 'Porto Beta'));
      await tester.pumpAndSettle();
      expect(find.text('Porto Beta'), findsOneWidget);

      first.complete(fixtureInvitePreview(groupName: 'Porto Alpha'));
      await tester.pumpAndSettle();

      expect(find.text('Porto Beta'), findsOneWidget);
      expect(find.text('Porto Alpha'), findsNothing);
      expect(find.byType(InviteExpiredScreen), findsNothing);
    });

    testWidgets('ignores a stale preview error when the token changes', (
      tester,
    ) async {
      final db = openInviteTestDb();
      final first = Completer<InvitePreview>();
      final repository = FakeInviteFlowRepository(
        onPreview: (token) async {
          if (token == 'token-a') {
            return await first.future;
          }
          return fixtureInvitePreview(groupName: 'Porto Beta');
        },
      );
      final harness = await pumpSwitchableJoinPreviewScreen(
        tester,
        db: db,
        repository: repository,
        initialToken: 'token-a',
        settle: false,
      );

      harness.token.value = 'token-b';
      await tester.pumpAndSettle();
      expect(find.text('Porto Beta'), findsOneWidget);

      first.completeError(const InviteExpiredException());
      await tester.pumpAndSettle();

      expect(find.text('Porto Beta'), findsOneWidget);
      expect(find.byType(InviteExpiredScreen), findsNothing);
    });

    testWidgets('ignores stale accept completion after a token change', (
      tester,
    ) async {
      final db = openInviteTestDb();
      final acceptGate = Completer<InviteAcceptResponse>();
      final repository = FakeInviteFlowRepository(
        onPreview: (token) async => fixtureInvitePreview(
          groupId: token == 'token-a' ? 'g-alpha' : 'g-beta',
          groupName: token == 'token-a' ? 'Porto Alpha' : 'Porto Beta',
        ),
        onAccept: (_) => acceptGate.future,
      );
      final refresher = RecordingSnapshotRefresher();
      final harness = await pumpSwitchableJoinPreviewScreen(
        tester,
        db: db,
        repository: repository,
        snapshotRefresher: refresher,
        initialToken: 'token-a',
      );
      expect(find.text('Porto Alpha'), findsOneWidget);

      await tester.tap(find.byKey(const Key('join-cta')));
      await tester.pump();
      expect(repository.acceptTokens, <String>['token-a']);
      expect(find.text('JOINING…'), findsOneWidget);

      harness.token.value = 'token-b';
      await tester.pumpAndSettle();
      expect(find.text('Porto Beta'), findsOneWidget);
      expect(find.text('JOIN PORTO BETA'), findsOneWidget);

      acceptGate.complete(fixtureAcceptResponse(groupId: 'g-alpha'));
      await tester.pumpAndSettle();

      expect(refresher.calls, isEmpty);
      expect(find.text('Porto Beta'), findsOneWidget);
      expect(find.byType(InviteExpiredScreen), findsNothing);
      expect(find.byKey(const Key('join-error-card')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ignores stale accept error and notice after a token change', (
      tester,
    ) async {
      final db = openInviteTestDb();
      final acceptGate = Completer<InviteAcceptResponse>();
      final repository = FakeInviteFlowRepository(
        onPreview: (token) async => fixtureInvitePreview(
          groupId: token == 'token-a' ? 'g-alpha' : 'g-beta',
          groupName: token == 'token-a' ? 'Porto Alpha' : 'Porto Beta',
        ),
        onAccept: (_) => acceptGate.future,
      );
      final container = await pumpSwitchableJoinPreviewScreen(
        tester,
        db: db,
        repository: repository,
        initialToken: 'token-a',
      );
      await tester.tap(find.byKey(const Key('join-cta')));
      await tester.pump();

      container.token.value = 'token-b';
      await tester.pumpAndSettle();
      expect(find.text('Porto Beta'), findsOneWidget);

      acceptGate.completeError(const InviteMemberLimitException());
      await tester.pumpAndSettle();

      expect(
        container.container.read(noticeControllerProvider).current,
        isNull,
      );
      expect(find.text('Porto Beta'), findsOneWidget);
      expect(find.byKey(const Key('join-error-card')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Not now returns to Groups', (tester) async {
      final db = openInviteTestDb();
      final repository = FakeInviteFlowRepository(
        previewResult: fixtureInvitePreview(),
      );
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
        database: db,
        extraOverrides: <Override>[
          inviteFlowRepositoryProvider.overrideWithValue(repository),
        ],
      );
      harness.router.go('/invite/$secretInviteToken');
      await tester.pumpAndSettle();
      expect(find.byType(JoinPreviewScreen), findsOneWidget);
      expect(find.text('Porto Spring'), findsOneWidget);

      await tester.tap(find.byKey(const Key('join-not-now')));
      await tester.pumpAndSettle();

      expect(harness.path, TeiloRoutes.groups);
      expect(find.byType(GroupsScreen), findsOneWidget);
      expect(find.byType(GroupDetailScreen), findsNothing);
    });

    testWidgets('renders at 200% text scale without overflow', (tester) async {
      final db = openInviteTestDb();
      await pumpJoinPreviewScreen(tester, db: db, textScale: 2);

      expect(find.byKey(const Key('join-preview-screen')), findsOneWidget);
      expect(find.text('Porto Spring'), findsOneWidget);
      expect(find.byKey(const Key('join-cta')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('reduced motion renders static content without fades', (
      tester,
    ) async {
      final db = openInviteTestDb();
      await pumpJoinPreviewScreen(tester, db: db, reducedMotion: true);

      expect(find.text('Porto Spring'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(JoinPreviewScreen),
          matching: find.byType(FadeTransition),
        ),
        findsNothing,
      );
    });
  });

  group('Join preview goldens', () {
    Widget joinHost({
      required InviteFlowRepository repository,
      String email = 'alice@example.com',
    }) {
      return ProviderScope(
        overrides: <Override>[
          inviteFlowRepositoryProvider.overrideWithValue(repository),
          inviteSignedInEmailProvider.overrideWith((ref) async => email),
        ],
        child: const JoinPreviewScreen(token: secretInviteToken),
      );
    }

    goldenTest(
      'join_preview_content',
      (context) => joinHost(
        repository: FakeInviteFlowRepository(
          previewResult: fixtureInvitePreview(),
        ),
      ),
      platforms: const <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ],
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );

    goldenTest(
      'join_preview_content_scale200',
      (context) => joinHost(
        repository: FakeInviteFlowRepository(
          previewResult: fixtureInvitePreview(),
        ),
      ),
      platforms: const <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ],
      textScale: 2,
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );

    goldenTest(
      'join_preview_network_error',
      (context) => joinHost(
        repository: FakeInviteFlowRepository(
          previewError: const InviteNetworkException(offline: true),
        ),
      ),
      platforms: const <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ],
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );
  });
}
