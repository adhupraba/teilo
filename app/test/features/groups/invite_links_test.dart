import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/api/api.dart' show ApiClient, NetworkFailure;
import 'package:teilo/core/api/models/models.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/features/groups/data/invites_repository.dart';
import 'package:teilo/features/groups/presentation/members_screen.dart';
import 'package:teilo/features/groups/presentation/share_invite_sheet.dart';
import 'package:teilo/features/groups/presentation/widgets/owner_rules.dart';

import '../../support/fake_api.dart';
import '../../support/pump.dart';
import 'groups_test_helpers.dart';

ProviderContainer _repoContainer({
  required AppDatabase db,
  required ApiClient api,
}) {
  return ProviderContainer(
    overrides: <Override>[
      appDatabaseProvider.overrideWithValue(db),
      syncUserIdProvider.overrideWith((ref) => 'user-1'),
      syncClockProvider.overrideWithValue(testGroupsClock()),
      syncApiClientProvider.overrideWithValue(api),
    ],
  );
}

Future<ProviderContainer> _pumpMembersInvites(
  WidgetTester tester, {
  required AppDatabase db,
  required CurrencyCatalog catalog,
  required ApiClient api,
  String groupId = 'g-eur',
  bool reducedMotion = false,
}) async {
  final container = ProviderContainer(
    overrides: <Override>[
      ...groupDetailOverrides(
        db: db,
        catalog: catalog,
        clock: testGroupsClock(),
        apiClient: api,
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
        child: MembersScreen(groupId: groupId),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

Future<void> _seedInviteGroup(AppDatabase db) async {
  await seedProfile(db, id: 'user-1', displayName: 'Alice');
  await seedProfile(db, id: 'bob', displayName: 'Bob');
  await seedGroup(db, id: 'g-eur', name: 'Lisbon Weekend');
  await seedMember(db, groupId: 'g-eur', userId: 'user-1', role: 'owner');
  await seedMember(db, groupId: 'g-eur', userId: 'bob');
}

Future<void> _seedLocalInvite(
  AppDatabase db, {
  required String id,
  String? url,
  DateTime? expiresAt,
  int maxUses = 10,
  int uses = 0,
  DateTime? createdAt,
  bool revoked = false,
}) {
  final now = testGroupsClock().now().toUtc();
  return db.localInvitesDao.upsert(
    LocalInvitesCompanion.insert(
      id: id,
      groupId: 'g-eur',
      url: Value(url),
      expiresAt: expiresAt ?? now.add(const Duration(days: 7)),
      maxUses: maxUses,
      uses: uses,
      createdAt: createdAt ?? now,
      revoked: Value(revoked),
    ),
  );
}

InviteListItem _item(
  String id, {
  required DateTime expiresAt,
  int maxUses = 10,
  int uses = 0,
  DateTime? createdAt,
}) {
  final now = testGroupsClock().now().toUtc();
  return InviteListItem(
    id: id,
    expiresAt: expiresAt,
    maxUses: maxUses,
    uses: uses,
    createdAt: createdAt ?? now.subtract(const Duration(days: 1)),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CurrencyCatalog catalog;
  setUpAll(() async {
    catalog = await CurrencyCatalog.fromAsset();
  });

  group('InvitesRepository metadata and secrecy', () {
    test(
      'server list merges metadata, prunes cached URLs and redacts toString',
      () async {
        final db = openGroupsTestDb();
        final now = testGroupsClock().now().toUtc();
        await _seedLocalInvite(
          db,
          id: 'inv-local',
          url: 'https://teilo.example.com/join/secret-local-token',
          createdAt: now.subtract(const Duration(days: 2)),
        );
        await _seedLocalInvite(
          db,
          id: 'inv-gone',
          url: 'https://teilo.example.com/join/secret-gone-token',
          createdAt: now.subtract(const Duration(days: 3)),
        );
        await _seedLocalInvite(
          db,
          id: 'inv-expired',
          url: 'https://teilo.example.com/join/secret-expired-token',
          createdAt: now.subtract(const Duration(days: 4)),
        );
        final api = FakeApi()
          ..enqueueResult(
            'listInvites',
            InviteListResponse(
              invites: <InviteListItem>[
                _item(
                  'inv-local',
                  expiresAt: now.add(const Duration(days: 5)),
                  uses: 1,
                  createdAt: now.subtract(const Duration(days: 2)),
                ),
                _item(
                  'inv-other',
                  expiresAt: now.add(const Duration(days: 7)),
                  createdAt: now.subtract(const Duration(days: 1)),
                ),
                _item(
                  'inv-expired',
                  expiresAt: now.subtract(const Duration(minutes: 1)),
                  createdAt: now.subtract(const Duration(days: 4)),
                ),
              ],
            ),
          );
        final container = _repoContainer(db: db, api: api);
        addTearDown(container.dispose);
        final links = await container
            .read(invitesRepositoryProvider)
            .listActive('g-eur');
        expect(links.map((link) => link.id).toList(), <String>[
          'inv-other',
          'inv-local',
        ]);
        final local = links.firstWhere((link) => link.id == 'inv-local');
        expect(local.url, 'https://teilo.example.com/join/secret-local-token');
        expect(local.uses, 1);
        expect(local.toString(), isNot(contains('secret-local-token')));
        expect(local.toString(), isNot(contains('https://')));
        final other = links.firstWhere((link) => link.id == 'inv-other');
        expect(other.url, isNull);
        expect(other.hasLocalUrl, isFalse);
        final gone = await db.localInvitesDao.getById('inv-gone');
        expect(gone!.revoked, isTrue);
        expect(gone.url, isNull);
        final rows = await db.select(db.localInvites).get();
        final byId = <String, LocalInvite>{for (final row in rows) row.id: row};
        expect(byId['inv-expired']!.revoked, isTrue);
        expect(byId['inv-expired']!.url, isNull);
      },
    );

    test(
      'create and revoke persist across restart and never log secrets',
      () async {
        final db = openGroupsTestDb();
        final previousDebugPrint = debugPrint;
        final logs = <String>[];
        debugPrint = (message, {wrapWidth}) {
          if (message != null) {
            logs.add(message);
          }
        };
        addTearDown(() {
          debugPrint = previousDebugPrint;
        });

        const token = 'secret-invite-token-xyz';
        const url = 'https://teilo.example.com/join/secret-invite-token-xyz';
        final now = testGroupsClock().now();
        final api = FakeApi()
          ..enqueueResult(
            'createInvite',
            InviteCreateResponse(
              id: 'inv-1',
              token: token,
              url: url,
              expiresAt: now.add(const Duration(days: 7)),
              maxUses: 10,
              uses: 0,
            ),
          );
        var container = _repoContainer(db: db, api: api);
        final link = await container
            .read(invitesRepositoryProvider)
            .createLink('g-eur');
        expect(link.id, 'inv-1');
        expect(link.url, url);
        container.dispose();

        final restartApi = FakeApi();
        container = _repoContainer(db: db, api: restartApi);
        addTearDown(container.dispose);
        final cached = await container
            .read(invitesRepositoryProvider)
            .cachedActive('g-eur');
        expect(cached, hasLength(1));
        expect(cached.single.url, url);
        expect(restartApi.calls, isEmpty);

        final revokeApi = FakeApi()..enqueue('revokeInvite');
        final revokeContainer = _repoContainer(db: db, api: revokeApi);
        addTearDown(revokeContainer.dispose);
        await revokeContainer
            .read(invitesRepositoryProvider)
            .revokeLink('g-eur', 'inv-1');
        final row = await db.localInvitesDao.getById('inv-1');
        expect(row!.revoked, isTrue);
        expect(row.url, isNull);
        expect(logs, isEmpty);
        expect(logs.join('\n'), isNot(contains(token)));
        expect(logs.join('\n'), isNot(contains(url)));
      },
    );
  });

  group('Members invite links', () {
    testWidgets(
      'shows local URL, cross-device metadata without URL and refreshes '
      'server list',
      (tester) async {
        final db = openGroupsTestDb();
        await _seedInviteGroup(db);
        final now = testGroupsClock().now().toUtc();
        await _seedLocalInvite(
          db,
          id: 'inv-local',
          url: 'https://teilo.example.com/join/secret-local-token',
          createdAt: now.subtract(const Duration(days: 1)),
        );
        await _seedLocalInvite(
          db,
          id: 'inv-old',
          url: 'https://teilo.example.com/join/secret-old-token',
        );
        final api = FakeApi()
          ..enqueueResult(
            'listInvites',
            InviteListResponse(
              invites: <InviteListItem>[
                _item(
                  'inv-local',
                  expiresAt: now.add(const Duration(days: 7)),
                  createdAt: now.subtract(const Duration(days: 1)),
                ),
                _item(
                  'inv-remote',
                  expiresAt: now.add(const Duration(days: 5)),
                  uses: 2,
                  createdAt: now.subtract(const Duration(days: 2)),
                ),
              ],
            ),
          );
        await _pumpMembersInvites(
          tester,
          db: db,
          catalog: catalog,
          api: api,
          reducedMotion: true,
        );
        expect(
          find.text('https://teilo.example.com/join/secret-local-token'),
          findsOneWidget,
        );
        expect(find.text('Created on another device'), findsOneWidget);
        expect(find.text('EXPIRES IN 7 DAYS · 0 OF 10 USES'), findsOneWidget);
        expect(find.text('EXPIRES IN 5 DAYS · 2 OF 10 USES'), findsOneWidget);
        expect(
          find.bySemanticsLabel(
            'Revoke invite link, Expires in 7 days · 0 of 10 uses',
          ),
          findsOneWidget,
        );
        expect(
          find.text('https://teilo.example.com/join/secret-old-token'),
          findsNothing,
        );
        expect(api.calls.map((call) => call.operation).toList(), <String>[
          'listInvites',
        ]);
        final oldRow = await db.localInvitesDao.getById('inv-old');
        expect(oldRow!.revoked, isTrue);
        expect(oldRow.url, isNull);
        final remoteRow = await db.localInvitesDao.getById('inv-remote');
        expect(remoteRow!.url, isNull);
        expect(remoteRow.revoked, isFalse);
      },
    );

    testWidgets(
      'active link created elsewhere shows metadata and create another mints '
      'a local copyable link',
      (tester) async {
        final db = openGroupsTestDb();
        await _seedInviteGroup(db);
        final now = testGroupsClock().now();
        final remoteItem = _item(
          'inv-remote',
          expiresAt: now.add(const Duration(days: 7)),
        );
        final api = FakeApi()
          ..enqueueResult(
            'listInvites',
            InviteListResponse(invites: <InviteListItem>[remoteItem]),
          )
          ..enqueueResult(
            'listInvites',
            InviteListResponse(invites: <InviteListItem>[remoteItem]),
          )
          ..enqueueResult(
            'createInvite',
            InviteCreateResponse(
              id: 'inv-new',
              token: 'secret-local-token',
              url: 'https://teilo.example.com/join/secret-local-token',
              expiresAt: now.add(const Duration(days: 7)),
              maxUses: 10,
              uses: 0,
            ),
          );
        await _pumpMembersInvites(
          tester,
          db: db,
          catalog: catalog,
          api: api,
          reducedMotion: true,
        );
        expect(find.text('Created on another device'), findsOneWidget);
        expect(
          find.byKey(const Key('members-create-another-invite')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const Key('members-create-another-invite')),
        );
        await tester.pumpAndSettle();
        expect(find.byType(ShareInviteSheet), findsOneWidget);
        expect(find.byKey(const Key('share-invite-copy')), findsOneWidget);
        expect(find.byKey(const Key('share-invite-share')), findsOneWidget);
        expect(
          find.text('https://teilo.example.com/join/secret-local-token'),
          findsWidgets,
        );
        expect(api.calls.map((call) => call.operation).toList(), <String>[
          'listInvites',
          'listInvites',
          'createInvite',
        ]);
        final createCall = api.calls.last;
        expect(createCall.idempotencyKey, isNotEmpty);
        expect(createCall.body, isA<InviteCreateRequest>());
      },
    );

    testWidgets(
      'empty state creates a link through share sheet and then shows create '
      'another',
      (tester) async {
        final db = openGroupsTestDb();
        await _seedInviteGroup(db);
        final now = testGroupsClock().now();
        final api = FakeApi()
          ..enqueueResult('listInvites', const InviteListResponse(invites: []))
          ..enqueueResult('listInvites', const InviteListResponse(invites: []))
          ..enqueueResult(
            'createInvite',
            InviteCreateResponse(
              id: 'inv-new',
              token: 'secret-new-token',
              url: 'https://teilo.example.com/join/secret-new-token',
              expiresAt: now.add(const Duration(days: 7)),
              maxUses: 10,
              uses: 0,
            ),
          );
        await _pumpMembersInvites(
          tester,
          db: db,
          catalog: catalog,
          api: api,
          reducedMotion: true,
        );
        expect(find.text('NO ACTIVE INVITE LINKS'), findsOneWidget);
        expect(find.byKey(const Key('members-create-invite')), findsOneWidget);

        await tester.tap(find.byKey(const Key('members-create-invite')));
        await tester.pumpAndSettle();
        expect(find.byType(ShareInviteSheet), findsOneWidget);
        expect(find.text('Invite to group'), findsOneWidget);
        expect(find.byKey(const Key('share-invite-url')), findsOneWidget);
        expect(
          find.text('https://teilo.example.com/join/secret-new-token'),
          findsWidgets,
        );
        expect(api.calls.map((call) => call.operation).toList(), <String>[
          'listInvites',
          'listInvites',
          'createInvite',
        ]);
        final createCall = api.calls.last;
        expect(createCall.idempotencyKey, isNotEmpty);
        expect(createCall.body, isA<InviteCreateRequest>());
        final requestBody = createCall.body! as InviteCreateRequest;
        expect(requestBody.expiresInDays, 7);
        expect(requestBody.maxUses, 10);

        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(find.byType(ShareInviteSheet), findsNothing);
        expect(
          find.byKey(const Key('members-create-another-invite')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('members-create-invite')), findsNothing);
        expect(
          find.text('https://teilo.example.com/join/secret-new-token'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'create another mints a fresh link even when a local active link exists',
      (tester) async {
        final db = openGroupsTestDb();
        await _seedInviteGroup(db);
        final now = testGroupsClock().now();
        const url = 'https://teilo.example.com/join/secret-reuse-token';
        await _seedLocalInvite(db, id: 'inv-local', url: url);
        final item = _item(
          'inv-local',
          expiresAt: now.add(const Duration(days: 7)),
        );
        final api = FakeApi()
          ..enqueueResult(
            'listInvites',
            InviteListResponse(invites: <InviteListItem>[item]),
          )
          ..enqueueResult(
            'listInvites',
            InviteListResponse(invites: <InviteListItem>[item]),
          )
          ..enqueueResult(
            'createInvite',
            InviteCreateResponse(
              id: 'inv-fresh',
              token: 'secret-fresh-token',
              url: 'https://teilo.example.com/join/secret-fresh-token',
              expiresAt: now.add(const Duration(days: 7)),
              maxUses: 10,
              uses: 0,
            ),
          );
        await _pumpMembersInvites(
          tester,
          db: db,
          catalog: catalog,
          api: api,
          reducedMotion: true,
        );
        expect(find.text(url), findsOneWidget);
        await tester.tap(
          find.byKey(const Key('members-create-another-invite')),
        );
        await tester.pumpAndSettle();
        expect(find.byType(ShareInviteSheet), findsOneWidget);
        expect(find.byKey(const Key('share-invite-copy')), findsOneWidget);
        expect(
          find.text('https://teilo.example.com/join/secret-fresh-token'),
          findsWidgets,
        );
        expect(api.calls.map((call) => call.operation).toList(), <String>[
          'listInvites',
          'listInvites',
          'createInvite',
        ]);
      },
    );

    testWidgets('revoke calls API, clears row and shows notice without URL', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await _seedInviteGroup(db);
      final now = testGroupsClock().now().toUtc();
      const url = 'https://teilo.example.com/join/secret-revoke-token';
      await _seedLocalInvite(db, id: 'inv-local', url: url);
      final api = FakeApi()
        ..enqueueResult(
          'listInvites',
          InviteListResponse(
            invites: <InviteListItem>[
              _item('inv-local', expiresAt: now.add(const Duration(days: 7))),
            ],
          ),
        )
        ..enqueue('revokeInvite');
      await _pumpMembersInvites(
        tester,
        db: db,
        catalog: catalog,
        api: api,
        reducedMotion: true,
      );
      await tester.tap(find.byKey(const Key('invite-revoke-inv-local')));
      await tester.pumpAndSettle();
      final revokeCall = api.calls.firstWhere(
        (call) => call.operation == 'revokeInvite',
      );
      expect(revokeCall.method, 'DELETE');
      expect(revokeCall.path, '/v1/groups/g-eur/invites/inv-local');
      expect(revokeCall.idempotencyKey, isNotEmpty);
      expect(find.text('Invite link revoked.'), findsOneWidget);
      final toast = tester.widget<TeiloNoticeToast>(
        find.byKey(const Key('members-notice')),
      );
      expect(toast.text, isNot(contains('secret-revoke-token')));
      expect(toast.text, isNot(contains('https://')));
      expect(find.text(url), findsNothing);
      final row = await db.localInvitesDao.getById('inv-local');
      expect(row!.revoked, isTrue);
      expect(row.url, isNull);
    });

    testWidgets('offline revoke shows error notice and keeps the row', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await _seedInviteGroup(db);
      final now = testGroupsClock().now().toUtc();
      const url = 'https://teilo.example.com/join/secret-revoke-token';
      await _seedLocalInvite(db, id: 'inv-local', url: url);
      final api = FakeApi()
        ..enqueueResult(
          'listInvites',
          InviteListResponse(
            invites: <InviteListItem>[
              _item('inv-local', expiresAt: now.add(const Duration(days: 7))),
            ],
          ),
        )
        ..enqueueError('revokeInvite', const NetworkFailure());
      await _pumpMembersInvites(
        tester,
        db: db,
        catalog: catalog,
        api: api,
        reducedMotion: true,
      );
      await tester.tap(find.byKey(const Key('invite-revoke-inv-local')));
      await tester.pumpAndSettle();
      expect(
        find.text(
          "Couldn't revoke the invite link. Check your connection and try "
          'again.',
        ),
        findsOneWidget,
      );
      expect(find.text(url), findsOneWidget);
      final row = await db.localInvitesDao.getById('inv-local');
      expect(row!.revoked, isFalse);
      expect(row.url, url);
    });

    testWidgets(
      'offline create from Members shows share sheet error notice and no row',
      (tester) async {
        final db = openGroupsTestDb();
        await _seedInviteGroup(db);
        final api = FakeApi()
          ..enqueueError('listInvites', const NetworkFailure())
          ..enqueueError('listInvites', const NetworkFailure())
          ..enqueueError('createInvite', const NetworkFailure());
        await _pumpMembersInvites(
          tester,
          db: db,
          catalog: catalog,
          api: api,
          reducedMotion: true,
        );
        await tester.tap(find.byKey(const Key('members-create-invite')));
        await tester.pumpAndSettle();
        expect(find.byType(ShareInviteSheet), findsOneWidget);
        expect(find.byKey(const Key('share-invite-error')), findsOneWidget);
        expect(
          find.text(
            "Couldn't create an invite link. Check your connection and try "
            'again.',
          ),
          findsOneWidget,
        );
        expect(await db.select(db.localInvites).get(), isEmpty);
      },
    );

    testWidgets('near-expiry active link shows expires in 1 day', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await _seedInviteGroup(db);
      final now = testGroupsClock().now().toUtc();
      await _seedLocalInvite(
        db,
        id: 'inv-soon',
        url: 'https://teilo.example.com/join/secret-soon-token',
        expiresAt: now.add(const Duration(minutes: 30)),
      );
      final api = FakeApi()
        ..enqueueResult(
          'listInvites',
          InviteListResponse(
            invites: <InviteListItem>[
              _item(
                'inv-soon',
                expiresAt: now.add(const Duration(minutes: 30)),
                createdAt: now,
              ),
            ],
          ),
        );
      await _pumpMembersInvites(
        tester,
        db: db,
        catalog: catalog,
        api: api,
        reducedMotion: true,
      );
      expect(find.text('EXPIRES IN 1 DAY · 0 OF 10 USES'), findsOneWidget);
    });

    testWidgets('share sheet near-expiry meta also shows expires in 1 day', (
      tester,
    ) async {
      final now = testGroupsClock().now().toUtc();
      final link = InviteLink(
        id: 'inv-soon',
        groupId: 'g-eur',
        url: 'https://teilo.app/join/soon',
        expiresAt: now.add(const Duration(minutes: 30)),
        maxUses: 10,
        uses: 0,
        createdAt: now,
        revoked: false,
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            syncClockProvider.overrideWithValue(testGroupsClock()),
          ],
          child: TeiloTestHost(
            reducedMotion: true,
            child: Scaffold(
              body: ShareInviteSheet(
                groupId: 'g-eur',
                groupName: 'Lisbon Weekend',
                initialLink: link,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('EXPIRES IN 1 DAY · 0 OF 10 USES'), findsOneWidget);
    });
  });

  group('invite expiry rounding', () {
    test('rounds positive lifetimes up and expired to zero', () {
      final now = DateTime.utc(2026, 12, 19, 12);
      expect(inviteRemainingDays(now.add(const Duration(minutes: 30)), now), 1);
      expect(inviteRemainingDays(now.add(const Duration(hours: 1)), now), 1);
      expect(inviteRemainingDays(now.add(const Duration(hours: 25)), now), 2);
      expect(inviteRemainingDays(now.add(const Duration(days: 7)), now), 7);
      expect(
        inviteRemainingDays(now.subtract(const Duration(minutes: 1)), now),
        0,
      );
    });
  });
}
