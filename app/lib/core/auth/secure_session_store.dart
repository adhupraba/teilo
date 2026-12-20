import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Secure [LocalStorage] adapter persisting Supabase sessions in platform
/// secure storage (`flutter_secure_storage`).
///
/// Only encrypted keychain/keystore storage is used; sessions are never stored
/// in plaintext files or shared preferences.
class SecureSessionStore extends LocalStorage {
  /// Creates a secure session store.
  const new({FlutterSecureStorage? storage, this.key = defaultKey})
    : _storage = storage ?? const FlutterSecureStorage();

  /// Default key holding the serialized Supabase session JSON.
  static const String defaultKey = 'teilo.auth.session';

  /// Key used in the underlying secure storage.
  final String key;

  final FlutterSecureStorage _storage;

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> hasAccessToken() async {
    final value = await accessToken();
    return value != null && value.isNotEmpty;
  }

  @override
  Future<String?> accessToken() => _storage.read(key: key);

  @override
  Future<void> persistSession(String persistSessionString) {
    return _storage.write(key: key, value: persistSessionString);
  }

  @override
  Future<void> removePersistedSession() => _storage.delete(key: key);

  /// Reads the persisted session JSON.
  Future<String?> readSession() => accessToken();

  /// Writes the persisted session JSON.
  Future<void> writeSession(String sessionJson) => persistSession(sessionJson);

  /// Clears the persisted session.
  Future<void> clear() => removePersistedSession();
}

/// Provides the shared secure session store.
final secureSessionStoreProvider = Provider<SecureSessionStore>(
  (ref) => const SecureSessionStore(),
);
