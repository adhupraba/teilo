import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/api/api.dart' as api;
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/push/device_registration.dart';
import 'package:teilo/core/push/push_service.dart';

import '../../support/fake_api.dart';
import '../../support/fake_push_service.dart';
import '../database/database_test_utils.dart';

final RegExp _uuidV7 = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
);

class _GatedPutApi extends FakeApi {
  final Completer<void> started = Completer<void>();
  final Completer<void> release = Completer<void>();
  int putCalls = 0;

  @override
  Future<api.Device> putDevice(
    String installationId,
    api.RegisterDeviceRequest request, {
    api.IdempotencyKey? idempotencyKey,
    api.MutationContext? context,
  }) async {
    putCalls++;
    if (putCalls == 1) {
      if (!started.isCompleted) {
        started.complete();
      }
      await release.future;
    }
    return await super.putDevice(
      installationId,
      request,
      idempotencyKey: idempotencyKey,
      context: context,
    );
  }
}

class _GatedInitPushService extends FakePushService {
  final Completer<void> initializeStarted = Completer<void>();
  final Completer<bool> initializeRelease = Completer<bool>();

  @override
  Future<bool> initialize() async {
    initializeCalls++;
    if (!initializeStarted.isCompleted) {
      initializeStarted.complete();
    }
    final result = await initializeRelease.future;
    initialized = result;
    return result;
  }
}

class _SignedInAuthController extends AuthController {
  @override
  AuthState build() => const AuthState.signedIn('user-1');
}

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

  test('DeviceAuthCredentials toString redacts the access token', () {
    const credentials = DeviceAuthCredentials(
      baseUrl: 'https://api.example.com',
      accessToken: 'secret-access-token',
    );
    expect(credentials.toString(), isNot(contains('secret-access-token')));
    expect(credentials.toString(), contains('https://api.example.com'));
  });

  group('DeviceRegistration', () {
    late AppDatabase db;
    late FakePushService push;
    late FakeApi fakeApi;
    late List<String> logs;
    late List<({String baseUrl, String installationId, String accessToken})>
    unregisters;
    String? accessToken = 'access-token-1';
    var signedIn = true;

    setUp(() {
      db = openTestDatabase();
      addTearDown(db.close);
      push = FakePushService(token: 'fcm-token-1');
      addTearDown(push.dispose);
      fakeApi = FakeApi();
      logs = <String>[];
      accessToken = 'access-token-1';
      unregisters =
          <({String baseUrl, String installationId, String accessToken})>[];
      signedIn = true;
    });

    DeviceRegistration build({
      TargetPlatform platform = TargetPlatform.iOS,
      String? Function()? currentUserId,
      Future<api.ApiClient?> Function()? apiClient,
      Future<DeviceAuthCredentials?> Function()? credentials,
      DeviceUnregisterer? unregisterer,
    }) {
      return DeviceRegistration(
        db: db,
        pushService: push,
        apiClient: () async => apiClient == null ? fakeApi : await apiClient(),
        isSignedIn: () => signedIn,
        currentUserId: currentUserId ?? () => 'user-1',
        credentials:
            credentials ??
            () async => signedIn && accessToken != null
                ? DeviceAuthCredentials(
                    baseUrl: 'https://api.example.com',
                    accessToken: accessToken!,
                  )
                : null,
        unregisterer:
            unregisterer ??
            ({
              required baseUrl,
              required installationId,
              required accessToken,
            }) async {
              unregisters.add((
                baseUrl: baseUrl,
                installationId: installationId,
                accessToken: accessToken,
              ));
            },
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
      push
        ..initializeResult = false
        ..enabled = false;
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

    test(
      'queues a token refresh received while registration is in flight',
      () async {
        await db.localMetaDao.set(LocalMetaKeys.installationId, 'install-1');
        final gated = _GatedPutApi()
          ..enqueueResult('putDevice', _device())
          ..enqueueResult('putDevice', _device(token: 'fcm-token-2'));
        final registration = DeviceRegistration(
          db: db,
          pushService: push,
          apiClient: () async => gated,
          isSignedIn: () => signedIn,
          currentUserId: () => 'user-1',
          platform: () => TargetPlatform.iOS,
          logSink: logs.add,
        );
        addTearDown(registration.dispose);
        registration.start();

        final first = registration.ensureRegistered();
        await gated.started.future;
        push.emitTokenRefresh('fcm-token-2');
        await pumpEventQueue();

        gated.release.complete();
        expect(await first, isTrue);
        for (
          var i = 0;
          i < 100 &&
              gated.calls
                      .where((call) => call.operation == 'putDevice')
                      .length <
                  2;
          i++
        ) {
          await pumpEventQueue(times: 1);
        }
        await pumpEventQueue();

        final bodies = gated.calls
            .where((call) => call.operation == 'putDevice')
            .map((call) => (call.body! as api.RegisterDeviceRequest).pushToken)
            .toList();
        expect(bodies, <String>['fcm-token-1', 'fcm-token-2']);
        expect(registration.retryPending, isFalse);
        expect(await registration.retryIfNeeded(), isFalse);

        // Re-emitting the trailing token does not loop or re-register.
        push.emitTokenRefresh('fcm-token-2');
        await pumpEventQueue();
        expect(
          gated.calls.where((call) => call.operation == 'putDevice').length,
          2,
        );
      },
    );

    test(
      'compensates a PUT that completes after sign-out with best-effort DELETE',
      () async {
        await db.localMetaDao.set(LocalMetaKeys.installationId, 'install-1');
        final gated = _GatedPutApi()..enqueueResult('putDevice', _device());
        final registration = build(apiClient: () async => gated);
        addTearDown(registration.dispose);

        final future = registration.ensureRegistered();
        await gated.started.future;
        signedIn = false;
        accessToken = null;
        registration.reset();
        gated.release.complete();

        expect(await future, isFalse);
        await pumpEventQueue();
        expect(
          gated.calls.map((call) => '${call.method} ${call.path}').toList(),
          <String>['PUT /v1/devices/install-1'],
        );
        expect(unregisters, hasLength(1));
        expect(unregisters.single.baseUrl, 'https://api.example.com');
        expect(unregisters.single.installationId, 'install-1');
        expect(unregisters.single.accessToken, 'access-token-1');
        expect(registration.retryPending, isFalse);
        expect(logs.join('\n'), isNot(contains('fcm-token-1')));
        expect(logs.join('\n'), isNot(contains('access-token-1')));
      },
    );

    test(
      'new session during in-flight PUT compensates then registers new session',
      () async {
        await db.localMetaDao.set(LocalMetaKeys.installationId, 'install-1');
        final gated = _GatedPutApi()
          ..enqueueResult('putDevice', _device())
          ..enqueueResult('putDevice', _device(token: 'fcm-token-new'));
        push.token = 'fcm-token-old';
        accessToken = 'access-token-old';
        final registration = build(apiClient: () async => gated);
        addTearDown(registration.dispose);

        final oldSession = registration.ensureRegistered();
        await gated.started.future;
        signedIn = false;
        registration.reset();
        signedIn = true;
        accessToken = 'access-token-new';
        registration.reset();
        push.token = 'fcm-token-new';
        final newSession = registration.ensureRegistered();
        gated.release.complete();

        expect(await oldSession, isFalse);
        expect(await newSession, isFalse);
        for (var i = 0; i < 100; i++) {
          final puts = gated.calls
              .where((call) => call.operation == 'putDevice')
              .length;
          if (puts >= 2 && !registration.retryPending) {
            break;
          }
          await pumpEventQueue(times: 1);
        }
        await pumpEventQueue();

        final ops = gated.calls
            .map((call) => '${call.method} ${call.path}')
            .toList();
        expect(ops, <String>[
          'PUT /v1/devices/install-1',
          'PUT /v1/devices/install-1',
        ]);
        final bodies = gated.calls
            .where((call) => call.operation == 'putDevice')
            .map((call) => (call.body! as api.RegisterDeviceRequest).pushToken)
            .toList();
        expect(bodies, <String>['fcm-token-old', 'fcm-token-new']);
        expect(unregisters, hasLength(1));
        expect(unregisters.single.accessToken, 'access-token-old');
        expect(
          gated.calls.where((call) => call.operation == 'deleteDevice'),
          isEmpty,
        );
        await pumpEventQueue();
        expect(await registration.ensureRegistered(), isTrue);
      },
    );

    test('sign-out during initialize prevents the PUT entirely', () async {
      await db.localMetaDao.set(LocalMetaKeys.installationId, 'install-1');
      final gatedPush = _GatedInitPushService();
      addTearDown(gatedPush.dispose);
      final registration = DeviceRegistration(
        db: db,
        pushService: gatedPush,
        apiClient: () async => fakeApi,
        isSignedIn: () => signedIn,
        currentUserId: () => 'user-1',
        platform: () => TargetPlatform.iOS,
        logSink: logs.add,
      );
      addTearDown(registration.dispose);

      final future = registration.ensureRegistered();
      await gatedPush.initializeStarted.future;
      signedIn = false;
      registration.reset();
      gatedPush.initializeRelease.complete(true);

      expect(await future, isFalse);
      expect(fakeApi.calls, isEmpty);
    });

    test(
      'api client lookup failure is swallowed and marks retry pending',
      () async {
        await db.localMetaDao.set(LocalMetaKeys.installationId, 'install-1');
        final registration = build(
          apiClient: () async => throw StateError('unmounted ref read'),
        );
        addTearDown(registration.dispose);

        expect(await registration.ensureRegistered(), isFalse);
        expect(registration.retryPending, isTrue);
        expect(logs.join('\n'), isNot(contains('unmounted ref read')));
      },
    );

    test(
      'provider disposal during initialize completes safely without API calls',
      () async {
        final gatedPush = _GatedInitPushService();
        addTearDown(gatedPush.dispose);
        final container = ProviderContainer(
          overrides: <Override>[
            appDatabaseProvider.overrideWithValue(db),
            pushServiceProvider.overrideWithValue(gatedPush),
            authControllerProvider.overrideWith(_SignedInAuthController.new),
          ],
        );
        final subscription = container.listen(
          deviceRegistrationProvider,
          (previous, next) {},
        );
        final registration = container.read(deviceRegistrationProvider);
        final future = registration.ensureRegistered();
        await gatedPush.initializeStarted.future;

        subscription.close();
        container.dispose();
        gatedPush.initializeRelease.complete(true);

        expect(await future, isFalse);
        await pumpEventQueue();
        expect(fakeApi.calls, isEmpty);
        expect(registration.isDisposed, isTrue);
      },
    );
  });
}
