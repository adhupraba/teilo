import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/auth/secure_session_store.dart';

import '../../support/fake_secure_storage.dart';

void main() {
  late InMemorySecureStorage storage;

  setUp(() {
    storage = InMemorySecureStorage();
  });

  group('SecureSessionStore', () {
    test('persists, reads and clears the session via secure storage', () async {
      final store = SecureSessionStore(storage: storage);
      await store.initialize();

      expect(await store.hasAccessToken(), isFalse);
      expect(await store.accessToken(), isNull);
      expect(await store.readSession(), isNull);

      await store.persistSession('{"access_token":"token-1"}');
      expect(await store.hasAccessToken(), isTrue);
      expect(await store.accessToken(), '{"access_token":"token-1"}');
      expect(await store.readSession(), '{"access_token":"token-1"}');
      expect(storage.data[SecureSessionStore.defaultKey], isNotNull);

      await store.removePersistedSession();
      expect(await store.hasAccessToken(), isFalse);
      expect(await store.accessToken(), isNull);
      expect(storage.data, isEmpty);
    });

    test('supports custom keys and explicit clear helpers', () async {
      final store = SecureSessionStore(storage: storage, key: 'custom.session');
      await store.writeSession('session-json');
      expect(storage.data, {'custom.session': 'session-json'});
      expect(await store.readSession(), 'session-json');

      await store.clear();
      expect(storage.data, isEmpty);
      await store.clear();
    });

    test(
      'async PKCE storage uses the shared secure storage and clear removes it',
      () async {
        final store = SecureSessionStore(storage: storage);
        final asyncStorage = store.createAsyncStorage();
        const verifierKey = SecureSessionStore.pkceVerifierKey;

        expect(await asyncStorage.getItem(key: verifierKey), isNull);
        await asyncStorage.setItem(key: verifierKey, value: 'challenge-1');
        expect(await asyncStorage.getItem(key: verifierKey), 'challenge-1');
        expect(storage.data.keys.single, contains(verifierKey));

        await store.persistSession('session-json');
        await store.clear();

        expect(storage.data, isEmpty);
        expect(await asyncStorage.getItem(key: verifierKey), isNull);
        await asyncStorage.setItem(key: verifierKey, value: 'challenge-2');
        await asyncStorage.removeItem(key: verifierKey);
        expect(await asyncStorage.getItem(key: verifierKey), isNull);
      },
    );

    test(
      'survives a fresh store instance over the same secure storage',
      () async {
        final first = SecureSessionStore(storage: storage);
        await first.persistSession('persisted');

        final second = SecureSessionStore(storage: storage);
        expect(await second.accessToken(), 'persisted');
        await second.removePersistedSession();
        expect(await first.accessToken(), isNull);
      },
    );
  });
}
