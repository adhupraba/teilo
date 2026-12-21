import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/api/models/models.dart';
import 'package:teilo/core/push/push_service.dart';

class _FakePlatform implements PushPlatform {
  new({
    this.initializeError,
    this.requestPermissionResult = PushPermissionStatus.granted,
    this.initialMessage,
  });

  Error? initializeError;
  PushPermissionStatus permissionStatusResult =
      PushPermissionStatus.notDetermined;
  PushPermissionStatus requestPermissionResult;
  String? token = 'fcm-token-secret';
  PushMessage? initialMessage;
  Future<PushMessage?> Function()? initialMessageLoader;
  int initializeCalls = 0;
  int permissionStatusCalls = 0;
  int requestPermissionCalls = 0;
  int foregroundOptionsCalls = 0;

  final StreamController<PushMessage> foreground =
      StreamController<PushMessage>.broadcast();
  final StreamController<PushMessage> opened =
      StreamController<PushMessage>.broadcast();
  final StreamController<String> tokenRefresh =
      StreamController<String>.broadcast();

  @override
  Future<bool> initialize() async {
    initializeCalls++;
    final error = initializeError;
    if (error != null) {
      throw error;
    }
    return true;
  }

  @override
  Future<PushPermissionStatus> permissionStatus() async {
    permissionStatusCalls++;
    return permissionStatusResult;
  }

  @override
  Future<PushPermissionStatus> requestPermission() async {
    requestPermissionCalls++;
    return requestPermissionResult;
  }

  @override
  Future<String?> getToken() async => token;

  @override
  Stream<String> onTokenRefresh() => tokenRefresh.stream;

  @override
  Stream<PushMessage> onForegroundMessage() => foreground.stream;

  @override
  Stream<PushMessage> onMessageOpenedApp() => opened.stream;

  @override
  Future<PushMessage?> getInitialMessage() {
    final loader = initialMessageLoader;
    return loader != null
        ? loader()
        : Future<PushMessage?>.syncValue(initialMessage);
  }

  @override
  Future<void> configureForegroundPresentation() async {
    foregroundOptionsCalls++;
  }
}

void main() {
  group('FcmPushService', () {
    test('initializes disabled when Firebase config is unavailable', () async {
      final logs = <String>[];
      final platform = _FakePlatform(
        initializeError: StateError(
          'missing config for secret@example.com token=fcm-token-secret',
        ),
      );
      final service = FcmPushService(platform: platform, logSink: logs.add);

      expect(await service.initialize(), isFalse);
      expect(await service.initialize(), isFalse);
      expect(platform.initializeCalls, 1);
      expect(await service.permissionStatus(), PushPermissionStatus.unknown);
      expect(await service.requestPermission(), PushPermissionStatus.unknown);
      expect(platform.requestPermissionCalls, 0);
      expect(await service.getToken(), isNull);
      expect(await service.foregroundMessages().isEmpty, isTrue);
      expect(await service.tappedMessages().isEmpty, isTrue);
      expect(await service.onTokenRefresh().isEmpty, isTrue);

      final combined = logs.join('\n');
      expect(combined, isNot(contains('fcm-token-secret')));
      expect(combined, isNot(contains('secret@example.com')));
      expect(combined, isNot(contains('StateError(')));
    });

    test(
      'initialization is idempotent and configures no foreground alert',
      () async {
        final platform = _FakePlatform();
        final service = FcmPushService(platform: platform);

        expect(await service.initialize(), isTrue);
        expect(await service.initialize(), isTrue);
        expect(platform.initializeCalls, 1);
        expect(platform.foregroundOptionsCalls, 1);
        // Initialization never requests notification permission.
        expect(platform.requestPermissionCalls, 0);
      },
    );

    test(
      'maps permission statuses and requests permission deliberately',
      () async {
        final platform = _FakePlatform(
          requestPermissionResult: PushPermissionStatus.denied,
        );
        final service = FcmPushService(platform: platform);
        await service.initialize();

        expect(
          await service.permissionStatus(),
          PushPermissionStatus.notDetermined,
        );
        expect(await service.requestPermission(), PushPermissionStatus.denied);
        expect(platform.requestPermissionCalls, 1);
      },
    );

    test('exposes foreground, token refresh, and tapped streams including '
        'initial tap', () async {
      const initial = PushMessage(
        data: <String, String>{'type': 'expense_added', 'group_id': 'g1'},
        title: 'Lisbon Weekend',
        body: 'Bob added Dinner',
      );
      final platform = _FakePlatform(initialMessage: initial);
      final service = FcmPushService(platform: platform);
      await service.initialize();

      final foreground = <PushMessage>[];
      final foregroundSub = service.foregroundMessages().listen(foreground.add);
      final tapped = <PushMessage>[];
      final tappedSub = service.tappedMessages().listen(tapped.add);
      final tokens = <String>[];
      final tokenSub = service.onTokenRefresh().listen(tokens.add);
      await pumpEventQueue();

      const message = PushMessage(data: <String, String>{'type': 'sync'});
      platform.foreground.add(message);
      platform.opened.add(message);
      platform.tokenRefresh.add('new-token');
      await pumpEventQueue();

      expect(foreground, <PushMessage>[message]);
      expect(tapped, hasLength(2));
      expect(tapped.first, same(initial));
      expect(tapped.last, same(message));
      expect(tokens, <String>['new-token']);
      expect(await service.getToken(), 'fcm-token-secret');

      await foregroundSub.cancel();
      await tappedSub.cancel();
      await tokenSub.cancel();
      await platform.foreground.close();
      await platform.opened.close();
      await platform.tokenRefresh.close();
    });

    test('subscribes live taps before the initial message resolves', () async {
      final gate = Completer<PushMessage?>();
      final platform = _FakePlatform()
        ..initialMessageLoader = () => gate.future;
      final service = FcmPushService(platform: platform);
      await service.initialize();

      final received = <PushMessage>[];
      final sub = service.tappedMessages().listen(received.add);
      await pumpEventQueue();
      const live = PushMessage(
        data: <String, String>{'type': 'member_joined', 'group_id': 'g1'},
      );
      platform.opened.add(live);
      await pumpEventQueue();
      expect(received, <PushMessage>[live]);

      const initial = PushMessage(
        data: <String, String>{'type': 'expense_added', 'group_id': 'g1'},
      );
      gate.complete(initial);
      await pumpEventQueue();
      expect(received, <PushMessage>[live, initial]);

      await sub.cancel();
      await platform.foreground.close();
      await platform.opened.close();
      await platform.tokenRefresh.close();
    });

    test(
      'stream failures are non-fatal and never log payload values',
      () async {
        final logs = <String>[];
        final platform = _FakePlatform();
        final service = FcmPushService(platform: platform, logSink: logs.add);
        await service.initialize();

        final errors = <Object>[];
        final sub = service.foregroundMessages().listen(
          (_) {},
          onError: errors.add,
        );
        await pumpEventQueue();
        platform.foreground.addError(
          StateError('malformed payload Dinner amount=4500 token=tok'),
        );
        await pumpEventQueue();
        await sub.cancel();

        final combined = logs.join('\n');
        expect(combined, isNot(contains('Dinner')));
        expect(combined, isNot(contains('4500')));
        expect(combined, isNot(contains('tok')));
        await platform.foreground.close();
        await platform.opened.close();
        await platform.tokenRefresh.close();
      },
    );
  });

  group('PushMessage parsing and redaction', () {
    test('maps RemoteMessage notification and data robustly', () {
      final message = pushMessageFromRemote(
        const RemoteMessage(
          messageId: 'm1',
          data: <String, dynamic>{
            'type': 'comment_added',
            'group_id': 'g1',
            'expense_id': 'e1',
            'count': 2,
          },
          notification: RemoteNotification(
            title: 'Lisbon Weekend',
            body: 'Bob commented on Dinner',
          ),
        ),
      );

      expect(message.messageId, 'm1');
      expect(message.type, 'comment_added');
      expect(message.data['group_id'], 'g1');
      expect(message.data['count'], '2');
      expect(message.title, 'Lisbon Weekend');
      expect(message.body, 'Bob commented on Dinner');
    });

    test('handles missing notification and null data values', () {
      final message = pushMessageFromRemote(
        const RemoteMessage(
          data: <String, dynamic>{'type': 'sync', 'nullable': null},
        ),
      );
      expect(message.title, isNull);
      expect(message.body, isNull);
      expect(message.data, <String, String>{'type': 'sync'});
    });

    test('toString redacts push tokens and visible notification text', () {
      const message = PushMessage(
        data: <String, String>{
          'type': 'expense_added',
          'group_id': 'g1',
          'description': 'Dinner amount=4500',
        },
        title: 'Bob · Lisbon Weekend',
        body: 'Bob added Dinner · €45.00',
      );
      expect(message.toString(), isNot(contains('Dinner')));
      expect(message.toString(), isNot(contains('4500')));
      expect(message.toString(), isNot(contains('Lisbon')));

      const request = RegisterDeviceRequest(
        platform: 'ios',
        pushToken: 'fcm-token-secret',
      );
      expect(request.toString(), isNot(contains('fcm-token-secret')));
      expect(request.toString(), isNot(contains('push_token')));

      final device = Device(
        id: 'd1',
        userId: 'user-1',
        platform: 'android',
        pushToken: 'fcm-token-secret',
        createdAt: DateTime.utc(2026, 12, 19),
        updatedAt: DateTime.utc(2026, 12, 19),
      );
      expect(device.toString(), isNot(contains('fcm-token-secret')));
    });
  });
}
