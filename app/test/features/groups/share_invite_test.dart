import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/api/api.dart' show ApiClient, NetworkFailure;
import 'package:teilo/core/api/models/models.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/sync/sync_state.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/groups/data/invites_repository.dart';
import 'package:teilo/features/groups/presentation/share_invite_sheet.dart';

import '../../core/database/database_test_utils.dart';
import '../../support/fake_api.dart';
import '../../support/fake_clock.dart';
import '../../support/golden.dart';
import '../../support/pump.dart';

class FakeClipboardWriter implements ClipboardWriter {
  final List<String> writes = <String>[];

  @override
  Future<void> writeText(String text) async {
    writes.add(text);
  }
}

class FakeShareLinkSharer implements ShareLinkSharer {
  final List<({String url, String? title})> shares =
      <({String url, String? title})>[];

  @override
  Future<void> shareLink({required String url, String? title}) async {
    shares.add((url: url, title: title));
  }
}

class ThrowingClipboardWriter implements ClipboardWriter {
  @override
  Future<void> writeText(String text) async {
    throw StateError('clipboard unavailable');
  }
}

class ThrowingShareLinkSharer implements ShareLinkSharer {
  @override
  Future<void> shareLink({required String url, String? title}) async {
    throw StateError('share unavailable');
  }
}

ProviderContainer _container({
  required AppDatabase db,
  required FakeClock clock,
  required ApiClient api,
}) {
  return ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      syncUserIdProvider.overrideWith((ref) => 'user-1'),
      syncClockProvider.overrideWithValue(clock),
      syncApiClientProvider.overrideWithValue(api),
    ],
  );
}

Future<void> _pumpShareSheet(
  WidgetTester tester, {
  required AppDatabase db,
  required FakeApi api,
  required FakeClock clock,
  String groupId = 'g-eur',
  String groupName = 'Lisbon Weekend',
  String icon = 'plane',
  int color = 0,
  InviteLink? initialLink,
  FakeClipboardWriter? clipboard,
  FakeShareLinkSharer? sharer,
  ValueChanged<bool>? onCopiedChanged,
  bool reducedMotion = false,
}) async {
  final container = ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      syncUserIdProvider.overrideWith((ref) => 'user-1'),
      syncClockProvider.overrideWithValue(clock),
      syncControllerProvider.overrideWith(
        () => _NoopSyncController(const SyncState()),
      ),
      syncApiClientProvider.overrideWithValue(api),
      clipboardWriterProvider.overrideWithValue(
        clipboard ?? FakeClipboardWriter(),
      ),
      shareLinkSharerProvider.overrideWithValue(
        sharer ?? FakeShareLinkSharer(),
      ),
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
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: TeiloTestHost(
        reducedMotion: reducedMotion,
        child: Scaffold(
          backgroundColor: TeiloColors.graphite,
          body: ShareInviteSheet(
            groupId: groupId,
            groupName: groupName,
            icon: icon,
            color: color,
            initialLink: initialLink,
            onCopiedChanged: onCopiedChanged,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

class _NoopSyncController extends SyncController {
  new(this.initial);
  final SyncState initial;

  @override
  SyncState build() => initial;

  @override
  Future<void> kick() async {}

  @override
  Future<void> syncNow() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final clock = FakeClock(initialTime: DateTime.utc(2026, 12, 19, 12));
  final now = clock.now();

  group('InvitesRepository', () {
    test('createLink persists metadata and URL with idempotency key', () async {
      final db = openTestDatabase();
      addTearDown(db.close);
      final api = FakeApi()
        ..enqueueResult(
          'createInvite',
          InviteCreateResponse(
            id: 'inv-1',
            token: 'secret-token-xyz',
            url: 'https://teilo.example.com/join/secret-token-xyz',
            expiresAt: now.add(const Duration(days: 7)),
            maxUses: 10,
            uses: 0,
          ),
        );
      final container = _container(db: db, clock: clock, api: api);
      addTearDown(container.dispose);
      final repository = container.read(invitesRepositoryProvider);

      final link = await repository.createLink('g-eur');
      expect(link.id, 'inv-1');
      expect(link.url, 'https://teilo.example.com/join/secret-token-xyz');
      expect(link.maxUses, 10);
      expect(link.uses, 0);
      expect(link.createdAt, now);
      expect(link.revoked, isFalse);
      expect(link.isActiveAt(now), isTrue);

      final call = api.calls.single;
      expect(call.operation, 'createInvite');
      expect(call.method, 'POST');
      expect(call.path, '/v1/groups/g-eur/invites');
      expect(call.idempotencyKey, isNotNull);
      expect(call.idempotencyKey, isNotEmpty);
      expect(call.context, isNotNull);
      final body = call.body! as InviteCreateRequest;
      expect(body.expiresInDays, 7);
      expect(body.maxUses, 10);

      final rows = await db.select(db.localInvites).get();
      expect(rows, hasLength(1));
      expect(rows.single.id, 'inv-1');
      expect(rows.single.groupId, 'g-eur');
      expect(rows.single.url, link.url);
      expect(rows.single.revoked, isFalse);
    });

    test('persists cached invite URL across repository restart', () async {
      final db = openTestDatabase();
      addTearDown(db.close);
      final api = FakeApi()
        ..enqueueResult(
          'createInvite',
          InviteCreateResponse(
            id: 'inv-1',
            token: 'secret-token-xyz',
            url: 'https://teilo.example.com/join/secret-token-xyz',
            expiresAt: now.add(const Duration(days: 7)),
            maxUses: 10,
            uses: 0,
          ),
        );
      var container = _container(db: db, clock: clock, api: api);
      await container.read(invitesRepositoryProvider).createLink('g-eur');
      container.dispose();

      final restartApi = FakeApi();
      container = _container(db: db, clock: clock, api: restartApi);
      addTearDown(container.dispose);
      final links = await container
          .read(invitesRepositoryProvider)
          .cachedActive('g-eur');
      expect(links, hasLength(1));
      expect(links.single.id, 'inv-1');
      expect(
        links.single.url,
        'https://teilo.example.com/join/secret-token-xyz',
      );
      expect(restartApi.calls, isEmpty);
    });

    test(
      'authoritative list retains active local URL and prunes the rest',
      () async {
        final db = openTestDatabase();
        addTearDown(db.close);

        Future<void> seedCached(
          String id, {
          required DateTime expiresAt,
          String? url = 'https://cached.example.com/join/old',
          bool revoked = false,
        }) {
          return db.localInvitesDao.upsert(
            LocalInvitesCompanion.insert(
              id: id,
              groupId: 'g-eur',
              url: Value(url),
              expiresAt: expiresAt,
              maxUses: 10,
              uses: 0,
              createdAt: now.subtract(const Duration(days: 2)),
              revoked: Value(revoked),
            ),
          );
        }

        await seedCached(
          'inv-active',
          url: 'https://local.example.com/join/active',
          expiresAt: now.add(const Duration(days: 7)),
        );
        await seedCached(
          'inv-revoked-elsewhere',
          expiresAt: now.add(const Duration(days: 7)),
        );
        await seedCached(
          'inv-expired-elsewhere',
          expiresAt: now.add(const Duration(days: 7)),
        );
        await seedCached(
          'inv-missing',
          expiresAt: now.add(const Duration(days: 7)),
        );

        final api = FakeApi()
          ..enqueueResult(
            'listInvites',
            InviteListResponse(
              invites: <InviteListItem>[
                InviteListItem(
                  id: 'inv-active',
                  expiresAt: now.add(const Duration(days: 5)),
                  maxUses: 10,
                  uses: 2,
                  createdAt: now.subtract(const Duration(days: 2)),
                ),
                InviteListItem(
                  id: 'inv-other',
                  expiresAt: now.add(const Duration(days: 7)),
                  maxUses: 10,
                  uses: 0,
                  createdAt: now.subtract(const Duration(days: 1)),
                ),
                InviteListItem(
                  id: 'inv-expired-elsewhere',
                  expiresAt: now.subtract(const Duration(minutes: 1)),
                  maxUses: 10,
                  uses: 0,
                  createdAt: now.subtract(const Duration(days: 3)),
                ),
              ],
            ),
          );
        final container = _container(db: db, clock: clock, api: api);
        addTearDown(container.dispose);
        final repository = container.read(invitesRepositoryProvider);

        final links = await repository.listActive('g-eur');
        expect(links.map((link) => link.id).toList(), <String>[
          'inv-other',
          'inv-active',
        ]);
        final active = links.firstWhere((link) => link.id == 'inv-active');
        expect(active.url, 'https://local.example.com/join/active');
        expect(active.uses, 2);
        expect(active.expiresAt, now.add(const Duration(days: 5)));
        final other = links.firstWhere((link) => link.id == 'inv-other');
        expect(other.url, isNull);
        expect(other.hasLocalUrl, isFalse);

        final rows = await db.select(db.localInvites).get();
        final byId = {for (final row in rows) row.id: row};
        expect(
          byId['inv-active']!.url,
          'https://local.example.com/join/active',
        );
        expect(byId['inv-active']!.revoked, isFalse);
        expect(byId['inv-active']!.uses, 2);
        expect(byId['inv-other']!.url, isNull);
        expect(byId['inv-other']!.revoked, isFalse);
        for (final id in <String>[
          'inv-revoked-elsewhere',
          'inv-expired-elsewhere',
          'inv-missing',
        ]) {
          expect(byId[id]!.revoked, isTrue, reason: id);
          expect(byId[id]!.url, isNull, reason: id);
        }

        final cached = await repository.cachedActive('g-eur');
        expect(cached.map((link) => link.id).toList(), <String>[
          'inv-other',
          'inv-active',
        ]);
      },
    );

    test(
      'listActive throws on network failure and keeps cache intact',
      () async {
        final db = openTestDatabase();
        addTearDown(db.close);
        await db.localInvitesDao.upsert(
          LocalInvitesCompanion.insert(
            id: 'inv-cached',
            groupId: 'g-eur',
            url: const Value('https://local.example.com/join/cached'),
            expiresAt: now.add(const Duration(days: 7)),
            maxUses: 10,
            uses: 0,
            createdAt: now,
          ),
        );
        final api = FakeApi()
          ..enqueueError('listInvites', const NetworkFailure());
        final container = _container(db: db, clock: clock, api: api);
        addTearDown(container.dispose);

        await expectLater(
          container.read(invitesRepositoryProvider).listActive('g-eur'),
          throwsA(isA<NetworkFailure>()),
        );
        final cached = await container
            .read(invitesRepositoryProvider)
            .cachedActive('g-eur');
        expect(cached, hasLength(1));
        expect(cached.single.url, 'https://local.example.com/join/cached');
      },
    );

    test('revokeLink calls API and clears cached URL', () async {
      final db = openTestDatabase();
      addTearDown(db.close);
      await db.localInvitesDao.upsert(
        LocalInvitesCompanion.insert(
          id: 'inv-1',
          groupId: 'g-eur',
          url: const Value('https://local.example.com/join/1'),
          expiresAt: now.add(const Duration(days: 7)),
          maxUses: 10,
          uses: 0,
          createdAt: now,
        ),
      );
      final api = FakeApi()..enqueue('revokeInvite');
      final container = _container(db: db, clock: clock, api: api);
      addTearDown(container.dispose);
      final repository = container.read(invitesRepositoryProvider);

      await repository.revokeLink('g-eur', 'inv-1');
      final call = api.calls.single;
      expect(call.operation, 'revokeInvite');
      expect(call.method, 'DELETE');
      expect(call.path, '/v1/groups/g-eur/invites/inv-1');
      expect(call.idempotencyKey, isNotEmpty);
      expect(call.context, isNotNull);

      final row = await db.localInvitesDao.getById('inv-1');
      expect(row!.revoked, isTrue);
      expect(row.url, isNull);
      expect(await repository.cachedActive('g-eur'), isEmpty);
    });

    test('createLink offline fails without caching a row', () async {
      final db = openTestDatabase();
      addTearDown(db.close);
      final api = FakeApi()
        ..enqueueError('createInvite', const NetworkFailure());
      final container = _container(db: db, clock: clock, api: api);
      addTearDown(container.dispose);

      await expectLater(
        container.read(invitesRepositoryProvider).createLink('g-eur'),
        throwsA(isA<NetworkFailure>()),
      );
      expect(await db.select(db.localInvites).get(), isEmpty);
    });

    test('cachedActive excludes expired and revoked rows', () async {
      final db = openTestDatabase();
      addTearDown(db.close);
      for (final entry in <({String id, DateTime expiresAt, bool revoked})>[
        (
          id: 'inv-future',
          expiresAt: now.add(const Duration(days: 2)),
          revoked: false,
        ),
        (
          id: 'inv-expired',
          expiresAt: now.subtract(const Duration(minutes: 1)),
          revoked: false,
        ),
        (
          id: 'inv-revoked',
          expiresAt: now.add(const Duration(days: 2)),
          revoked: true,
        ),
      ]) {
        await db.localInvitesDao.upsert(
          LocalInvitesCompanion.insert(
            id: entry.id,
            groupId: 'g-eur',
            url: Value('https://local.example.com/join/${entry.id}'),
            expiresAt: entry.expiresAt,
            maxUses: 10,
            uses: 0,
            createdAt: now,
            revoked: Value(entry.revoked),
          ),
        );
      }
      final container = _container(db: db, clock: clock, api: FakeApi());
      addTearDown(container.dispose);
      final links = await container
          .read(invitesRepositoryProvider)
          .cachedActive('g-eur');
      expect(links.map((link) => link.id).toList(), <String>['inv-future']);
    });
  });

  group('ShareInviteSheet', () {
    testWidgets(
      'creates a link when none active and supports copy and share labels',
      (tester) async {
        final db = openTestDatabase();
        addTearDown(db.close);
        final api = FakeApi()
          ..enqueueResult('listInvites', const InviteListResponse(invites: []))
          ..enqueueResult(
            'createInvite',
            InviteCreateResponse(
              id: 'inv-1',
              token: 'secret-token-xyz',
              url: 'https://teilo.example.com/join/secret-token-xyz',
              expiresAt: now.add(const Duration(days: 7)),
              maxUses: 10,
              uses: 0,
            ),
          );
        final clipboard = FakeClipboardWriter();
        final sharer = FakeShareLinkSharer();
        final copiedEvents = <bool>[];
        await _pumpShareSheet(
          tester,
          db: db,
          api: api,
          clock: clock,
          clipboard: clipboard,
          sharer: sharer,
          onCopiedChanged: copiedEvents.add,
          reducedMotion: true,
        );

        expect(find.text('Invite to group'), findsOneWidget);
        expect(find.text('Lisbon Weekend'), findsOneWidget);
        expect(find.text('INVITE LINK'), findsOneWidget);
        expect(find.text('EXPIRES IN 7 DAYS · 0 OF 10 USES'), findsOneWidget);
        expect(
          find.text('https://teilo.example.com/join/secret-token-xyz'),
          findsOneWidget,
        );

        expect(api.calls.map((call) => call.operation).toList(), <String>[
          'listInvites',
          'createInvite',
        ]);
        await tester.tap(find.byKey(const Key('share-invite-copy')));
        await tester.pump();
        expect(clipboard.writes, <String>[
          'https://teilo.example.com/join/secret-token-xyz',
        ]);
        expect(find.text('LINK COPIED'), findsOneWidget);
        expect(copiedEvents, <bool>[true]);

        await tester.tap(find.byKey(const Key('share-invite-share')));
        await tester.pump();
        expect(sharer.shares, hasLength(1));
        expect(
          sharer.shares.single.url,
          'https://teilo.example.com/join/secret-token-xyz',
        );
        expect(sharer.shares.single.title, 'Lisbon Weekend');
      },
    );

    testWidgets('reuses an active local link after server refresh', (
      tester,
    ) async {
      final db = openTestDatabase();
      addTearDown(db.close);
      await db.localInvitesDao.upsert(
        LocalInvitesCompanion.insert(
          id: 'inv-local',
          groupId: 'g-eur',
          url: const Value('https://local.example.com/join/active'),
          expiresAt: now.add(const Duration(days: 5)),
          maxUses: 10,
          uses: 1,
          createdAt: now.subtract(const Duration(days: 2)),
        ),
      );
      final api = FakeApi()
        ..enqueueResult(
          'listInvites',
          InviteListResponse(
            invites: <InviteListItem>[
              InviteListItem(
                id: 'inv-local',
                expiresAt: now.add(const Duration(days: 5)),
                maxUses: 10,
                uses: 1,
                createdAt: now.subtract(const Duration(days: 2)),
              ),
            ],
          ),
        );
      await _pumpShareSheet(
        tester,
        db: db,
        api: api,
        clock: clock,
        reducedMotion: true,
      );

      expect(api.calls.map((call) => call.operation).toList(), <String>[
        'listInvites',
      ]);
      expect(
        find.text('https://local.example.com/join/active'),
        findsOneWidget,
      );
      expect(find.text('EXPIRES IN 5 DAYS · 1 OF 10 USES'), findsOneWidget);
      expect(find.byKey(const Key('share-invite-copy')), findsOneWidget);
    });

    testWidgets(
      'a link revoked elsewhere is never copyable and a new link is created',
      (tester) async {
        final db = openTestDatabase();
        addTearDown(db.close);
        await db.localInvitesDao.upsert(
          LocalInvitesCompanion.insert(
            id: 'inv-old',
            groupId: 'g-eur',
            url: const Value('https://local.example.com/join/revoked'),
            expiresAt: now.add(const Duration(days: 7)),
            maxUses: 10,
            uses: 0,
            createdAt: now.subtract(const Duration(days: 1)),
          ),
        );
        final api = FakeApi()
          ..enqueueResult('listInvites', const InviteListResponse(invites: []))
          ..enqueueResult(
            'createInvite',
            InviteCreateResponse(
              id: 'inv-new',
              token: 'new-token',
              url: 'https://teilo.example.com/join/new-token',
              expiresAt: now.add(const Duration(days: 7)),
              maxUses: 10,
              uses: 0,
            ),
          );
        await _pumpShareSheet(
          tester,
          db: db,
          api: api,
          clock: clock,
          reducedMotion: true,
        );

        expect(
          find.text('https://local.example.com/join/revoked'),
          findsNothing,
        );
        expect(
          find.text('https://teilo.example.com/join/new-token'),
          findsOneWidget,
        );
        expect(api.calls.map((call) => call.operation).toList(), <String>[
          'listInvites',
          'createInvite',
        ]);
        final oldRow = await db.localInvitesDao.getById('inv-old');
        expect(oldRow!.revoked, isTrue);
        expect(oldRow.url, isNull);
      },
    );

    testWidgets(
      'active link created elsewhere shows metadata without copyable URL',
      (tester) async {
        final db = openTestDatabase();
        addTearDown(db.close);
        final api = FakeApi()
          ..enqueueResult(
            'listInvites',
            InviteListResponse(
              invites: <InviteListItem>[
                InviteListItem(
                  id: 'inv-other',
                  expiresAt: now.add(const Duration(days: 7)),
                  maxUses: 10,
                  uses: 0,
                  createdAt: now,
                ),
              ],
            ),
          );
        await _pumpShareSheet(
          tester,
          db: db,
          api: api,
          clock: clock,
          reducedMotion: true,
        );

        expect(api.calls.map((call) => call.operation).toList(), <String>[
          'listInvites',
        ]);
        expect(find.text('CREATED ON ANOTHER DEVICE'), findsOneWidget);
        expect(
          find.text(
            "This link was created on another device, so its URL isn't "
            'available here.',
          ),
          findsOneWidget,
        );
        expect(find.byKey(const Key('share-invite-copy')), findsNothing);
        expect(find.byKey(const Key('share-invite-share')), findsNothing);
      },
    );

    testWidgets('offline creation failure shows error notice', (tester) async {
      final db = openTestDatabase();
      addTearDown(db.close);
      final api = FakeApi()
        ..enqueueError('listInvites', const NetworkFailure())
        ..enqueueError('createInvite', const NetworkFailure());
      await _pumpShareSheet(
        tester,
        db: db,
        api: api,
        clock: clock,
        reducedMotion: true,
      );

      expect(find.byKey(const Key('share-invite-error')), findsOneWidget);
      expect(
        find.text(
          "Couldn't create an invite link. Check your connection and try "
          'again.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('share-invite-copy')), findsNothing);
      expect(find.byKey(const Key('share-invite-retry')), findsOneWidget);

      await tester.tap(find.text('OK'));
      await tester.pump();
      expect(find.byKey(const Key('share-invite-error')), findsNothing);
      expect(find.byKey(const Key('share-invite-retry')), findsOneWidget);
    });

    testWidgets('copy and share failures show notices and keep the link', (
      tester,
    ) async {
      final db = openTestDatabase();
      addTearDown(db.close);
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          syncUserIdProvider.overrideWith((ref) => 'user-1'),
          syncClockProvider.overrideWithValue(clock),
          syncControllerProvider.overrideWith(
            () => _NoopSyncController(const SyncState()),
          ),
          syncApiClientProvider.overrideWithValue(FakeApi()),
          clipboardWriterProvider.overrideWithValue(ThrowingClipboardWriter()),
          shareLinkSharerProvider.overrideWithValue(ThrowingShareLinkSharer()),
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
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: TeiloTestHost(
            reducedMotion: true,
            child: Scaffold(
              body: ShareInviteSheet(
                groupId: 'g-eur',
                groupName: 'Lisbon Weekend',
                initialLink: InviteLink(
                  id: 'inv-local',
                  groupId: 'g-eur',
                  url: 'https://teilo.example.com/join/secret-token-local',
                  expiresAt: now.add(const Duration(days: 7)),
                  maxUses: 10,
                  uses: 0,
                  createdAt: now,
                  revoked: false,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('share-invite-copy')));
      await tester.pump();
      expect(find.text("Couldn't copy the link. Try again."), findsOneWidget);
      expect(find.byKey(const Key('share-invite-copy')), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pump();
      expect(find.byKey(const Key('share-invite-error')), findsNothing);

      await tester.tap(find.byKey(const Key('share-invite-share')));
      await tester.pump();
      expect(find.text("Couldn't open sharing. Try again."), findsOneWidget);
      expect(find.byKey(const Key('share-invite-copy')), findsOneWidget);
    });

    testWidgets('Cancel, scrim and system back dismiss the sheet once', (
      tester,
    ) async {
      final db = openTestDatabase();
      addTearDown(db.close);
      final link = InviteLink(
        id: 'inv-close',
        groupId: 'g-eur',
        url: 'https://teilo.app/join/close-check',
        expiresAt: now.add(const Duration(days: 7)),
        maxUses: 10,
        uses: 0,
        createdAt: now,
        revoked: false,
      );
      final api = FakeApi();
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          syncUserIdProvider.overrideWith((ref) => 'user-1'),
          syncClockProvider.overrideWithValue(clock),
          syncControllerProvider.overrideWith(
            () => _NoopSyncController(const SyncState()),
          ),
          syncApiClientProvider.overrideWithValue(api),
          clipboardWriterProvider.overrideWithValue(FakeClipboardWriter()),
          shareLinkSharerProvider.overrideWithValue(FakeShareLinkSharer()),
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
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: TeiloTestHost(
            reducedMotion: true,
            child: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    key: const Key('open-share-sheet'),
                    onPressed: () => showShareInviteSheet(
                      context,
                      groupId: 'g-eur',
                      groupName: 'Lisbon Weekend',
                      initialLink: link,
                    ),
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      Future<void> openSheet() async {
        await tester.tap(find.byKey(const Key('open-share-sheet')));
        await tester.pumpAndSettle();
        expect(find.byType(ShareInviteSheet), findsOneWidget);
      }

      await openSheet();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(ShareInviteSheet), findsNothing);

      await openSheet();
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      expect(find.byType(ShareInviteSheet), findsNothing);

      await openSheet();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(ShareInviteSheet), findsNothing);
    });
  });

  group('Share invite goldens', () {
    final staticLink = InviteLink(
      id: 'inv-1',
      groupId: 'g-eur',
      url: 'https://teilo.app/join/lisbon-7d',
      expiresAt: now.add(const Duration(days: 7)),
      maxUses: 10,
      uses: 0,
      createdAt: now,
      revoked: false,
    );

    Widget host() {
      return ProviderScope(
        overrides: [syncClockProvider.overrideWithValue(clock)],
        child: Scaffold(
          backgroundColor: TeiloColors.graphite,
          body: ShareInviteSheet(
            groupId: 'g-eur',
            groupName: 'Lisbon Weekend',
            icon: 'plane',
            color: 0,
            initialLink: staticLink,
          ),
        ),
      );
    }

    goldenTest(
      'share_invite',
      (context) => host(),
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
