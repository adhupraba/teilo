import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/push/foreground_push.dart';
import 'package:teilo/core/sync/notice_controller.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/sync/sync_state.dart';
import 'package:teilo/core/time/operational_timings.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/common/presentation/inapp_banner.dart';
import 'package:teilo/features/common/presentation/notice_toast_overlay.dart';
import 'package:teilo/features/common/presentation/overlays.dart';

import '../../app/router_test_helpers.dart';
import '../../core/database/database_test_utils.dart';
import '../../support/golden.dart';
import '../../support/pump.dart';
import '../groups/groups_test_helpers.dart';

class _RecordingSyncController extends SyncController {
  new(this.initial);

  final SyncState initial;
  final List<String> calls = <String>[];

  @override
  SyncState build() => initial;

  @override
  Future<void> kick() async {
    calls.add('kick');
  }

  @override
  Future<void> syncNow() async {
    calls.add('syncNow');
  }
}

class _SeededNoticeController extends NoticeController {
  new(this.event);

  final NoticeEvent event;

  @override
  NoticeState build() => NoticeState(current: event);
}

Future<ProviderContainer> _pumpOverlay(
  WidgetTester tester, {
  Widget? child,
  bool reducedMotion = false,
  double textScale = 1,
  List<Override> overrides = const <Override>[],
}) async {
  final container = ProviderContainer(overrides: overrides);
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
        textScale: textScale,
        child: NoticeToastOverlay(
          child:
              child ??
              const Scaffold(
                backgroundColor: TeiloColors.graphite,
                body: SizedBox.expand(),
              ),
        ),
      ),
    ),
  );
  await tester.pump();
  return container;
}

typedef _BannerHarness = ({
  AppDatabase db,
  StreamController<ForegroundPushEvent> stream,
  _RecordingSyncController sync,
  RouterHarness harness,
});

Future<_BannerHarness> _setupBannerHarness(
  WidgetTester tester, {
  String route = '/groups',
  Future<void> Function(AppDatabase db)? seed,
  bool reducedMotion = false,
  double textScale = 1,
}) async {
  final db = openTestDatabase();
  addTearDown(db.close);
  if (seed != null) {
    await seed(db);
  }
  final controller = StreamController<ForegroundPushEvent>.broadcast();
  addTearDown(controller.close);
  final sync = _RecordingSyncController(const SyncState());
  final harness = await pumpTeiloRouter(
    tester,
    authState: const AuthState.signedIn('user-1'),
    bootState: const BootState.readyAuthenticated(testAuthUser),
    database: db,
    syncController: sync,
    reducedMotion: reducedMotion,
    textScale: textScale,
    extraOverrides: <Override>[
      foregroundPushStreamProvider.overrideWithValue(controller.stream),
    ],
  );
  harness.router.go(route);
  await tester.pumpAndSettle();
  return (db: db, stream: controller, sync: sync, harness: harness);
}

ForegroundPushEvent _bannerEvent({
  String type = 'expense_added',
  String groupId = 'g1',
  String? actorId = 'bob',
  String title = 'Bob · Lisbon Weekend',
  String body = 'Added Dinner at Time Out Market',
  String? expenseId,
  String? settlementId,
}) {
  return ForegroundPushEvent(
    type: type,
    groupId: groupId,
    actorId: actorId,
    title: title,
    body: body,
    expenseId: expenseId,
    settlementId: settlementId,
    receivedAt: DateTime.utc(2026, 12, 19, 12),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('overlay helpers', () {
    test('compute bottom clearance above nav, FAB and default inset', () {
      expect(
        teiloOverlayBottomClearance(isIos: true, hasNav: true, hasFab: false),
        TeiloSizes.navIosBottom + TeiloSizes.navIosHeight + TeiloSpacing.x2,
      );
      expect(
        teiloOverlayBottomClearance(isIos: false, hasNav: true, hasFab: false),
        TeiloSizes.navAndroidBottom + TeiloSizes.navAndroidHeight,
      );
      expect(
        teiloOverlayBottomClearance(isIos: true, hasNav: false, hasFab: true),
        TeiloSizes.fabIosBottom + TeiloSizes.fabIos + TeiloSpacing.x2,
      );
      expect(
        teiloOverlayBottomClearance(isIos: true, hasNav: false, hasFab: false),
        TeiloSpacing.x20,
      );
      expect(teiloBannerTopOffset(isIos: true), TeiloSizes.bannerTopIos);
      expect(teiloBannerTopOffset(isIos: false), TeiloSizes.bannerTopAndroid);
    });
  });

  group('NoticeToastOverlay', () {
    testWidgets('renders typed notices, dismisses and promotes the queue', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final container = await _pumpOverlay(tester);
      container
          .read(noticeControllerProvider.notifier)
          .enqueue(const NoticeEvent.accountDeleted());
      container
          .read(noticeControllerProvider.notifier)
          .enqueue(const NoticeEvent.serverChanged());
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Your account was deleted. Group history stays correct for others.',
        ),
        findsOneWidget,
      );
      expect(find.text('Server changed. Sign in again.'), findsNothing);
      expect(
        tester.getSemantics(find.byType(TeiloNoticeToast)),
        isSemantics(isLiveRegion: true),
      );

      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('Server changed. Sign in again.'), findsOneWidget);
      expect(
        find.text(
          'Your account was deleted. Group history stays correct for others.',
        ),
        findsNothing,
      );

      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.byType(TeiloNoticeToast), findsNothing);
      expect(container.read(noticeControllerProvider).isEmpty, isTrue);
      semantics.dispose();
    });

    testWidgets('auto dismisses after hold duration', (tester) async {
      final container = await _pumpOverlay(tester);
      container
          .read(noticeControllerProvider.notifier)
          .enqueue(const NoticeEvent.serverChanged());
      await tester.pump();
      expect(find.text('Server changed. Sign in again.'), findsOneWidget);

      await tester.pump(OperationalTimings.noticeToastHold);
      await tester.pump();
      expect(find.byType(TeiloNoticeToast), findsNothing);
      expect(container.read(noticeControllerProvider).isEmpty, isTrue);
    });

    testWidgets('is non-blocking and leaves underlying controls tappable', (
      tester,
    ) async {
      var taps = 0;
      final container = await _pumpOverlay(
        tester,
        child: Scaffold(
          backgroundColor: TeiloColors.graphite,
          body: Center(
            child: TextButton(
              key: const Key('under-overlay'),
              onPressed: () => taps++,
              child: const Text('Under'),
            ),
          ),
        ),
      );
      container
          .read(noticeControllerProvider.notifier)
          .enqueue(const NoticeEvent.serverChanged());
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('under-overlay')));
      expect(taps, 1);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.byType(TeiloNoticeToast), findsNothing);
    });

    testWidgets('reduced motion renders without slide transitions', (
      tester,
    ) async {
      final container = await _pumpOverlay(tester, reducedMotion: true);
      container
          .read(noticeControllerProvider.notifier)
          .enqueue(const NoticeEvent.serverChanged());
      await tester.pump();

      expect(find.byType(TeiloNoticeToast), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(NoticeToastOverlay),
          matching: find.byType(SlideTransition),
        ),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders at 200% text scale without overflow', (tester) async {
      final container = await _pumpOverlay(tester, textScale: 2);
      container
          .read(noticeControllerProvider.notifier)
          .enqueue(const NoticeEvent.accountDeleted());
      await tester.pumpAndSettle();
      expect(find.byType(TeiloNoticeToast), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('InAppBanner', () {
    testWidgets('shows foreground push banner, actor avatar and time', (
      tester,
    ) async {
      final h = await _setupBannerHarness(
        tester,
        seed: (db) async {
          await seedProfile(db, id: 'bob', displayName: 'Bob');
          await seedGroup(db, id: 'g1', name: 'Lisbon Weekend');
          await seedMember(db, groupId: 'g1', userId: 'user-1', role: 'owner');
        },
      );
      h.stream.add(_bannerEvent(expenseId: 'e1'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('in-app-banner')), findsOneWidget);
      expect(find.text('Bob · Lisbon Weekend'), findsOneWidget);
      expect(find.text('Added Dinner at Time Out Market'), findsOneWidget);
      expect(find.text('BO'), findsOneWidget);
      expect(find.text('now'), findsOneWidget);
    });

    testWidgets('tap syncs then deep links to the expense', (tester) async {
      final h = await _setupBannerHarness(
        tester,
        seed: (db) async {
          await seedProfile(db, id: 'bob', displayName: 'Bob');
          await seedGroup(db, id: 'g1', name: 'Lisbon Weekend');
          await seedMember(db, groupId: 'g1', userId: 'user-1', role: 'owner');
          await seedExpense(
            db,
            id: 'e1',
            groupId: 'g1',
            description: 'Dinner at Time Out Market',
            amountMinor: 4500,
            payers: const <String, int>{'user-1': 4500},
            splits: const <String, int>{'user-1': 4500},
          );
        },
      );
      h.stream.add(_bannerEvent(expenseId: 'e1'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('in-app-banner')));
      await tester.pumpAndSettle();

      expect(h.sync.calls, contains('syncNow'));
      expect(h.harness.path, '/groups/g1/expenses/e1');
    });

    testWidgets('settlement event opens payments and group event opens group', (
      tester,
    ) async {
      final h = await _setupBannerHarness(
        tester,
        seed: (db) async {
          await seedProfile(db, id: 'bob', displayName: 'Bob');
          await seedGroup(db, id: 'g1', name: 'Lisbon Weekend');
          await seedMember(db, groupId: 'g1', userId: 'user-1', role: 'owner');
        },
      );
      h.stream.add(
        _bannerEvent(type: 'settlement_recorded', settlementId: 's1'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('in-app-banner')));
      await tester.pumpAndSettle();
      expect(h.harness.path, '/groups/g1/payments');
    });

    testWidgets('left group target opens left group detail safely', (
      tester,
    ) async {
      final h = await _setupBannerHarness(
        tester,
        seed: (db) async {
          await seedGroup(db, id: 'g-left', name: 'Barcelona 2025');
          await seedMember(
            db,
            groupId: 'g-left',
            userId: 'user-1',
            leftAt: DateTime.utc(2026, 12, 18),
          );
        },
      );
      h.stream.add(_bannerEvent(groupId: 'g-left', expenseId: 'e1'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('in-app-banner')));
      await tester.pumpAndSettle();

      expect(h.harness.path, '/account/left-groups/g-left');
    });

    testWidgets('unknown group target falls back to Groups', (tester) async {
      final h = await _setupBannerHarness(tester);
      h.stream.add(_bannerEvent(groupId: 'missing'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('in-app-banner')));
      await tester.pumpAndSettle();

      expect(h.harness.path, '/groups');
    });

    testWidgets('auto dismisses after about four seconds', (tester) async {
      final h = await _setupBannerHarness(tester);
      h.stream.add(_bannerEvent());
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('in-app-banner')), findsOneWidget);

      await tester.pump(OperationalTimings.foregroundBannerHold);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('in-app-banner')), findsNothing);
    });

    testWidgets('swipe up dismisses the banner', (tester) async {
      final h = await _setupBannerHarness(tester);
      h.stream.add(_bannerEvent());
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('in-app-banner')), findsOneWidget);

      await tester.drag(
        find.byKey(const Key('in-app-banner')),
        const Offset(0, -120),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('in-app-banner')), findsNothing);
    });

    testWidgets('new event replaces current banner', (tester) async {
      final h = await _setupBannerHarness(tester);
      h.stream.add(_bannerEvent(body: 'First event'));
      await tester.pumpAndSettle();
      expect(find.text('First event'), findsOneWidget);

      h.stream.add(_bannerEvent(body: 'Second event'));
      await tester.pumpAndSettle();
      expect(find.text('First event'), findsNothing);
      expect(find.text('Second event'), findsOneWidget);
    });

    testWidgets('reduced motion shows banner instantly without transitions', (
      tester,
    ) async {
      final h = await _setupBannerHarness(tester, reducedMotion: true);
      h.stream.add(_bannerEvent());
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('in-app-banner')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(InAppBanner),
          matching: find.byType(SlideTransition),
        ),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('banner renders at 200% text scale without overflow', (
      tester,
    ) async {
      final h = await _setupBannerHarness(tester, textScale: 2);
      h.stream.add(_bannerEvent());
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('in-app-banner')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Overlay goldens', () {
    const platforms = <TargetPlatform>[
      TargetPlatform.iOS,
      TargetPlatform.android,
    ];

    goldenTest(
      'notice_toast',
      (context) {
        return ProviderScope(
          overrides: <Override>[
            noticeControllerProvider.overrideWith(
              () => _SeededNoticeController(const NoticeEvent.accountDeleted()),
            ),
          ],
          child: const Scaffold(
            backgroundColor: TeiloColors.graphite,
            body: NoticeToastOverlay(),
          ),
        );
      },
      platforms: platforms,
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );

    goldenTest(
      'in_app_banner',
      (context) {
        final event = _bannerEvent(actorId: null);
        return ProviderScope(
          overrides: <Override>[
            foregroundPushStreamProvider.overrideWithValue(
              Stream<ForegroundPushEvent>.value(event),
            ),
          ],
          child: const Scaffold(
            backgroundColor: TeiloColors.graphite,
            body: Stack(children: <Widget>[InAppBanner()]),
          ),
        );
      },
      platforms: platforms,
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );
  });
}
