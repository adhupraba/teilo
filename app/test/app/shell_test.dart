import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/shell.dart';
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/account/presentation/account_placeholder.dart';
import 'package:teilo/features/activity/presentation/activity_placeholder.dart';
import 'package:teilo/features/friends/presentation/friend_detail_placeholder.dart';
import 'package:teilo/features/friends/presentation/friends_placeholder.dart';
import 'package:teilo/features/groups/presentation/group_detail_screen.dart';
import 'package:teilo/features/groups/presentation/groups_screen.dart';

import '../core/database/database_test_utils.dart';
import 'router_test_helpers.dart';

Finder _navLabel(String text) {
  return find.descendant(
    of: find.byWidgetPredicate(
      (widget) => widget is IosLiquidGlassNav || widget is AndroidKernBar,
    ),
    matching: find.text(text),
  );
}

Future<void> _seedScrollableGroups(AppDatabase db) async {
  final stamp = DateTime.utc(2026, 12, 19, 8);
  for (var index = 0; index < 12; index++) {
    final id = 'scroll-group-$index';
    await db.groupsDao.upsertGroup(
      GroupsCompanion.insert(
        id: id,
        name: 'Scrollable group $index',
        currency: 'EUR',
        icon: '',
        color: 1,
        simplifyDebts: const Value(true),
        createdBy: 'user-1',
        serverVersion: 1,
        updatedAt: stamp,
      ),
    );
    await db.groupMembersDao.upsertMember(
      GroupMembersCompanion.insert(
        groupId: id,
        userId: 'user-1',
        role: 'owner',
        joinedAt: stamp,
        serverVersion: 1,
        updatedAt: stamp,
      ),
    );
  }
}

Future<RouterHarness> _signedIn(
  WidgetTester tester, {
  required TargetPlatform platform,
}) async {
  final db = openTestDatabase();
  addTearDown(db.close);
  await _seedScrollableGroups(db);
  return await pumpTeiloRouter(
    tester,
    authState: const AuthState.signedIn('user-1'),
    bootState: const BootState.readyAuthenticated(testAuthUser),
    platform: platform,
    database: db,
  );
}

void main() {
  group('AppShell platform navigation', () {
    testWidgets('iOS uses IosLiquidGlassNav on branch roots', (tester) async {
      final harness = await _signedIn(tester, platform: TargetPlatform.iOS);

      expect(find.byType(AppShell), findsOneWidget);
      expect(find.byType(IosLiquidGlassNav), findsOneWidget);
      expect(find.byType(AndroidKernBar), findsNothing);
      expect(find.byType(GroupsScreen), findsOneWidget);
      expect(_navLabel('GROUPS'), findsOneWidget);
      expect(_navLabel('FRIENDS'), findsOneWidget);
      expect(_navLabel('ACTIVITY'), findsOneWidget);
      expect(_navLabel('ACCOUNT'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Friends'));
      await tester.pumpAndSettle();
      expect(find.byType(FriendsPlaceholderScreen), findsOneWidget);
      expect(harness.path, '/friends');

      await tester.tap(find.bySemanticsLabel('Activity'));
      await tester.pumpAndSettle();
      expect(find.byType(ActivityPlaceholderScreen), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Account'));
      await tester.pumpAndSettle();
      expect(find.byType(AccountPlaceholderScreen), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Groups'));
      await tester.pumpAndSettle();
      expect(find.byType(GroupsScreen), findsOneWidget);
      expect(harness.path, '/groups');
    });

    testWidgets('Android uses AndroidKernBar on branch roots', (tester) async {
      await _signedIn(tester, platform: TargetPlatform.android);

      expect(find.byType(AndroidKernBar), findsOneWidget);
      expect(find.byType(IosLiquidGlassNav), findsNothing);
      expect(find.byType(GroupsScreen), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Friends'));
      await tester.pumpAndSettle();
      expect(find.byType(FriendsPlaceholderScreen), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Account'));
      await tester.pumpAndSettle();
      expect(find.byType(AccountPlaceholderScreen), findsOneWidget);
    });

    testWidgets('navigation is hidden on pushed route and restored on pop', (
      tester,
    ) async {
      final harness = await _signedIn(tester, platform: TargetPlatform.iOS);
      expect(find.byType(IosLiquidGlassNav), findsOneWidget);

      harness.router.go('/groups/g1');
      await tester.pumpAndSettle();
      expect(find.byType(GroupDetailScreen), findsOneWidget);
      expect(find.byType(IosLiquidGlassNav), findsNothing);
      expect(find.byType(AndroidKernBar), findsNothing);

      harness.router.pop();
      await tester.pumpAndSettle();
      expect(find.byType(GroupsScreen), findsOneWidget);
      expect(find.byType(IosLiquidGlassNav), findsOneWidget);
    });

    testWidgets('Android navigation hidden on pushed route', (tester) async {
      final harness = await _signedIn(tester, platform: TargetPlatform.android);

      harness.router.go('/friends/u1');
      await tester.pumpAndSettle();
      expect(find.byType(FriendDetailPlaceholderScreen), findsOneWidget);
      expect(find.byType(AndroidKernBar), findsNothing);
    });

    testWidgets(
      'scrolling a pushed route does not condense the root nav on pop (iOS)',
      (tester) async {
        final harness = await _signedIn(tester, platform: TargetPlatform.iOS);
        final capsule = find.byKey(const Key('teilo-ios-nav-capsule'));
        expect(tester.getSize(capsule), const Size(354, 66));

        harness.router.go('/groups/g1');
        await tester.pumpAndSettle();
        expect(find.byType(GroupDetailScreen), findsOneWidget);
        expect(find.byType(IosLiquidGlassNav), findsNothing);

        await tester.drag(
          find.byKey(const Key('group-detail-loading-scroll')),
          const Offset(0, -360),
        );
        await tester.pumpAndSettle();

        harness.router.pop();
        await tester.pumpAndSettle();
        expect(find.byType(GroupsScreen), findsOneWidget);
        final nav = tester.widget<IosLiquidGlassNav>(
          find.byType(IosLiquidGlassNav),
        );
        expect(nav.condensed, isFalse);
        expect(tester.getSize(capsule), const Size(354, 66));
        expect(_navLabel('GROUPS'), findsOneWidget);
      },
    );

    testWidgets(
      'scrolling a pushed route does not hide the root nav on pop (Android)',
      (tester) async {
        final harness = await _signedIn(
          tester,
          platform: TargetPlatform.android,
        );

        harness.router.go('/groups/g1');
        await tester.pumpAndSettle();
        expect(find.byType(GroupDetailScreen), findsOneWidget);
        expect(find.byType(AndroidKernBar), findsNothing);

        await tester.drag(
          find.byKey(const Key('group-detail-loading-scroll')),
          const Offset(0, -360),
        );
        await tester.pumpAndSettle();

        harness.router.pop();
        await tester.pumpAndSettle();
        expect(find.byType(GroupsScreen), findsOneWidget);
        final slide = tester.widget<AnimatedSlide>(
          find.byKey(const Key('teilo-android-slide')),
        );
        final opacity = tester.widget<AnimatedOpacity>(
          find.byKey(const Key('teilo-android-opacity')),
        );
        expect(slide.offset, Offset.zero);
        expect(opacity.opacity, 1);
      },
    );

    testWidgets(
      'scrolled branch return keeps nav expanded on scroll-up (iOS)',
      (tester) async {
        final harness = await _signedIn(tester, platform: TargetPlatform.iOS);
        await tester.drag(
          find.byKey(const Key('groups-scroll')),
          const Offset(0, -320),
        );
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<IosLiquidGlassNav>(find.byType(IosLiquidGlassNav))
              .condensed,
          isTrue,
        );

        harness.router.go('/friends');
        await tester.pumpAndSettle();
        harness.router.go('/groups');
        await tester.pumpAndSettle();
        final capsule = find.byKey(const Key('teilo-ios-nav-capsule'));
        expect(tester.getSize(capsule), const Size(354, 66));
        final scrollable = tester.state<ScrollableState>(
          find.descendant(
            of: find.byKey(const Key('groups-scroll')),
            matching: find.byType(Scrollable),
          ),
        );
        expect(scrollable.position.pixels, greaterThan(100));
        final offsetBefore = scrollable.position.pixels;

        await tester.drag(
          find.byKey(const Key('groups-scroll')),
          const Offset(0, 120),
        );
        await tester.pumpAndSettle();
        expect(scrollable.position.pixels, lessThan(offsetBefore));
        final nav = tester.widget<IosLiquidGlassNav>(
          find.byType(IosLiquidGlassNav),
        );
        expect(nav.condensed, isFalse);
        expect(tester.getSize(capsule), const Size(354, 66));
        expect(_navLabel('GROUPS'), findsOneWidget);
      },
    );

    testWidgets(
      'scrolled branch return keeps nav visible on scroll-up (Android)',
      (tester) async {
        final harness = await _signedIn(
          tester,
          platform: TargetPlatform.android,
        );
        await tester.drag(
          find.byKey(const Key('groups-scroll')),
          const Offset(0, -320),
        );
        await tester.pumpAndSettle();
        var slide = tester.widget<AnimatedSlide>(
          find.byKey(const Key('teilo-android-slide')),
        );
        expect(slide.offset.dy, closeTo(1.4, 0.001));

        harness.router.go('/friends');
        await tester.pumpAndSettle();
        harness.router.go('/groups');
        await tester.pumpAndSettle();
        slide = tester.widget<AnimatedSlide>(
          find.byKey(const Key('teilo-android-slide')),
        );
        expect(slide.offset, Offset.zero);
        final scrollable = tester.state<ScrollableState>(
          find.descendant(
            of: find.byKey(const Key('groups-scroll')),
            matching: find.byType(Scrollable),
          ),
        );
        expect(scrollable.position.pixels, greaterThan(100));
        final offsetBefore = scrollable.position.pixels;

        await tester.drag(
          find.byKey(const Key('groups-scroll')),
          const Offset(0, 120),
        );
        await tester.pumpAndSettle();
        expect(scrollable.position.pixels, lessThan(offsetBefore));
        slide = tester.widget<AnimatedSlide>(
          find.byKey(const Key('teilo-android-slide')),
        );
        final opacity = tester.widget<AnimatedOpacity>(
          find.byKey(const Key('teilo-android-opacity')),
        );
        expect(slide.offset, Offset.zero);
        expect(opacity.opacity, 1);
      },
    );

    testWidgets('tab navigation preserves branch navigation state', (
      tester,
    ) async {
      final harness = await _signedIn(tester, platform: TargetPlatform.iOS);

      harness.router.go('/friends/u1');
      await tester.pumpAndSettle();
      expect(find.byType(FriendDetailPlaceholderScreen), findsOneWidget);

      harness.router.go('/groups');
      await tester.pumpAndSettle();
      expect(find.byType(GroupsScreen), findsOneWidget);
      expect(find.byType(IosLiquidGlassNav), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Friends'));
      await tester.pumpAndSettle();
      expect(harness.path, '/friends/u1');
      expect(find.byType(FriendDetailPlaceholderScreen), findsOneWidget);
      expect(find.byType(IosLiquidGlassNav), findsNothing);
    });

    testWidgets('iOS nav condenses on scroll down and expands on scroll up', (
      tester,
    ) async {
      await _signedIn(tester, platform: TargetPlatform.iOS);
      final capsule = find.byKey(const Key('teilo-ios-nav-capsule'));
      expect(tester.getSize(capsule), const Size(354, 66));
      expect(find.byType(IosLiquidGlassNav), findsOneWidget);

      await tester.drag(
        find.byKey(const Key('groups-scroll')),
        const Offset(0, -320),
      );
      await tester.pumpAndSettle();
      expect(_navLabel('GROUPS'), findsNothing);
      expect(tester.getSize(capsule), const Size(236, 54));

      await tester.drag(
        find.byKey(const Key('groups-scroll')),
        const Offset(0, 160),
      );
      await tester.pumpAndSettle();
      expect(_navLabel('GROUPS'), findsOneWidget);
      expect(tester.getSize(capsule), const Size(354, 66));
    });

    testWidgets('iOS condensed state resets on tab change', (tester) async {
      await _signedIn(tester, platform: TargetPlatform.iOS);
      await tester.drag(
        find.byKey(const Key('groups-scroll')),
        const Offset(0, -320),
      );
      await tester.pumpAndSettle();
      var nav = tester.widget<IosLiquidGlassNav>(
        find.byType(IosLiquidGlassNav),
      );
      expect(nav.condensed, isTrue);

      await tester.tap(find.bySemanticsLabel('Friends'));
      await tester.pumpAndSettle();
      nav = tester.widget<IosLiquidGlassNav>(find.byType(IosLiquidGlassNav));
      expect(nav.condensed, isFalse);
      expect(
        tester.getSize(find.byKey(const Key('teilo-ios-nav-capsule'))),
        const Size(354, 66),
      );
    });

    testWidgets('Android nav hides on scroll down and shows on scroll up', (
      tester,
    ) async {
      await _signedIn(tester, platform: TargetPlatform.android);

      await tester.drag(
        find.byKey(const Key('groups-scroll')),
        const Offset(0, -320),
      );
      await tester.pumpAndSettle();
      var slide = tester.widget<AnimatedSlide>(
        find.byKey(const Key('teilo-android-slide')),
      );
      var opacity = tester.widget<AnimatedOpacity>(
        find.byKey(const Key('teilo-android-opacity')),
      );
      expect(slide.offset.dy, closeTo(1.4, 0.001));
      expect(opacity.opacity, 0);

      await tester.drag(
        find.byKey(const Key('groups-scroll')),
        const Offset(0, 120),
      );
      await tester.pumpAndSettle();
      slide = tester.widget<AnimatedSlide>(
        find.byKey(const Key('teilo-android-slide')),
      );
      opacity = tester.widget<AnimatedOpacity>(
        find.byKey(const Key('teilo-android-opacity')),
      );
      expect(slide.offset, Offset.zero);
      expect(opacity.opacity, 1);
    });

    testWidgets('root placeholders use token text styles and no raw splash', (
      tester,
    ) async {
      await _signedIn(tester, platform: TargetPlatform.iOS);
      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.theme?.brightness, Brightness.dark);
      expect(app.theme?.splashFactory, NoSplash.splashFactory);
      expect(app.theme?.scaffoldBackgroundColor, TeiloColors.graphite);
      expect(app.theme?.extensions[TeiloColors], isA<TeiloColors>());
      expect(app.theme?.textTheme.titleLarge?.fontFamily, 'Archivo');
      expect(app.theme?.textTheme.titleLarge?.fontSize, 31);
      expect(
        app.theme?.textTheme.titleLarge?.color,
        TeiloTypography.greet.color,
      );
    });
  });
}
