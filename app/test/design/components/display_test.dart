import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';

import '../../support/pump.dart';
import 'component_test_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('TeiloAvatar', () {
    testWidgets('renders uppercase initials at token sizes', (tester) async {
      await pumpTeilo(
        tester,
        componentHost(
          const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TeiloAvatar('al', TeiloTone.sig),
              TeiloAvatar('bo', TeiloTone.paper, size: TeiloSizes.avatarSmall),
              TeiloAvatar('cd', TeiloTone.rose, size: TeiloSizes.avatarLarge),
            ],
          ),
        ),
      );

      expect(find.text('AL'), findsOneWidget);
      expect(find.text('BO'), findsOneWidget);
      expect(find.text('CD'), findsOneWidget);
      final avatars = find.byType(TeiloAvatar);
      expect(tester.getSize(avatars.at(0)), const Size(38, 38));
      expect(tester.getSize(avatars.at(1)), const Size(26, 26));
      expect(tester.getSize(avatars.at(2)), const Size(62, 62));
    });
  });

  group('TeiloGroupTile', () {
    testWidgets('renders monogram or icon at token sizes', (tester) async {
      await pumpTeilo(
        tester,
        componentHost(
          const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TeiloGroupTile(code: 'LW', tone: TeiloTone.sig),
              TeiloGroupTile(
                tone: TeiloTone.acid,
                icon: LucideIcons.plane,
                size: TeiloSizes.groupTileLarge,
              ),
              TeiloGroupTile(code: 'F', size: TeiloSizes.groupTileSmall),
              TeiloGroupTile(
                code: 'XL',
                tone: TeiloTone.dim,
                size: TeiloSizes.groupTileXl,
              ),
            ],
          ),
        ),
      );

      expect(find.text('LW'), findsOneWidget);
      expect(find.text('F'), findsOneWidget);
      expect(find.byIcon(LucideIcons.plane), findsOneWidget);
      final tiles = find.byType(TeiloGroupTile);
      expect(tester.getSize(tiles.at(0)), const Size(48, 48));
      expect(tester.getSize(tiles.at(1)), const Size(64, 64));
      expect(tester.getSize(tiles.at(2)), const Size(34, 34));
      expect(tester.getSize(tiles.at(3)), const Size(84, 84));
    });
  });

  group('TeiloCategoryTile', () {
    testWidgets('renders code and supports small size', (tester) async {
      await pumpTeilo(
        tester,
        componentHost(
          const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TeiloCategoryTile('FD', TeiloTone.sig),
              TeiloCategoryTile(
                'TR',
                TeiloTone.acid,
                size: TeiloSizes.categoryTileSmall,
              ),
            ],
          ),
        ),
      );

      expect(find.text('FD'), findsOneWidget);
      expect(find.text('TR'), findsOneWidget);
      expect(
        tester.getSize(find.byType(TeiloCategoryTile).first),
        const Size(38, 38),
      );
      expect(
        tester.getSize(find.byType(TeiloCategoryTile).last),
        const Size(24, 24),
      );
    });
  });

  group('TeiloBalanceChip', () {
    testWidgets('renders text with positive/negative/neutral tones', (
      tester,
    ) async {
      await pumpTeilo(
        tester,
        componentHost(
          const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TeiloBalanceChip('+€32.00', TeiloTone.acid),
              TeiloBalanceChip('−¥3,050', TeiloTone.rose),
              TeiloBalanceChip('€0.00', TeiloTone.code),
            ],
          ),
        ),
      );

      expect(find.text('+€32.00'), findsOneWidget);
      expect(find.text('−¥3,050'), findsOneWidget);
      expect(find.text('€0.00'), findsOneWidget);
    });
  });

  group('TeiloSyncPill', () {
    testWidgets('renders statuses with semantics and pulsing states', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpTeilo(
        tester,
        componentHost(
          const Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              TeiloSyncPill(TeiloSyncStatus.idle, 'Synced'),
              TeiloSyncPill(TeiloSyncStatus.syncing, 'Syncing'),
              TeiloSyncPill(TeiloSyncStatus.pending, '3 pending'),
              TeiloSyncPill(TeiloSyncStatus.offline, 'Offline'),
              TeiloSyncPill(TeiloSyncStatus.retrying, 'Retrying'),
            ],
          ),
        ),
      );

      expect(find.text('SYNCED'), findsOneWidget);
      expect(find.text('SYNCING'), findsOneWidget);
      expect(find.text('3 PENDING'), findsOneWidget);
      expect(find.text('OFFLINE'), findsOneWidget);
      expect(find.text('RETRYING'), findsOneWidget);
      expect(find.bySemanticsLabel('Syncing'), findsOneWidget);
      await tester.pump(TeiloMotion.pulse);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });
  });

  group('TeiloOfflineStrip', () {
    testWidgets('renders message with status semantics and error style', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpTeilo(
        tester,
        componentHost(
          const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TeiloOfflineStrip('Offline — changes are saved on this device'),
              TeiloOfflineStrip(
                'Could not reach the server — retrying in the background.',
                error: true,
              ),
            ],
          ),
        ),
      );

      expect(
        find.text('OFFLINE — CHANGES ARE SAVED ON THIS DEVICE'),
        findsOneWidget,
      );
      expect(
        find.text('COULD NOT REACH THE SERVER — RETRYING IN THE BACKGROUND.'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Offline — changes are saved on this device'),
        findsOneWidget,
      );
      semantics.dispose();
    });
  });

  group('TeiloNoticeToast', () {
    testWidgets('shows text, status role, OK dismiss and animation', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      var dismissed = 0;
      await pumpTeilo(
        tester,
        componentHost(
          TeiloNoticeToast('Saved on this device', () => dismissed++),
        ),
      );

      expect(find.text('Saved on this device'), findsOneWidget);
      expect(find.text('OK'), findsOneWidget);
      expect(
        tester.getSemantics(find.byType(TeiloNoticeToast)),
        isSemantics(isLiveRegion: true),
      );
      await tester.tap(find.text('OK'));
      await tester.pump();
      expect(dismissed, 1);
      await tester.pump(TeiloMotion.banner);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });
  });

  group('TeiloEmptyCard', () {
    testWidgets('renders kicker, body and optional action', (tester) async {
      var taps = 0;
      await pumpTeilo(
        tester,
        componentHost(
          TeiloEmptyCard(
            'No groups yet',
            'Create a group for a trip, a flat or a dinner.',
            action: TeiloKey(
              'New group',
              variant: TeiloKeyVariant.signal,
              onTap: () => taps++,
            ),
          ),
        ),
      );

      expect(find.text('NO GROUPS YET'), findsOneWidget);
      expect(
        find.text('Create a group for a trip, a flat or a dinner.'),
        findsOneWidget,
      );
      await tester.tap(find.text('NEW GROUP'));
      await tester.pump();
      expect(taps, 1);
    });
  });

  group('TeiloSplitBar', () {
    testWidgets('renders segments with semantics and animates', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpTeilo(
        tester,
        componentHost(
          const SizedBox(
            width: 300,
            child: TeiloSplitBar([
              TeiloSplitSegment(tone: TeiloTone.sig, value: 0.5, label: 'Ana'),
              TeiloSplitSegment(tone: TeiloTone.acid, value: 0.3, label: 'Bob'),
              TeiloSplitSegment(tone: TeiloTone.rose, value: 0.2, label: 'Cid'),
            ]),
          ),
        ),
      );

      expect(find.byType(TeiloSplitBar), findsOneWidget);
      expect(find.bySemanticsLabel('Ana, Bob, Cid'), findsOneWidget);
      expect(tester.getSize(find.byType(TeiloSplitBar)).height, 10);
      await tester.pump(TeiloMotion.splitBar);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });
  });

  group('TeiloStatBar', () {
    testWidgets('renders track/fill and leading colour, reveals to value', (
      tester,
    ) async {
      await pumpTeilo(
        tester,
        componentHost(
          const SizedBox(
            width: 300,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TeiloStatBar(0.6, leading: true),
                SizedBox(height: 8),
                TeiloStatBar(0.4),
              ],
            ),
          ),
        ),
      );

      expect(find.byType(TeiloStatBar), findsNWidgets(2));
      await tester.pump(TeiloMotion.barGrowX);
      final transforms = tester.widgetList<Transform>(
        find.descendant(
          of: find.byType(TeiloStatBar),
          matching: find.byType(Transform),
        ),
      );
      final scales = transforms.map((t) => t.transform.entry(0, 0)).toList();
      expect(scales, contains(closeTo(0.6, 0.01)));
      expect(scales, contains(closeTo(0.4, 0.01)));
    });
  });

  group('TeiloBanner', () {
    testWidgets('renders avatar, title, time, body and handles tap', (
      tester,
    ) async {
      var taps = 0;
      await pumpTeilo(
        tester,
        componentHost(
          TeiloBanner(
            title: 'Bob · Lisbon Weekend',
            body: 'Commented on Dinner at Time Out Market',
            time: 'now',
            initials: 'BO',
            onTap: () => taps++,
          ),
        ),
      );

      expect(find.text('BO'), findsOneWidget);
      expect(find.text('Bob · Lisbon Weekend'), findsOneWidget);
      expect(find.text('now'), findsOneWidget);
      expect(
        find.text('Commented on Dinner at Time Out Market'),
        findsOneWidget,
      );
      await tester.pump(TeiloMotion.banner);
      await tester.tap(find.byType(TeiloBanner));
      await tester.pump();
      expect(taps, 1);
    });
  });

  group('TeiloSkeleton', () {
    testWidgets('renders without animation under reduced motion', (
      tester,
    ) async {
      await pumpTeilo(
        tester,
        componentHost(const TeiloSkeleton(width: 300, height: 150)),
        reducedMotion: true,
      );

      expect(find.byType(TeiloSkeleton), findsOneWidget);
      expect(tester.getSize(find.byType(TeiloSkeleton)), const Size(300, 150));
      await tester.pump(TeiloMotion.sweep);
      expect(tester.takeException(), isNull);
    });
  });
}
