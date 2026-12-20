import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/api/api.dart';
import 'package:teilo/core/time/time.dart';

import '../../support/fake_clock.dart';
import 'test_fixtures.dart';
import 'test_helpers.dart';

({DioSseConnection connection, TestApiAdapter adapter, FakeClock clock})
_buildConnection() {
  final clock = FakeClock();
  final adapter = TestApiAdapter();
  final client = DioClient(
    baseUrl: 'https://api.example.com',
    tokenProvider: ScriptedTokenProvider(token: 'sse-access-token'),
    onSignOut: () async {},
    adapter: adapter,
    debugLogging: false,
    clock: clock,
    timers: clock.timers,
  );
  final connection = DioSseConnection(
    dio: client.dio,
    clock: clock,
    timers: clock.timers,
  );
  return (connection: connection, adapter: adapter, clock: clock);
}

void main() {
  test('operational timings define the required timeouts and SSE backoff', () {
    expect(OperationalTimings.sseReconnectBackoff, const <Duration>[
      Duration(seconds: 1),
      Duration(seconds: 2),
      Duration(seconds: 5),
      Duration(seconds: 15),
      Duration(seconds: 30),
    ]);
    expect(OperationalTimings.connectTimeout, greaterThan(Duration.zero));
    expect(OperationalTimings.sendTimeout, greaterThan(Duration.zero));
    expect(OperationalTimings.receiveTimeout, greaterThan(Duration.zero));
  });

  group('DioSseConnection', () {
    test(
      'parses cursor events, ignores heartbeats and comments, emits connected',
      () async {
        final env = _buildConnection();
        final controller = StreamController<List<int>>();
        env.adapter.enqueueStream(controller.stream);
        final cursors = <CursorEvent>[];
        final connected = <bool>[];
        env.connection.cursorEvents.listen(cursors.add);
        env.connection.connected.listen(connected.add);

        await env.connection.start();
        await pumpEventQueue();

        expect(env.adapter.requests, hasLength(1));
        final request = env.adapter.requests.single;
        expect(request.method, 'GET');
        expect(request.path, '/v1/sync/watch');
        expect(request.header('Authorization'), 'Bearer sse-access-token');
        expect(request.header('Accept'), 'text/event-stream');
        expect(connected, [true]);

        controller
          ..add(utf8.encode(': heartbeat\n\n'))
          ..add(utf8.encode('event: cursor\ndata: {"seq": 12}\n\n'))
          ..add(utf8.encode('event: cursor\ndata: {"seq":'))
          ..add(utf8.encode(' 13}\n\n'))
          ..add(utf8.encode('event: other\ndata: {"seq": 99}\n\n'))
          ..add(utf8.encode('event: cursor\ndata: not-json\n\n'))
          ..add(utf8.encode(': another heartbeat\n\n'));
        await pumpEventQueue();

        expect(cursors.map((event) => event.seq).toList(), [12, 13]);

        await controller.close();
        await pumpEventQueue();

        expect(connected, [true, false]);
        await env.connection.dispose();
        env.clock.advance(const Duration(seconds: 5));
        await pumpEventQueue();
        expect(env.adapter.requests, hasLength(1));
      },
    );

    test(
      'reconnect backoff escalates 1s, 2s, 5s, 15s, 30s and caps at 30s',
      () async {
        final env = _buildConnection();
        for (var i = 0; i < 7; i++) {
          env.adapter.enqueueThrow(
            DioExceptionType.connectionError,
            error: Exception('offline'),
          );
        }

        await env.connection.start();
        await pumpEventQueue();
        expect(env.adapter.requests, hasLength(1));

        env.clock.advance(const Duration(seconds: 1));
        await pumpEventQueue();
        expect(env.adapter.requests, hasLength(2));

        env.clock.advance(const Duration(seconds: 2));
        await pumpEventQueue();
        expect(env.adapter.requests, hasLength(3));

        env.clock.advance(const Duration(seconds: 5));
        await pumpEventQueue();
        expect(env.adapter.requests, hasLength(4));

        env.clock.advance(const Duration(seconds: 15));
        await pumpEventQueue();
        expect(env.adapter.requests, hasLength(5));

        env.clock.advance(const Duration(seconds: 30));
        await pumpEventQueue();
        expect(env.adapter.requests, hasLength(6));

        env.clock.advance(const Duration(seconds: 29));
        await pumpEventQueue();
        expect(env.adapter.requests, hasLength(6));

        env.clock.advance(const Duration(seconds: 1));
        await pumpEventQueue();
        expect(env.adapter.requests, hasLength(7));

        await env.connection.dispose();
      },
    );

    test(
      'successful connection resets backoff for the next reconnect',
      () async {
        final env = _buildConnection();
        final controller = StreamController<List<int>>();
        env.adapter
          ..enqueueThrow(
            DioExceptionType.connectionError,
            error: Exception('offline'),
          )
          ..enqueueStream(controller.stream)
          ..enqueueThrow(
            DioExceptionType.connectionError,
            error: Exception('offline again'),
          );

        await env.connection.start();
        await pumpEventQueue();
        expect(env.adapter.requests, hasLength(1));

        env.clock.advance(const Duration(seconds: 1));
        await pumpEventQueue();
        expect(env.adapter.requests, hasLength(2));

        await controller.close();
        await pumpEventQueue();

        env.clock.advance(const Duration(seconds: 1));
        await pumpEventQueue();
        expect(env.adapter.requests, hasLength(3));

        await env.connection.dispose();
      },
    );

    test('dispose cancels pending reconnect timers', () async {
      final env = _buildConnection();
      env.adapter
        ..enqueueThrow(DioExceptionType.connectionError)
        ..enqueueJson(profileJson);

      await env.connection.start();
      await pumpEventQueue();
      expect(env.adapter.requests, hasLength(1));

      await env.connection.dispose();
      env.clock.advance(const Duration(minutes: 5));
      await pumpEventQueue();

      expect(env.adapter.requests, hasLength(1));
      await expectLater(env.connection.start(), completes);
      expect(env.adapter.requests, hasLength(1));
    });

    test('dispose cancels an active stream subscription', () async {
      final env = _buildConnection();
      final controller = StreamController<List<int>>();
      env.adapter.enqueueStream(controller.stream);
      final connected = <bool>[];
      env.connection.connected.listen(connected.add);

      await env.connection.start();
      await pumpEventQueue();
      expect(connected, [true]);

      await env.connection.dispose();
      await pumpEventQueue();
      expect(connected, [true, false]);
      await controller.close();
      await pumpEventQueue();
    });
  });
}
