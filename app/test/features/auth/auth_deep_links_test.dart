import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/app/app_links_service.dart';
import 'package:teilo/app/deeplinks.dart';
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/features/auth/presentation/check_email_screen.dart';
import 'package:teilo/features/auth/presentation/reset_password_screen.dart';

import '../../app/router_test_helpers.dart';

class FakeAppLinksPlatform implements AppLinksPlatform {
  final StreamController<Uri> controller = StreamController<Uri>.broadcast();
  Uri? initial;
  Exception? initialError;
  Exception? streamError;
  int initialCalls = 0;

  @override
  Future<Uri?> getInitialLink() async {
    initialCalls++;
    final error = initialError;
    if (error != null) {
      throw error;
    }
    return initial;
  }

  @override
  Stream<Uri> get uriLinkStream {
    final error = streamError;
    if (error != null) {
      return Stream<Uri>.error(error);
    }
    return controller.stream;
  }

  Future<void> dispose() => controller.close();
}

void main() {
  group('AppLinksService', () {
    test(
      'forwards initial link and stream for auth callback and reset',
      () async {
        final platform = FakeAppLinksPlatform()
          ..initial = Uri.parse('teilo://auth/callback?code=callback-code');
        final logs = <String>[];
        final service = AppLinksService(platform: platform, logSink: logs.add);
        addTearDown(platform.dispose);
        addTearDown(service.dispose);

        final initial = await service.initialLink();
        expect(initial, Uri.parse('teilo://auth/callback?code=callback-code'));
        expect(platform.initialCalls, 1);
        expect(await service.initialLink(), initial);

        final events = <Uri>[];
        final sub = service.links.listen(events.add);
        addTearDown(sub.cancel);
        final reset = Uri.parse(
          'https://api.teilo.app/reset-password?code=reset-456&token=secret-token',
        );
        platform.controller.add(reset);
        await pumpEventQueue();

        expect(events, [reset]);
        expect(logs, isEmpty);
        expect(logs.join('\n'), isNot(contains('secret-token')));
      },
    );

    test('surfaces errors only as runtime types and no token logs', () async {
      final platform = FakeAppLinksPlatform()
        ..initialError = Exception('secret-invite-token')
        ..streamError = Exception('reset-token-789');
      final logs = <String>[];
      final service = AppLinksService(platform: platform, logSink: logs.add);
      addTearDown(platform.dispose);

      expect(await service.initialLink(), isNull);
      final sub = service.links.listen((_) {});
      addTearDown(sub.cancel);
      await pumpEventQueue();
      await service.dispose();

      expect(logs.join('\n'), isNot(contains('secret-invite-token')));
      expect(logs.join('\n'), isNot(contains('reset-token-789')));
      expect(logs.every((line) => line.contains('app-links:')), isTrue);
    });

    test('dispose is idempotent and cancels subscription', () async {
      final platform = FakeAppLinksPlatform();
      final service = AppLinksService(platform: platform);
      addTearDown(platform.dispose);

      final sub = service.links.listen((_) {});
      addTearDown(sub.cancel);
      await service.dispose();
      await service.dispose();
      expect(await service.initialLink(), isNull);
    });
  });

  group('Auth deep link routing', () {
    testWidgets('initial reset link opens Reset password with query', (
      tester,
    ) async {
      final listener = TestAppLinkListener(
        initial: Uri.parse('teilo://reset-password?code=reset-456'),
      );
      addTearDown(listener.dispose);

      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedOut(),
        bootState: const BootState.readySignedOut(),
        extraOverrides: [appLinkListenerProvider.overrideWithValue(listener)],
      );
      await tester.pumpAndSettle();

      expect(harness.path, '/reset-password');
      expect(harness.uri.queryParameters['code'], 'reset-456');
      expect(find.byType(ResetPasswordScreen), findsOneWidget);
    });

    testWidgets('signed-out auth callback routes to Check email flow', (
      tester,
    ) async {
      final listener = TestAppLinkListener();
      addTearDown(listener.dispose);
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedOut(),
        bootState: const BootState.readySignedOut(),
        extraOverrides: [appLinkListenerProvider.overrideWithValue(listener)],
      );

      listener.emit(Uri.parse('https://teilo.app/auth/callback?code=abc-123'));
      await tester.pumpAndSettle();

      expect(harness.path, '/check-email');
      expect(find.byType(CheckEmailScreen), findsOneWidget);
    });

    testWidgets('signed-in auth callback and reset links route to Groups', (
      tester,
    ) async {
      final listener = TestAppLinkListener();
      addTearDown(listener.dispose);
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
        extraOverrides: [appLinkListenerProvider.overrideWithValue(listener)],
      );

      listener.emit(Uri.parse('teilo://auth/callback?code=abc-123'));
      await tester.pumpAndSettle();
      expect(harness.path, '/groups');

      listener.emit(Uri.parse('teilo://reset-password?code=reset-456'));
      await tester.pumpAndSettle();
      expect(harness.path, '/groups');
    });
  });
}
