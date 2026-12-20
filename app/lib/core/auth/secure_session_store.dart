import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Secure [LocalStorage] adapter persisting Supabase sessions in platform
/// secure storage (`flutter_secure_storage`).
///
/// Only encrypted keychain/keystore storage is used; sessions and PKCE code
/// verifiers are never stored in plaintext files or shared preferences.
class SecureSessionStore extends LocalStorage {
  /// Creates a secure session store.
  const new({FlutterSecureStorage? storage, this.key = defaultKey})
    : _storage = storage ?? const FlutterSecureStorage();

  /// Default key holding the serialized Supabase session JSON.
  static const String defaultKey = 'teilo.auth.session';

  /// GoTrue key used for the persisted PKCE code verifier.
  static const String pkceVerifierKey = 'supabase.auth.token-code-verifier';

  /// Key used in the underlying secure storage.
  final String key;

  final FlutterSecureStorage _storage;

  String get _pkceKeyPrefix => '$key.pkce.';

  /// Creates a secure-storage-backed [GotrueAsyncStorage] for PKCE verifiers.
  SecureAuthAsyncStorage createAsyncStorage() {
    return SecureAuthAsyncStorage(storage: _storage, keyPrefix: _pkceKeyPrefix);
  }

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

  /// Clears the persisted session and any PKCE verifier.
  Future<void> clear() async {
    await _storage.delete(key: key);
    await _storage.delete(key: '$_pkceKeyPrefix$pkceVerifierKey');
  }
}

/// Secure-storage-backed [GotrueAsyncStorage] for PKCE code verifiers.
class SecureAuthAsyncStorage extends GotrueAsyncStorage {
  /// Creates a PKCE storage adapter over [storage] with [keyPrefix].
  const new({
    FlutterSecureStorage? storage,
    this.keyPrefix = 'teilo.auth.session.pkce.',
  }) : _storage = storage ?? const FlutterSecureStorage();

  /// Prefix applied to GoTrue async-storage keys.
  final String keyPrefix;

  final FlutterSecureStorage _storage;

  @override
  Future<String?> getItem({required String key}) {
    return _storage.read(key: '$keyPrefix$key');
  }

  @override
  Future<void> setItem({required String key, required String value}) {
    return _storage.write(key: '$keyPrefix$key', value: value);
  }

  @override
  Future<void> removeItem({required String key}) {
    return _storage.delete(key: '$keyPrefix$key');
  }
}

/// Provides the shared secure session store.
final secureSessionStoreProvider = Provider<SecureSessionStore>(
  (ref) => const SecureSessionStore(),
);
