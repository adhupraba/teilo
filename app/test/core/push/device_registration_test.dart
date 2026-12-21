import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/api/api.dart' as api;
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/push/device_registration.dart';

import '../../support/fake_api.dart';
import '../../support/fake_push_service.dart';
import '../database/database_test_utils.dart';

final RegExp _uuidV7 = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
);

api.Device _device({
  String id = 'install-1',
  String platform = 'ios',
  String token = 'fcm-token-1',
}) {
  return api.Device(
    id: id,
    userId: 'user-1',
    platform: platform,
    pushToken: token,
    createdAt: DateTime.utc(2026, 12, 19),
    updatedAt: DateTime.utc(2026, 12, 19),
  );
}

void main() {
  group('pushPlatformFor', () {
    test('maps Android and iOS and rejects unsupported platforms', () {
      expect(pushPlatformFor(TargetPlatform.android), 'android');
      expect(pushPlatformFor(TargetPlatform.iOS), 'ios');
      expect(pushPlatformFor(TargetPlatform.linux), isNull);
      expect(pushPlatformFor(TargetPlatform.macOS), isNull);
    });
  });

  group('DeviceRegistration', () {
    late AppDatabase db;
    late FakePushService push;
    late FakeApi fakeApi;
    late List<String> logs;
    var signedIn = true;

    setUp(() {
      db = openTestDatabase();
      push = FakePushService(token: 'fcm-token-1');
      fakeApi = FakeApi();
      logs = <String>[];
      signedIn = true;
    });

    tearDown(() async {
      await push.dispose();
      await db.close();
    });

    DeviceRegistration build({
      TargetPlatform platform = TargetPlatform.iOS,
      String? Function()? currentUserId,
      Future<api.ApiClient?> Function()? apiClient,
    }) {
      return DeviceRegistration(
        db: db,
        pushService: push,
        apiClient: () async => apiClient == null ? fakeApi : await apiClient(),
        isSignedIn: () => signedIn,
        currentUserId: currentUserId ?? () => 'user-1',
        platform: () => platform,
        logSink: logs.add,
      );
    }

    test('registers once with a stable UUIDv7 installation id', () async {
      fakeApi.enqueueResult('putDevice', _device());
      final registration = build();
      addTearDown(registration.dispose);

      expect(await registration.ensureRegistered(), isTrue);
      await pumpEventQueue();

      expect(fakeApi.calls, hasLength(1));
      final call = fakeApi.calls.single;
      expect(call.operation, 'putDevice');
      expect(call.method, 'PUT');
      final installationId = call.path.replaceFirst('/v1/devices/', '');
      expect(installationId, matches(_uuidV7));
      expect(
        await db.localMetaDao.get(LocalMetaKeys.installationId),
        installationId,
      );
      final body = call.body! as api.RegisterDeviceRequest;
      expect(body.platform, 'ios');
      expect(body.pushToken, 'fcm-token-1');

      // A second call with the same token and identity does not re-register.
      expect(await registration.ensureRegistered(), isTrue);
      expect(fakeApi.calls, hasLength(1));

      // A new instance reuses the persisted installation id.
      fakeApi.enqueueResult('putDevice', _device());
      final second = build();
      addTearDown(second.dispose);
      expect(await second.ensureRegistered(), isTrue);
      expect(fakeApi.calls, hasLength(2));
      expect(fakeApi.calls.last.path, '/v1/devices/$installationId');
    });

    test(
      'uses the existing installation id and maps Android platform',
      () async {
        await db.localMetaDao.set(
          LocalMetaKeys.installationId,
          'install-existing',
        );
        fakeApi.enqueueResult('putDevice', _device(platform: 'android'));
        final registration = build(platform: TargetPlatform.android);
        addTearDown(registration.dispose);

        expect(await registration.ensureRegistered(), isTrue);
        final call = fakeApi.calls.single;
        expect(call.path, '/v1/devices/install-existing');
        final body = call.body! as api.RegisterDeviceRequest;
        expect(body.platform, 'android');
        expect(body.pushToken, 'fcm-token-1');
      },
    );

    test('skips unsupported platforms without calling the API', () async {
      final registration = build(platform: TargetPlatform.linux);
      addTearDown(registration.dispose);

      expect(await registration.ensureRegistered(), isFalse);
      expect(fakeApi.calls, isEmpty);
      expect(push.getTokenCalls, 1);
    });

    test(
      'token refresh re-registers with the new token without duplicate calls',
      () async {
        await db.localMetaDao.set(LocalMetaKeys.installationId, 'install-1');
        fakeApi
          ..enqueueResult('putDevice', _device())
          ..enqueueResult('putDevice', _device(token: 'fcm-token-2'));
        final registration = build();
        addTearDown(registration.dispose);
        registration.start();

        expect(await registration.ensureRegistered(), isTrue);
        expect(
          (fakeApi.calls.single.body! as api.RegisterDeviceRequest).pushToken,
          'fcm-token-1',
        );

        push.emitTokenRefresh('fcm-token-2');
        await pumpEventQueue();
        await pumpEventQueue();

        expect(fakeApi.calls, hasLength(2));
        expect(
          (fakeApi.calls.last.body! as api.RegisterDeviceRequest).pushToken,
          'fcm-token-2',
        );

        // Re-emitting the same token does not re-register again.
        push.emitTokenRefresh('fcm-token-2');
        await pumpEventQueue();
        await pumpEventQueue();
        expect(fakeApi.calls, hasLength(2));
      },
    );

    test(
      'failed registration retries only on demand, not in an idle loop',
      () async {
        await db.localMetaDao.set(LocalMetaKeys.installationId, 'install-1');
        fakeApi
          ..enqueueError('putDevice', const api.NetworkFailure())
          ..enqueueResult('putDevice', _device());
        final registration = build();
        addTearDown(registration.dispose);

        expect(await registration.ensureRegistered(), isFalse);
        expect(fakeApi.calls, hasLength(1));
        expect(logs.join('\n'), isNot(contains('fcm-token-1')));

        await pumpEventQueue();
        expect(fakeApi.calls, hasLength(1));

        expect(await registration.retryIfNeeded(), isTrue);
        expect(fakeApi.calls, hasLength(2));
        expect(await registration.retryIfNeeded(), isFalse);
        expect(fakeApi.calls, hasLength(2));
      },
    );

    test(
      'missing token marks retry pending and retries when token appears',
      () async {
        await db.localMetaDao.set(LocalMetaKeys.installationId, 'install-1');
        push.token = null;
        fakeApi.enqueueResult('putDevice', _device());
        final registration = build();
        addTearDown(registration.dispose);

        expect(await registration.ensureRegistered(), isFalse);
        expect(fakeApi.calls, isEmpty);

        push.token = 'fcm-token-1';
        expect(await registration.retryIfNeeded(), isTrue);
        expect(fakeApi.calls, hasLength(1));
      },
    );

    test('disabled push service does not register or retry', () async {
      push = FakePushService(initializeResult: false, enabled: false);
      final registration = build();
      addTearDown(registration.dispose);

      expect(await registration.ensureRegistered(), isFalse);
      expect(await registration.retryIfNeeded(), isFalse);
      expect(fakeApi.calls, isEmpty);
    });

    test(
      'signed-out sessions do not register and reset allows re-register',
      () async {
        await db.localMetaDao.set(LocalMetaKeys.installationId, 'install-1');
        signedIn = false;
        final registration = build();
        addTearDown(registration.dispose);

        expect(await registration.ensureRegistered(), isFalse);
        expect(fakeApi.calls, isEmpty);

        signedIn = true;
        fakeApi.enqueueResult('putDevice', _device());
        expect(await registration.ensureRegistered(), isTrue);
        expect(fakeApi.calls, hasLength(1));

        // Sign-out reset clears cached identity; AuthController owns DELETE.
        registration.reset();
        fakeApi.enqueueResult('putDevice', _device());
        expect(await registration.ensureRegistered(), isTrue);
        expect(fakeApi.calls, hasLength(2));
        expect(
          fakeApi.calls.where((call) => call.operation == 'deleteDevice'),
          isEmpty,
        );
      },
    );

    test(
      'failure logs never contain tokens, emails, or expense text',
      () async {
        await db.localMetaDao.set(LocalMetaKeys.installationId, 'install-1');
        fakeApi.enqueueError(
          'putDevice',
          const api.ValidationFailure(
            problem: api.Problem(
              type: 'about:blank',
              title: 'Validation failed',
              status: 422,
              code: 'validation_error',
              detail: 'bob@example.com Dinner 4500 token=fcm-token-1',
            ),
          ),
        );
        final registration = build();
        addTearDown(registration.dispose);

        expect(await registration.ensureRegistered(), isFalse);
        final combined = logs.join('\n');
        expect(combined, isNot(contains('fcm-token-1')));
        expect(combined, isNot(contains('bob@example.com')));
        expect(combined, isNot(contains('Dinner')));
        expect(combined, isNot(contains('4500')));
      },
    );
  });
}
