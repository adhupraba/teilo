import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/api/api.dart' show ApiClient;
import 'package:teilo/core/api/models/models.dart';
import 'package:teilo/core/database/app_database.dart'
    show AppDatabase, GroupsCompanion, ProfilesCompanion;
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/sync/group_snapshot_refresher.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/features/invites/data/invite_flow_repository.dart';
import 'package:teilo/features/invites/presentation/join_preview_screen.dart';

import '../../core/database/database_test_utils.dart';
import '../../support/pump.dart';

/// Synthetic invite token that must never appear in logs or visible UI.
const String secretInviteToken = 'secret-invite-token-9f3a';

/// Deterministic synthetic invite preview matching the mock-up Porto Spring
/// state (Bob invites; two active members; joining makes three).
InvitePreview fixtureInvitePreview({
  String groupId = 'g-porto',
  String groupName = 'Porto Spring',
  String currency = 'EUR',
  String inviterId = 'bob',
  String inviterName = 'Bob',
  int memberCount = 2,
  List<PublicProfile>? members,
}) {
  final inviter = fixturePublicProfile(id: inviterId, displayName: inviterName);
  final defaultMembers = <PublicProfile>[
    inviter,
    fixturePublicProfile(id: 'meera', displayName: 'Meera', avatarColor: 2),
  ];
  return InvitePreview(
    groupId: groupId,
    groupName: groupName,
    inviter: inviter,
    members: members ?? defaultMembers,
    memberCount: memberCount,
    currency: currency,
  );
}

/// Synthetic public profile for invite fixtures.
PublicProfile fixturePublicProfile({
  required String id,
  required String displayName,
  int avatarColor = 0,
}) {
  return PublicProfile(
    id: id,
    displayName: displayName,
    avatarColor: avatarColor,
    locale: 'en',
    version: 1,
    createdAt: DateTime.utc(2026, 12),
    updatedAt: DateTime.utc(2026, 12),
  );
}

/// Synthetic membership accepted by `acceptInvite`.
InviteAcceptResponse fixtureAcceptResponse({
  String groupId = 'g-porto',
  String userId = 'user-1',
}) {
  return InviteAcceptResponse(
    groupId: groupId,
    membership: GroupMember(
      groupId: groupId,
      userId: userId,
      role: 'member',
      muted: false,
      joinedAt: DateTime.utc(2026, 12, 19, 12),
      leftAt: null,
      version: 1,
      updatedAt: DateTime.utc(2026, 12, 19, 12),
    ),
  );
}

/// Synthetic snapshot returned when joining an unknown group.
SnapshotResponse fixtureJoinSnapshot({
  String groupId = 'g-porto',
  String groupName = 'Porto Spring',
  String currency = 'EUR',
  String ownerId = 'bob',
  List<String>? memberIds,
  List<Expense> expenses = const <Expense>[],
}) {
  final members = memberIds ?? const <String>['bob', 'user-1'];
  final profiles = <PublicProfile>[
    fixturePublicProfile(id: 'bob', displayName: 'Bob'),
    fixturePublicProfile(id: 'meera', displayName: 'Meera', avatarColor: 2),
    fixturePublicProfile(id: 'user-1', displayName: 'Alice', avatarColor: 1),
  ];
  return SnapshotResponse(
    cursor: 1,
    group: GroupWithMemberships(
      id: groupId,
      name: groupName,
      currency: currency,
      icon: '',
      color: 1,
      simplifyDebts: true,
      createdBy: ownerId,
      version: 1,
      createdAt: DateTime.utc(2026, 12),
      updatedAt: DateTime.utc(2026, 12, 19, 12),
      memberships: <GroupMember>[
        for (final id in members)
          GroupMember(
            groupId: groupId,
            userId: id,
            role: id == ownerId ? 'owner' : 'member',
            muted: false,
            joinedAt: DateTime.utc(2026, 12),
            leftAt: null,
            version: 1,
            updatedAt: DateTime.utc(2026, 12, 19, 12),
          ),
      ],
    ),
    profiles: profiles,
    expenses: expenses,
    settlements: const <Settlement>[],
    comments: const <Comment>[],
    activity: const <Activity>[],
  );
}

/// Scriptable in-memory [InviteFlowRepository] for focused widget tests and
/// goldens.
class FakeInviteFlowRepository implements InviteFlowRepository {
  /// Creates a fake repository.
  new({
    this.previewResult,
    this.previewError,
    this.acceptResult,
    this.acceptError,
    this.onPreview,
    this.onAccept,
  });

  /// Preview returned by [preview] when [previewError] is null.
  InvitePreview? previewResult;

  /// Error thrown by [preview], when set.
  Exception? previewError;

  /// Accept response returned by [accept] when [acceptError] is null.
  InviteAcceptResponse? acceptResult;

  /// Error thrown by [accept], when set.
  Exception? acceptError;

  /// Optional async preview hook overriding result/error.
  Future<InvitePreview> Function(String token)? onPreview;

  /// Optional async accept hook overriding result/error.
  Future<InviteAcceptResponse> Function(String token)? onAccept;

  /// Tokens passed to [preview] in order.
  final List<String> previewTokens = <String>[];

  /// Tokens passed to [accept] in order.
  final List<String> acceptTokens = <String>[];

  @override
  Future<InvitePreview> preview(String token) {
    previewTokens.add(token);
    final hook = onPreview;
    if (hook != null) {
      return hook(token);
    }
    final error = previewError;
    if (error != null) {
      return Future<InvitePreview>.error(error);
    }
    return Future<InvitePreview>.syncValue(
      previewResult ?? fixtureInvitePreview(),
    );
  }

  @override
  Future<InviteAcceptResponse> accept(String token) {
    acceptTokens.add(token);
    final hook = onAccept;
    if (hook != null) {
      return hook(token);
    }
    final error = acceptError;
    if (error != null) {
      return Future<InviteAcceptResponse>.error(error);
    }
    return Future<InviteAcceptResponse>.syncValue(
      acceptResult ?? fixtureAcceptResponse(),
    );
  }
}

/// Scriptable [GroupSnapshotRefresher] used by join tests.
class RecordingSnapshotRefresher implements GroupSnapshotRefresher {
  /// Creates a refresher with an optional [handler].
  new({this.handler});

  /// Group ids passed to [refresh] in order.
  final List<String> calls = <String>[];

  /// Handler invoked for each refresh; no-op when null.
  Future<void> Function(String groupId)? handler;

  @override
  Future<void> refresh(String groupId) async {
    calls.add(groupId);
    final current = handler;
    if (current != null) {
      await current(groupId);
    }
  }
}

/// Opens a fresh in-memory database closed at test teardown.
AppDatabase openInviteTestDb() {
  final db = openTestDatabase();
  addTearDown(db.close);
  return db;
}

/// Seeds the signed-in profile and a known group for join tests.
Future<void> seedKnownJoinGroup(
  AppDatabase db, {
  String groupId = 'g-porto',
  String groupName = 'Porto Spring',
  String userId = 'user-1',
}) async {
  await db.profilesDao.upsertProfile(
    ProfilesCompanion.insert(
      id: userId,
      email: 'alice@example.com',
      displayName: 'Alice',
      avatarColor: 1,
      locale: 'en',
      notificationPrefs: '{}',
      serverVersion: 1,
      updatedAt: DateTime.utc(2026, 12, 19),
    ),
  );
  await db.groupsDao.upsertGroup(
    GroupsCompanion.insert(
      id: groupId,
      name: groupName,
      currency: 'EUR',
      icon: '',
      color: 1,
      simplifyDebts: const Value(true),
      createdBy: 'bob',
      serverVersion: 1,
      updatedAt: DateTime.utc(2026, 12, 19),
      deleted: const Value(false),
    ),
  );
}

/// Pumps [JoinPreviewScreen] with standard provider overrides.
Future<ProviderContainer> pumpJoinPreviewScreen(
  WidgetTester tester, {
  required AppDatabase db,
  InviteFlowRepository? repository,
  ApiClient? apiClient,
  RecordingSnapshotRefresher? snapshotRefresher,
  String signedInEmail = 'alice@example.com',
  String token = secretInviteToken,
  TargetPlatform platform = TargetPlatform.iOS,
  bool reducedMotion = false,
  double textScale = 1,
  bool settle = true,
}) async {
  final repo =
      repository ??
      FakeInviteFlowRepository(previewResult: fixtureInvitePreview());
  final refresher = snapshotRefresher ?? RecordingSnapshotRefresher();
  final container = ProviderContainer(
    overrides: <Override>[
      appDatabaseProvider.overrideWithValue(db),
      inviteFlowRepositoryProvider.overrideWithValue(repo),
      inviteSignedInEmailProvider.overrideWith((ref) async => signedInEmail),
      syncUserIdProvider.overrideWith((ref) => 'user-1'),
      groupSnapshotRefresherProvider.overrideWithValue(refresher),
    ],
  );
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.idle();
    container.dispose();
    await tester.idle();
    await tester.pump(const Duration(milliseconds: 1));
    await tester.idle();
  });
  debugDefaultTargetPlatformOverride = platform;
  addTearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: TeiloTestHost(
        platform: platform,
        textScale: textScale,
        reducedMotion: reducedMotion,
        child: JoinPreviewScreen(token: token),
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
  return container;
}

/// Pumps [JoinPreviewScreen] with a mutable token notifier so tests can
/// exercise `didUpdateWidget` token changes without replacing the State.
Future<({ProviderContainer container, ValueNotifier<String> token})>
pumpSwitchableJoinPreviewScreen(
  WidgetTester tester, {
  required AppDatabase db,
  required InviteFlowRepository repository,
  RecordingSnapshotRefresher? snapshotRefresher,
  String initialToken = secretInviteToken,
  String signedInEmail = 'alice@example.com',
  TargetPlatform platform = TargetPlatform.iOS,
  bool reducedMotion = false,
  double textScale = 1,
  bool settle = true,
}) async {
  final token = ValueNotifier<String>(initialToken);
  addTearDown(token.dispose);
  final refresher = snapshotRefresher ?? RecordingSnapshotRefresher();
  final container = ProviderContainer(
    overrides: <Override>[
      appDatabaseProvider.overrideWithValue(db),
      inviteFlowRepositoryProvider.overrideWithValue(repository),
      inviteSignedInEmailProvider.overrideWith((ref) async => signedInEmail),
      syncUserIdProvider.overrideWith((ref) => 'user-1'),
      groupSnapshotRefresherProvider.overrideWithValue(refresher),
    ],
  );
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.idle();
    container.dispose();
    await tester.idle();
    await tester.pump(const Duration(milliseconds: 1));
    await tester.idle();
  });
  debugDefaultTargetPlatformOverride = platform;
  addTearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: TeiloTestHost(
        platform: platform,
        textScale: textScale,
        reducedMotion: reducedMotion,
        child: ValueListenableBuilder<String>(
          valueListenable: token,
          builder: (context, value, child) => JoinPreviewScreen(token: value),
        ),
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
  return (container: container, token: token);
}
