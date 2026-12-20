import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/auth/auth_gateway.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/auth/presentation/boot_screen.dart';
import 'package:teilo/features/auth/presentation/welcome_screen.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

import '../../core/config/test_config_fixtures.dart';
import '../../support/fake_auth_gateway.dart';
import '../../support/golden.dart';
import '../../support/pump.dart';
import 'auth_test_helpers.dart';

const AuthSession _session = AuthSession(
  userId: 'user-1',
  accessToken: 'access-token-1',
  refreshToken: 'refresh-token-1',
  email: 'alice@example.com',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Boot flow', () {
    testWidgets('TeiloApp autoBoot runs boot order and lands on Welcome', (
      tester,
    ) async {
      final harness = await AuthHarness.start();
      await harness.pumpApp(tester, autoBoot: true);

      expect(harness.adapter.requests, hasLength(1));
      expect(
        harness.adapter.requests.single.uri,
        'https://api.example.com/v1/config',
      );
      expect(
        harness.container.read(bootControllerProvider),
        const BootState.readySignedOut(),
      );
      expect(harness.path, '/welcome');
      expect(find.byType(WelcomeScreen), findsOneWidget);
    });

    testWidgets('holds splash on boot route until boot settles', (
      tester,
    ) async {
      final harness = await AuthHarness.start(queueConfig: false);
      await harness.pumpApp(tester, preBoot: false);
      expect(harness.path, '/boot');
      expect(find.byType(BootScreen), findsOneWidget);
      expect(find.byKey(const Key('boot-surface')), findsOneWidget);

      harness.router.go('/groups');
      await tester.pumpAndSettle();
      expect(harness.path, '/boot');

      harness.adapter.enqueueJson(validConfigJson());
      unawaited(harness.container.read(bootControllerProvider.notifier).boot());
      await tester.pumpAndSettle();

      expect(
        harness.container.read(bootControllerProvider),
        const BootState.readySignedOut(),
      );
      expect(harness.path, '/welcome');
    });

    testWidgets('server unreachable boot lands on Welcome error strip', (
      tester,
    ) async {
      final harness = await AuthHarness.start(queueConfig: false);
      harness.adapter.enqueueThrow(DioExceptionType.connectionError);
      await harness.pumpApp(tester, autoBoot: true);

      expect(
        harness.container.read(bootControllerProvider),
        isA<BootServerUnreachable>(),
      );
      expect(harness.path, '/welcome');
      expect(find.byKey(const Key('server-unreachable')), findsOneWidget);
    });

    testWidgets('skip network when local DB exists and config is cached', (
      tester,
    ) async {
      final gateway = FakeAuthGateway(restoredSession: _session);
      final harness = await AuthHarness.start(
        initialGateway: gateway,
        queueConfig: false,
      );
      const serverUrl = 'https://api.example.com';
      await harness.db.localMetaDao.set(LocalMetaKeys.serverUrl, serverUrl);
      await harness.db.localMetaDao.set(LocalMetaKeys.bootstrapDone, 'true');
      await harness.db.localMetaDao.set(
        LocalMetaKeys.cachedConfigServerUrl,
        serverUrl,
      );
      await harness.db.configDao.save(
        json: jsonEncode(validConfigJson()),
        fetchedAt: DateTime.utc(2026, 6),
      );

      await harness.pumpApp(tester, autoBoot: true);

      expect(harness.adapter.requests, isEmpty);
      final state = harness.container.read(bootControllerProvider);
      expect(state, isA<BootReadyAuthenticated>());
      expect((state as BootReadyAuthenticated).user.userId, 'user-1');
      expect(
        harness.container.read(authControllerProvider),
        const AuthState.signedIn('user-1'),
      );
    });

    testWidgets('signed-in boot awaits bootstrap runner before ready', (
      tester,
    ) async {
      var bootstrapRuns = 0;
      final harness = await AuthHarness.start(
        initialGateway: FakeAuthGateway(restoredSession: _session),
        bootstrapRunner: () async {
          bootstrapRuns++;
        },
      );
      await harness.pumpApp(tester, autoBoot: true);

      final state = harness.container.read(bootControllerProvider);
      expect(state, isA<BootReadyAuthenticated>());
      expect(harness.path, '/groups');
      expect(bootstrapRuns, 1);
    });
  });

  group('BootScreen', () {
    testWidgets('animates progress and wordmark then clips out', (
      tester,
    ) async {
      await pumpTeilo(tester, const BootScreen());
      await tester.pump();
      final l10n = AppLocalizations.of(
        tester.element(find.byType(BootScreen)),
      )!;
      expect(find.byKey(const Key('boot-surface')), findsOneWidget);
      expect(find.text(l10n.bootOpening), findsOneWidget);
      expect(find.text(l10n.bootPercent(0)), findsOneWidget);

      await tester.pump(TeiloMotion.boot);
      expect(find.text(l10n.bootPercent(100)), findsOneWidget);

      await tester.pump(TeiloMotion.bootWipe);
      expect(find.byType(BootScreen), findsOneWidget);
    });

    testWidgets('reduced motion renders final state immediately', (
      tester,
    ) async {
      await pumpTeilo(tester, const BootScreen(), reducedMotion: true);
      await tester.pump();
      final l10n = AppLocalizations.of(
        tester.element(find.byType(BootScreen)),
      )!;
      expect(find.text(l10n.bootPercent(100)), findsOneWidget);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  });

  group('Boot goldens', () {
    goldenTest(
      'auth_boot',
      (context) => const BootScreen(),
      platforms: const [TargetPlatform.iOS, TargetPlatform.android],
      phases: const [0, 0.5],
      phaseDuration: BootScreen.timelineDuration,
    );
    goldenTest(
      'auth_boot_reduced',
      (context) => const BootScreen(),
      platforms: const [TargetPlatform.iOS, TargetPlatform.android],
      reducedMotion: true,
      phases: const [0],
    );
  });
}
