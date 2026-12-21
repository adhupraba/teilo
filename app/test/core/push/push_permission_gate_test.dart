import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/api/api.dart' as api;
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/push/push_permission_gate.dart';
import 'package:teilo/core/push/push_service.dart';
import 'package:teilo/core/sync/mutation_writer.dart';
import 'package:teilo/features/groups/data/groups_repository.dart';
import 'package:teilo/features/invites/data/invite_flow_repository.dart';

import '../../support/fake_api.dart';
import '../../support/fake_clock.dart';
import '../../support/fake_push_service.dart';
import '../database/database_test_utils.dart';

api.InviteAcceptResponse _acceptResponse({String groupId = 'g-join'}) {
  return api.InviteAcceptResponse(
    groupId: groupId,
    membership: api.GroupMember(
      groupId: groupId,
      userId: 'user-1',
      role: 'member',
      muted: false,
      joinedAt: DateTime.utc(2026, 12, 19),
      leftAt: null,
      version: 1,
      updatedAt: DateTime.utc(2026, 12, 19),
    ),
  );
}

void main() {
  group('PushPermissionGate', () {
    late AppDatabase db;
    late FakePushService push;
    var signedIn = true;

    setUp(() {
      db = openTestDatabase();
      addTearDown(db.close);
      push = FakePushService();
      addTearDown(push.dispose);
      signedIn = true;
    });

    PushPermissionGate gate() {
      return PushPermissionGate(
        db: db,
        pushService: push,
        isSignedIn: () => signedIn,
      );
    }

    test('requests permission once after first group create', () async {
      final writer = MutationWriter(
        db: db,
        userId: 'user-1',
        kickSync: () {},
        clock: FakeClock(),
      );
      final repository = GroupsRepository(
        db: db,
        userId: 'user-1',
        writer: writer,
        clock: FakeClock(),
        kick: () {},
        permissionGate: gate(),
      );

      await repository.createGroup(
        const api.CreateGroupRequest(
          id: 'g1',
          name: 'Porto Spring',
          currency: 'EUR',
          icon: '',
          color: 1,
          simplifyDebts: true,
        ),
      );
      await pumpEventQueue();

      expect(push.requestPermissionCalls, 1);
      expect(
        await db.localMetaDao.get(LocalMetaKeys.pushPromptRequested),
        'true',
      );

      await repository.createGroup(
        const api.CreateGroupRequest(
          id: 'g2',
          name: 'Second Group',
          currency: 'EUR',
          icon: '',
          color: 1,
          simplifyDebts: true,
        ),
      );
      await pumpEventQueue();
      expect(push.requestPermissionCalls, 1);
    });

    test(
      'requests permission once after first join via invite accept',
      () async {
        final fakeApi = FakeApi()
          ..enqueueResult('acceptInvite', _acceptResponse())
          ..enqueueResult('acceptInvite', _acceptResponse(groupId: 'g-join-2'));
        final repository = InviteFlowRepository(
          api: fakeApi,
          db: db,
          permissionGate: gate(),
        );

        await repository.accept('synthetic-invite-token');
        await pumpEventQueue();

        expect(push.requestPermissionCalls, 1);
        expect(
          await db.localMetaDao.get(LocalMetaKeys.pushPromptRequested),
          'true',
        );

        await repository.accept('synthetic-invite-token-2');
        await pumpEventQueue();
        expect(push.requestPermissionCalls, 1);
      },
    );

    test('does not prompt on cold start and persists denied status', () async {
      push.requestPermissionResult = PushPermissionStatus.denied;
      expect(
        await db.localMetaDao.get(LocalMetaKeys.pushPromptRequested),
        isNull,
      );
      expect(push.requestPermissionCalls, 0);

      final result = await gate().maybeRequestAfterFirstGroup();
      expect(result, PushPermissionStatus.denied);
      expect(push.requestPermissionCalls, 1);
      expect(
        await db.localMetaDao.get(LocalMetaKeys.pushPromptRequested),
        'true',
      );

      expect(await gate().maybeRequestAfterFirstGroup(), isNull);
      expect(push.requestPermissionCalls, 1);
    });

    test('does not request or persist while signed out', () async {
      signedIn = false;
      expect(await gate().maybeRequestAfterFirstGroup(), isNull);
      expect(push.requestPermissionCalls, 0);
      expect(
        await db.localMetaDao.get(LocalMetaKeys.pushPromptRequested),
        isNull,
      );
    });

    test('concurrent first-group calls request permission only once', () async {
      final gateInstance = gate();
      final results = await Future.wait(<Future<PushPermissionStatus?>>[
        gateInstance.maybeRequestAfterFirstGroup(),
        gateInstance.maybeRequestAfterFirstGroup(),
        gateInstance.maybeRequestAfterFirstGroup(),
      ]);
      expect(results, everyElement(PushPermissionStatus.granted));
      expect(push.requestPermissionCalls, 1);
      expect(
        await db.localMetaDao.get(LocalMetaKeys.pushPromptRequested),
        'true',
      );
    });

    test('failed join does not request permission', () async {
      final fakeApi = FakeApi()
        ..enqueueError('acceptInvite', const api.NetworkFailure());
      final repository = InviteFlowRepository(
        api: fakeApi,
        db: db,
        permissionGate: gate(),
      );

      await expectLater(
        repository.accept('synthetic-invite-token'),
        throwsA(isA<InviteNetworkException>()),
      );
      await pumpEventQueue();
      expect(push.requestPermissionCalls, 0);
      expect(
        await db.localMetaDao.get(LocalMetaKeys.pushPromptRequested),
        isNull,
      );
    });
  });
}
