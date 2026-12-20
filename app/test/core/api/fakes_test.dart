import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/api/api.dart';

import '../../support/fake_api.dart';
import '../../support/fake_sse_connection.dart';
import 'test_fixtures.dart';

void main() {
  group('FakeApi', () {
    test('records typed calls and serves queued results', () async {
      final api = FakeApi()
        ..enqueue('getMe', result: Profile.fromJson(profileJson))
        ..enqueue(
          'pullSync',
          result: SyncPullResponse.fromJson(syncPullResponseJson),
        )
        ..enqueue('updateMe', result: Profile.fromJson(profileJson))
        ..enqueueError('deleteMe', const AuthFailure());

      final profile = await api.getMe();
      expect(profile.email, fixtureEmail);
      final pull = await api.pullSync(7, 20);
      expect(pull.cursor, 42);
      expect(
        await api.updateMe(
          UpdateMeRequest.fromJson(updateMeRequestJson),
          idempotencyKey: fixtureIdempotencyKey,
        ),
        isA<Profile>(),
      );
      await expectLater(
        api.deleteMe(context: const MutationContext(idempotencyKey: 'ctx-key')),
        throwsA(isA<AuthFailure>()),
      );

      expect(api.calls, hasLength(4));
      expect(api.calls[0].operation, 'getMe');
      expect(api.calls[0].method, 'GET');
      expect(api.calls[0].path, '/v1/me');
      expect(api.calls[1].operation, 'pullSync');
      expect(api.calls[1].query, {'cursor': 7, 'limit': 20});
      expect(api.calls[2].idempotencyKey, fixtureIdempotencyKey);
      expect(api.calls[2].body, isA<UpdateMeRequest>());
      expect(api.calls[3].idempotencyKey, 'ctx-key');

      api.reset();
      expect(api.calls, isEmpty);
    });

    test('unscripted calls fail loudly', () async {
      final api = FakeApi();
      await expectLater(api.getMe(), throwsA(isA<StateError>()));
    });

    test('watchSync returns the configured fake connection', () async {
      final api = FakeApi();
      final connection = api.watchSync();
      expect(connection, same(api.sseConnection));
      expect(api.calls.single.operation, 'watchSync');
    });
  });

  group('FakeSseConnection', () {
    test('lets tests emit cursor and connected events', () async {
      final sse = FakeSseConnection();
      final cursors = <CursorEvent>[];
      final connected = <bool>[];
      sse.cursorEvents.listen(cursors.add);
      sse.connected.listen(connected.add);

      await sse.start();
      expect(sse.started, isTrue);
      expect(sse.startCalls, 1);

      sse
        ..emitConnected(true)
        ..emitCursor(11)
        ..emitCursorEvent(const CursorEvent(seq: 12))
        ..emitDisconnected();
      await pumpEventQueue();

      expect(sse.isConnected, isFalse);
      expect(connected, [true, false]);
      expect(cursors.map((event) => event.seq).toList(), [11, 12]);

      await sse.dispose();
      expect(sse.disposed, isTrue);
      expect(sse.disposeCalls, 1);
    });

    test('can connect on start', () async {
      final sse = FakeSseConnection(connectOnStart: true);
      final connected = <bool>[];
      sse.connected.listen(connected.add);

      await sse.start();
      await pumpEventQueue();

      expect(sse.isConnected, isTrue);
      expect(connected, [true]);
      await sse.dispose();
    });
  });
}
