import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'scripted_api_server.dart';

Future<void> _waitFor(bool Function() condition) async {
  for (var i = 0; i < 200 && !condition(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  expect(condition(), isTrue, reason: 'condition did not become true');
}

void main() {
  group('ScriptedApiServer', () {
    test('binds loopback on an ephemeral port and serves defaults', () async {
      final server = await ScriptedApiServer.start();
      addTearDown(server.close);
      expect(server.baseUrl, matches(RegExp(r'^http://127\.0\.0\.1:\d+$')));
      expect(server.port, greaterThan(0));
      expect(server.isClosed, isFalse);

      final client = HttpClient();
      addTearDown(() => client.close(force: true));

      Future<(int, Map<String, dynamic>)> fetch(String path) async {
        final request = await client.getUrl(
          Uri.parse('${server.baseUrl}$path'),
        );
        request.headers.set(HttpHeaders.acceptHeader, 'application/json');
        final response = await request.close();
        final text = await utf8.decoder.bind(response).join();
        return (response.statusCode, jsonDecode(text) as Map<String, dynamic>);
      }

      final health = await fetch('/healthz');
      expect(health.$1, 200);
      expect(health.$2['status'], 'ok');

      final ready = await fetch('/readyz');
      expect(ready.$1, 200);
      expect(ready.$2['status'], 'ready');

      final config = await fetch('/v1/config');
      expect(config.$1, 200);
      expect(config.$2['api_version'], 'v1');
      expect(
        (config.$2['auth'] as Map<String, dynamic>)['url'],
        'https://auth.example.com',
      );

      expect(server.recordedRequests.map((request) => request.path), [
        '/healthz',
        '/readyz',
        '/v1/config',
      ]);
      expect(server.handlerErrors, isEmpty);
    });

    test(
      'records method, path, query, headers, body and idempotency key',
      () async {
        final server = await ScriptedApiServer.start();
        addTearDown(server.close);
        final dio = Dio(BaseOptions(baseUrl: server.baseUrl));
        addTearDown(() => dio.close(force: true));

        server.enqueueJson(
          'POST',
          '/v1/groups',
          <String, dynamic>{'id': 'g1'},
          statusCode: 201,
          headers: <String, String>{'X-Trace': 'trace-1'},
        );
        final response = await dio.post<dynamic>(
          '/v1/groups',
          queryParameters: <String, dynamic>{'dry_run': true},
          data: <String, dynamic>{'id': 'g1', 'name': 'Trip'},
          options: Options(
            headers: <String, dynamic>{
              'Idempotency-Key': 'op-key-1',
              'Authorization': 'Bearer access-token-1',
            },
          ),
        );

        expect(response.statusCode, 201);
        expect(response.data, <String, dynamic>{'id': 'g1'});
        expect(response.headers.value('x-trace'), 'trace-1');

        final recorded = server.recordedRequests.single;
        expect(recorded.method, 'POST');
        expect(recorded.path, '/v1/groups');
        expect(recorded.query, <String, String>{'dry_run': 'true'});
        expect(recorded.header('Idempotency-Key'), 'op-key-1');
        expect(recorded.header('idempotency-key'), 'op-key-1');
        expect(recorded.idempotencyKey, 'op-key-1');
        expect(recorded.authorization, 'Bearer access-token-1');
        expect(recorded.contentType, contains('application/json'));
        expect(recorded.bodyText, isNotEmpty);
        expect(recorded.decodedBody, <String, dynamic>{
          'id': 'g1',
          'name': 'Trip',
        });
      },
    );

    test(
      'supports queued responses, route handlers, problems and errors',
      () async {
        final server = await ScriptedApiServer.start();
        addTearDown(server.close);
        final dio = Dio(
          BaseOptions(baseUrl: server.baseUrl, validateStatus: (_) => true),
        );
        addTearDown(() => dio.close(force: true));

        server
          ..enqueueJson('GET', '/v1/me', <String, dynamic>{'step': 1})
          ..enqueueJson('GET', '/v1/me', <String, dynamic>{'step': 2})
          ..enqueueProblem('PATCH', '/v1/groups/g2', <String, dynamic>{
            'type': 'https://teilo.example.com/problems/conflict',
            'title': 'Conflict',
            'status': 409,
            'code': 'conflict_version',
            'actor_id': 'user-2',
            'current_version': 4,
            'current_deleted': false,
          }, statusCode: 409)
          ..onRequest('PATCH', '/v1/groups/g1', (request) async {
            return ScriptedHttpResponse.json(<String, dynamic>{
              'echo': request.decodedBody,
              'header': request.idempotencyKey,
            });
          })
          ..onRequest(
            'GET',
            '/v1/boom',
            (_) => throw StateError('handler failed'),
          );

        final first = await dio.get<dynamic>('/v1/me');
        final second = await dio.get<dynamic>('/v1/me');
        expect(first.data, <String, dynamic>{'step': 1});
        expect(second.data, <String, dynamic>{'step': 2});

        final patched = await dio.patch<dynamic>(
          '/v1/groups/g1',
          data: <String, dynamic>{'name': 'Trip'},
          options: Options(
            headers: <String, dynamic>{'Idempotency-Key': 'op-1'},
          ),
        );
        expect(patched.data, <String, dynamic>{
          'echo': <String, dynamic>{'name': 'Trip'},
          'header': 'op-1',
        });

        final conflict = await dio.patch<dynamic>(
          '/v1/groups/g2',
          data: <String, dynamic>{'name': 'Trip'},
        );
        expect(conflict.statusCode, 409);
        expect(
          conflict.headers.value('content-type'),
          startsWith('application/problem+json'),
        );
        expect(conflict.data, <String, dynamic>{
          'type': 'https://teilo.example.com/problems/conflict',
          'title': 'Conflict',
          'status': 409,
          'code': 'conflict_version',
          'actor_id': 'user-2',
          'current_version': 4,
          'current_deleted': false,
        });

        final boom = await dio.get<dynamic>('/v1/boom');
        expect(boom.statusCode, 500);
        expect((boom.data as Map<String, dynamic>)['code'], 'handler_error');
        expect(
          (boom.data as Map<String, dynamic>).values.join(' '),
          isNot(contains('handler failed')),
        );
        expect(server.handlerErrors, hasLength(1));
        expect(server.handlerErrors.single, isA<StateError>());

        final missing = await dio.get<dynamic>('/v1/does-not-exist');
        expect(missing.statusCode, 404);
        expect((missing.data as Map<String, dynamic>)['code'], 'not_found');
      },
    );

    test('streams SSE frames and disconnects clients cleanly', () async {
      final server = await ScriptedApiServer.start();
      addTearDown(server.close);
      final client = HttpClient();
      addTearDown(() => client.close(force: true));

      final request = await client.getUrl(
        Uri.parse('${server.baseUrl}/v1/sync/watch'),
      );
      request.headers.set(HttpHeaders.acceptHeader, 'text/event-stream');
      final response = await request.close();
      expect(response.statusCode, 200);
      expect(response.headers.contentType?.mimeType, 'text/event-stream');

      await server.waitForSseClients();
      expect(server.activeSseClientCount, 1);

      final buffer = StringBuffer();
      final done = Completer<void>();
      final subscription = response
          .transform(utf8.decoder)
          .listen(
            buffer.write,
            onDone: () {
              if (!done.isCompleted) {
                done.complete();
              }
            },
            onError: (Object _) {
              if (!done.isCompleted) {
                done.complete();
              }
            },
          );
      addTearDown(subscription.cancel);

      await server.emitSseConnected();
      await server.emitSseHeartbeat();
      await server.emitSseCursor(42);
      await _waitFor(() => buffer.toString().contains('"seq":42'));

      final frames = buffer.toString();
      expect(frames, contains('event: connected'));
      expect(frames, contains(': heartbeat'));
      expect(frames, contains('event: cursor\ndata: {"seq":42}\n\n'));

      await server.disconnectSseClients();
      await done.future.timeout(const Duration(seconds: 2));
      expect(server.activeSseClientCount, 0);

      server.setSseUnavailable(true);
      final unavailable = await client.getUrl(
        Uri.parse('${server.baseUrl}/v1/sync/watch'),
      );
      final unavailableResponse = await unavailable.close();
      final unavailableBody = await utf8.decoder
          .bind(unavailableResponse)
          .join();
      expect(unavailableResponse.statusCode, 503);
      expect(jsonDecode(unavailableBody), containsPair('code', 'unavailable'));
      expect(server.recordedRequests, hasLength(2));
      expect(server.handlerErrors, isEmpty);
    });

    test('cancels SSE clients and closes with no leftover sockets', () async {
      final server = await ScriptedApiServer.start();
      final dio = Dio(BaseOptions(baseUrl: server.baseUrl));
      final cancelToken = CancelToken();
      final response = await dio
          .get<ResponseBody>(
            '/v1/sync/watch',
            options: Options(
              responseType: ResponseType.stream,
              headers: <String, dynamic>{'Accept': 'text/event-stream'},
            ),
            cancelToken: cancelToken,
          )
          .timeout(const Duration(seconds: 2));
      final subscription = response.data!.stream.listen(
        (_) {},
        onError: (Object _, StackTrace _) {},
      );
      await server.waitForSseClients();
      expect(server.activeSseClientCount, 1);

      cancelToken.cancel('client cancelled');
      await subscription.cancel();
      for (var i = 0; i < 50 && server.activeSseClientCount > 0; i++) {
        await server.emitSseHeartbeat();
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(server.activeSseClientCount, 0);

      await server.close().timeout(const Duration(seconds: 2));
      expect(server.isClosed, isTrue);
      expect(server.activeSseClientCount, 0);
      dio.close(force: true);

      final probe = HttpClient();
      try {
        await expectLater(
          probe
              .getUrl(Uri.parse('${server.baseUrl}/healthz'))
              .then((request) => request.close()),
          throwsA(isA<SocketException>()),
        );
      } finally {
        probe.close(force: true);
      }
    });

    test('close force-closes active SSE clients without hanging', () async {
      final server = await ScriptedApiServer.start();
      final client = HttpClient();
      final request = await client.getUrl(
        Uri.parse('${server.baseUrl}/v1/sync/watch'),
      );
      final response = await request.close();
      final subscription = response.transform(utf8.decoder).listen((_) {});
      await server.waitForSseClients();
      expect(server.activeSseClientCount, 1);

      await server.close().timeout(const Duration(seconds: 2));
      expect(server.isClosed, isTrue);
      expect(server.activeSseClientCount, 0);
      await subscription.cancel();
      client.close(force: true);
    });
  });
}
