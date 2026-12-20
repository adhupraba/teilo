import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:teilo/core/auth/auth_gateway.dart';
import 'package:teilo/core/auth/secure_session_store.dart';
import 'package:teilo/core/config/cached_config.dart';
import 'package:teilo/core/time/operational_timings.dart';

/// Builds a [SupabaseClient] from normalized URL, key and auth options.
typedef SupabaseClientFactory = SupabaseClient Function(
  String url,
  String key, {
  required AuthClientOptions authOptions,
});

SupabaseClient _defaultSupabaseClientFactory(
  String url,
  String key, {
  required AuthClientOptions authOptions,
}) {
  return SupabaseClient(url, key, authOptions: authOptions);
}

/// Builds a directly-constructed [SupabaseClient] for [config].
///
/// This intentionally avoids the static `Supabase.initialize` singleton so a
/// server change can dispose the old client and construct a fresh client for
/// the new auth URL in-process. PKCE is kept explicit with a secure-storage
/// [GotrueAsyncStorage] adapter so sign-up, resend verification and password
/// reset work with the default `AuthFlowType.pkce` flow without falling back
/// to shared preferences.
SupabaseClient createSupabaseClient(
  ServerConfig config,
  SecureSessionStore sessionStore, {
  SupabaseClientFactory? clientFactory,
}) {
  final authOptions = FlutterAuthClientOptions(
    localStorage: sessionStore,
    pkceAsyncStorage: sessionStore.createAsyncStorage(),
    detectSessionInUri: false,
  );
  return (clientFactory ?? _defaultSupabaseClientFactory)(
    normalizeServerUrl(config.authUrl),
    config.publishableKey,
    authOptions: authOptions,
  );
}

/// [AuthGateway] backed by a directly-constructed `supabase_flutter` client.
///
/// Session persistence is driven explicitly through [SecureSessionStore]
/// because the installed `supabase` 2.16.6 `SupabaseClient` constructor only
/// accepts `AuthClientOptions` and leaves `LocalStorage` handling to
/// `supabase_flutter`'s global `Supabase.initialize` bridge. The gateway wires
/// the same [LocalStorage] contract itself on restore, auth changes and
/// sign-out.
class SupabaseAuthGateway implements AuthGateway {
  /// Creates a Supabase auth gateway.
  new({
    required ServerConfig config,
    required SecureSessionStore sessionStore,
    SupabaseClient? client,
    SocialSignIn? socialSignIn,
    this._logSink,
  }) : _config = config,
       _sessionStore = sessionStore,
       _client = client ?? createSupabaseClient(config, sessionStore),
       _socialSignIn = socialSignIn ?? PlatformSocialSignIn() {
    _auth = _client.auth;
    _subscription = _auth.onAuthStateChange.listen(
      _onAuthState,
      onError: (Object error, StackTrace stackTrace) {
        _debugLog('auth stream error (${error.runtimeType})');
      },
    );
  }

  final ServerConfig _config;
  final SecureSessionStore _sessionStore;
  final SupabaseClient _client;
  final SocialSignIn _socialSignIn;
  final void Function(String message)? _logSink;
  late final GoTrueClient _auth;
  late final StreamSubscription<AuthState> _subscription;
  final StreamController<AuthSession?> _authStates =
      StreamController<AuthSession?>.broadcast();
  Future<void> _eventQueue = Future<void>.value();
  int _lifecycleEpoch = 0;
  bool _suppressSessionEvents = false;
  bool _exchangeInProgress = false;
  bool _disposed = false;

  /// The auth URL this gateway was constructed for.
  Uri get authUrl => _config.authUrl;

  @override
  Stream<AuthSession?> authStateChanges() => _authStates.stream;

  @override
  Future<AuthSession?> restoreSession() async {
    if (_disposed) {
      return null;
    }
    final epoch = _lifecycleEpoch;
    final raw = await _sessionStore.accessToken();
    if (_disposed || epoch != _lifecycleEpoch) {
      return null;
    }
    if (raw == null || raw.isEmpty) {
      final current = _auth.currentSession;
      return current == null ? null : _mapSession(current);
    }
    try {
      await _auth.setInitialSession(raw);
      if (_disposed || epoch != _lifecycleEpoch) {
        return null;
      }
      final current = _auth.currentSession;
      if (current == null) {
        await _sessionStore.removePersistedSession();
        return null;
      }
      return _mapSession(current);
    } on Object catch (error) {
      _debugLog('auth restore failed (${error.runtimeType})');
      try {
        await _sessionStore.removePersistedSession();
      } on Object catch (storageError) {
        _debugLog('auth restore cleanup failed (${storageError.runtimeType})');
      }
      return null;
    }
  }

  @override
  Future<AuthSession?> refreshSession() async {
    if (_disposed || _suppressSessionEvents) {
      return null;
    }
    final epoch = _lifecycleEpoch;
    try {
      final response = await _auth.refreshSession();
      final session = response.session;
      if (session == null ||
          _disposed ||
          epoch != _lifecycleEpoch ||
          _suppressSessionEvents) {
        return null;
      }
      await _persistSession(session, epoch);
      if (_disposed || epoch != _lifecycleEpoch || _suppressSessionEvents) {
        return null;
      }
      return _mapSession(session);
    } on Object catch (error) {
      _debugLog('auth refresh failed (${error.runtimeType})');
      return null;
    }
  }

  @override
  Future<void> signInWithPassword(String email, String password) async {
    if (_disposed) {
      return;
    }
    _suppressSessionEvents = false;
    await _guard(
      () => _auth.signInWithPassword(email: email, password: password),
    );
  }

  @override
  Future<SignUpResult> signUp(
    String email,
    String password,
    String displayName, {
    String? redirectTo,
  }) async {
    if (_disposed) {
      throw const AuthGatewayException.fromCode(AuthErrorCode.unknown);
    }
    _suppressSessionEvents = false;
    final response = await _guard(
      () => redirectTo == null
          ? _auth.signUp(
              email: email,
              password: password,
              data: <String, dynamic>{'display_name': displayName},
            )
          : _auth.signUp(
              email: email,
              password: password,
              data: <String, dynamic>{'display_name': displayName},
              emailRedirectTo: redirectTo,
            ),
    );
    return SignUpResult(requiresEmailConfirmation: response.session == null);
  }

  @override
  Future<void> resendVerificationEmail(
    String email, {
    String? redirectTo,
  }) async {
    await _guard(
      () => redirectTo == null
          ? _auth.resend(email: email, type: OtpType.signup)
          : _auth.resend(
              email: email,
              type: OtpType.signup,
              emailRedirectTo: redirectTo,
            ),
    );
  }

  @override
  Future<void> signInWithGoogle() async {
    if (_disposed) {
      return;
    }
    _suppressSessionEvents = false;
    await _guard(() async {
      final idToken = await _socialSignIn.googleIdToken();
      if (idToken == null || idToken.isEmpty) {
        throw const AuthGatewayException.fromCode(AuthErrorCode.cancelled);
      }
      await _auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
      );
    });
  }

  @override
  Future<void> signInWithApple() async {
    if (_disposed) {
      return;
    }
    _suppressSessionEvents = false;
    await _guard(() async {
      final credential = await _socialSignIn.appleIdToken();
      if (credential == null || credential.idToken.isEmpty) {
        throw const AuthGatewayException.fromCode(AuthErrorCode.cancelled);
      }
      await _auth.signInWithIdToken(
        provider: OAuthProvider.apple,
        idToken: credential.idToken,
        nonce: credential.nonce,
      );
    });
  }

  @override
  Future<void> sendPasswordReset(String email, {String? redirectTo}) async {
    await _guard(
      () => redirectTo == null
          ? _auth.resetPasswordForEmail(email)
          : _auth.resetPasswordForEmail(email, redirectTo: redirectTo),
    );
  }

  @override
  Future<AuthLinkResult> exchangeAuthCode(String code) async {
    if (_disposed) {
      throw const AuthGatewayException.fromCode(AuthErrorCode.unknown);
    }
    final normalized = code.trim();
    if (normalized.isEmpty) {
      throw const AuthGatewayException.fromCode(AuthErrorCode.unknown);
    }
    final epoch = _lifecycleEpoch;
    _exchangeInProgress = true;
    try {
      final response = await _guard(
        () => _auth.exchangeCodeForSession(normalized),
      );
      if (_disposed || epoch != _lifecycleEpoch) {
        throw const AuthGatewayException.fromCode(AuthErrorCode.unknown);
      }
      final isRecovery =
          response.redirectType == AuthChangeEvent.passwordRecovery.name;
      final mapped = _mapSession(response.session);
      if (isRecovery) {
        return AuthLinkPasswordRecovery(session: mapped);
      }
      await _persistSession(response.session, epoch);
      if (_disposed || epoch != _lifecycleEpoch) {
        throw const AuthGatewayException.fromCode(AuthErrorCode.unknown);
      }
      return AuthLinkSignedIn(session: mapped);
    } finally {
      // Allow any auth-state event emitted by the exchange to be ignored while
      // suppression is still active, even when it is delivered asynchronously.
      await Future<void>.microtask(() {});
      _exchangeInProgress = false;
    }
  }

  @override
  Future<void> updatePassword(String newPassword) async {
    await _guard(() => _auth.updateUser(UserAttributes(password: newPassword)));
  }

  @override
  Future<void> signOut() async {
    if (_disposed) {
      return;
    }
    _lifecycleEpoch++;
    _suppressSessionEvents = true;
    try {
      await _auth.signOut().timeout(
        OperationalTimings.authCleanupTimeout,
        onTimeout: () {},
      );
    } on Object catch (error) {
      _debugLog('auth remote sign-out failed (${error.runtimeType})');
    }
    await _drainEvents();
    try {
      await _sessionStore.clear();
    } on Object catch (error) {
      _debugLog('auth sign-out storage cleanup failed (${error.runtimeType})');
    }
    _emit(null);
  }

  @override
  Future<void> clearRecoverySession() async {
    if (_disposed) {
      return;
    }
    _lifecycleEpoch++;
    _suppressSessionEvents = true;
    try {
      await _auth.signOut().timeout(
        OperationalTimings.authCleanupTimeout,
        onTimeout: () {},
      );
    } on Object catch (error) {
      _debugLog('auth recovery clear failed (${error.runtimeType})');
    }
    await _drainEvents();
    try {
      await _sessionStore.clear();
    } on Object catch (error) {
      _debugLog('auth recovery storage cleanup failed (${error.runtimeType})');
    }
  }

  @override
  Future<void> clearLocalSession() async {
    if (_disposed) {
      return;
    }
    _lifecycleEpoch++;
    _suppressSessionEvents = true;
    try {
      await _auth.signOut().timeout(
        OperationalTimings.authCleanupTimeout,
        onTimeout: () {},
      );
    } on Object catch (error) {
      _debugLog('auth local session clear failed (${error.runtimeType})');
    }
    await _drainEvents();
    try {
      await _sessionStore.clear();
    } on Object catch (error) {
      _debugLog('auth local clear storage failed (${error.runtimeType})');
    }
    _emit(null);
  }

  @override
  Future<void> dispose() async {
    if (_disposed) {
      return;
    }
    _disposed = true;
    _lifecycleEpoch++;
    _suppressSessionEvents = true;
    await _subscription.cancel();
    await _drainEvents();
    await _authStates.close();
    await _client.dispose();
  }

  void _onAuthState(AuthState state) {
    if (_disposed || _suppressSessionEvents || _exchangeInProgress) {
      return;
    }
    if (state.event == AuthChangeEvent.passwordRecovery) {
      return;
    }
    final epoch = _lifecycleEpoch;
    final session = state.session;
    if (session != null) {
      _eventQueue = _eventQueue.then((_) => _persistAndEmit(session, epoch));
    } else if (state.event == AuthChangeEvent.signedOut) {
      _eventQueue = _eventQueue.then((_) => _clearAndEmitNull(epoch));
    }
  }

  Future<void> _persistAndEmit(Session session, int epoch) async {
    if (_disposed || epoch != _lifecycleEpoch || _suppressSessionEvents) {
      return;
    }
    await _persistSession(session, epoch);
    if (_disposed || epoch != _lifecycleEpoch || _suppressSessionEvents) {
      return;
    }
    _emit(_mapSession(session));
  }

  Future<void> _clearAndEmitNull(int epoch) async {
    if (_disposed || epoch != _lifecycleEpoch || _suppressSessionEvents) {
      return;
    }
    await _removePersistedSession(epoch);
    if (_disposed || epoch != _lifecycleEpoch || _suppressSessionEvents) {
      return;
    }
    _emit(null);
  }

  Future<void> _persistSession(Session session, [int? epoch]) async {
    final captured = epoch ?? _lifecycleEpoch;
    if (_disposed || captured != _lifecycleEpoch || _suppressSessionEvents) {
      return;
    }
    try {
      await _sessionStore.persistSession(jsonEncode(session.toJson()));
    } on Object catch (error) {
      _debugLog('auth persist failed (${error.runtimeType})');
    }
  }

  Future<void> _removePersistedSession(int epoch) async {
    if (_disposed || epoch != _lifecycleEpoch || _suppressSessionEvents) {
      return;
    }
    try {
      await _sessionStore.clear();
    } on Object catch (error) {
      _debugLog('auth persist cleanup failed (${error.runtimeType})');
    }
  }

  Future<void> _drainEvents() async {
    final queue = _eventQueue;
    try {
      await queue;
    } on Object catch (error) {
      _debugLog('auth event drain failed (${error.runtimeType})');
    }
  }

  void _emit(AuthSession? session) {
    if (!_disposed && !_authStates.isClosed) {
      _authStates.add(session);
    }
  }

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on AuthGatewayException {
      rethrow;
    } on AuthException catch (error) {
      throw AuthGatewayException.fromCode(_mapAuthError(error));
    } on Object catch (error) {
      _debugLog('auth operation failed (${error.runtimeType})');
      throw const AuthGatewayException.fromCode(AuthErrorCode.network);
    }
  }

  AuthErrorCode _mapAuthError(AuthException error) {
    final code = error.code;
    if (code == 'invalid_credentials') {
      return AuthErrorCode.invalidCredentials;
    }
    if (code == 'email_not_confirmed') {
      return AuthErrorCode.emailNotConfirmed;
    }
    if (code == 'user_already_exists' || code == 'email_exists') {
      return AuthErrorCode.emailInUse;
    }
    if (code == 'weak_password' || error is AuthWeakPasswordException) {
      return AuthErrorCode.weakPassword;
    }
    if (code == 'over_email_send_rate_limit' ||
        code == 'over_request_rate_limit' ||
        error.statusCode == '429') {
      return AuthErrorCode.rateLimited;
    }
    if (code == 'flow_state_not_found' ||
        code == 'flow_state_expired' ||
        code == 'otp_expired' ||
        code == 'invalid_grant' ||
        code == 'bad_code_verifier') {
      return AuthErrorCode.unknown;
    }
    if (error is AuthRetryableFetchException || error.statusCode == null) {
      return AuthErrorCode.network;
    }
    return AuthErrorCode.unknown;
  }

  AuthSession _mapSession(Session session) {
    return AuthSession(
      userId: session.user.id,
      accessToken: session.accessToken,
      refreshToken: session.refreshToken,
      email: session.user.email,
    );
  }

  void _debugLog(String message) {
    if (!kDebugMode) {
      return;
    }
    final sink = _logSink ?? debugPrint;
    sink('auth: $message');
  }
}

/// Default native Google/Apple credential adapters.
class PlatformSocialSignIn implements SocialSignIn {
  /// Creates the platform social sign-in adapter.
  new();

  static Future<void>? _googleInitialization;

  static Future<void> _ensureGoogleInitialized() {
    final existing = _googleInitialization;
    if (existing != null) {
      return existing;
    }
    final future = GoogleSignIn.instance.initialize();
    _googleInitialization = future;
    return future;
  }

  @override
  Future<String?> googleIdToken() async {
    try {
      await _ensureGoogleInitialized();
      final account = await GoogleSignIn.instance.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw const AuthGatewayException.fromCode(AuthErrorCode.unknown);
      }
      return idToken;
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled ||
          error.code == GoogleSignInExceptionCode.interrupted ||
          error.code == GoogleSignInExceptionCode.uiUnavailable) {
        return null;
      }
      rethrow;
    }
  }

  @override
  Future<AppleIdToken?> appleIdToken() async {
    final nonce = generateNonce();
    try {
      final credential = await SignInWithApple.getAppleIDCredential(
        scopes: const <AppleIDAuthorizationScopes>[
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
        nonce: nonce,
      );
      final idToken = credential.identityToken;
      if (idToken == null || idToken.isEmpty) {
        throw const AuthGatewayException.fromCode(AuthErrorCode.unknown);
      }
      return AppleIdToken(idToken: idToken, nonce: nonce);
    } on SignInWithAppleAuthorizationException catch (error) {
      if (error.code == AuthorizationErrorCode.canceled) {
        return null;
      }
      rethrow;
    }
  }
}

/// Creates a fresh [SupabaseAuthGateway] per server and disposes the old one.
class SupabaseAuthGatewayFactory implements AuthGatewayFactory {
  /// Creates the gateway factory.
  new({
    SecureSessionStore? sessionStore,
    this._socialSignIn,
    this._clientBuilder,
    this._logSink,
  }) : _sessionStore = sessionStore ?? const SecureSessionStore();

  final SecureSessionStore _sessionStore;
  final SocialSignIn? _socialSignIn;
  final SupabaseClient Function(ServerConfig config, SecureSessionStore store)?
  _clientBuilder;
  final void Function(String message)? _logSink;

  SupabaseAuthGateway? _active;
  String? _activeAuthUrl;
  Future<void> _operation = Future<void>.value();

  /// The gateway created most recently, if any.
  SupabaseAuthGateway? get active => _active;

  @override
  Future<AuthGateway> create(ServerConfig config) {
    return _serialize(() => _create(config));
  }

  Future<AuthGateway> _create(ServerConfig config) async {
    final previous = _active;
    _active = null;
    if (previous != null) {
      await previous.dispose();
    }
    final authUrl = config.authUrl.toString();
    if (_activeAuthUrl != null && _activeAuthUrl != authUrl) {
      await _sessionStore.clear();
    }
    final client =
        _clientBuilder?.call(config, _sessionStore) ??
        createSupabaseClient(config, _sessionStore);
    final gateway = SupabaseAuthGateway(
      config: config,
      sessionStore: _sessionStore,
      client: client,
      socialSignIn: _socialSignIn,
      logSink: _logSink,
    );
    _active = gateway;
    _activeAuthUrl = authUrl;
    return gateway;
  }

  /// Disposes the active gateway, if any.
  Future<void> dispose() {
    return _serialize(() async {
      final previous = _active;
      _active = null;
      _activeAuthUrl = null;
      if (previous != null) {
        await previous.dispose();
      }
    });
  }

  Future<T> _serialize<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _operation = _operation.then((_) async {
      try {
        completer.complete(await action());
      } on Object catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });
    return completer.future;
  }
}

/// Provides the application's auth gateway factory.
final authGatewayFactoryProvider = Provider<AuthGatewayFactory>((ref) {
  final factory = SupabaseAuthGatewayFactory(
    sessionStore: ref.watch(secureSessionStoreProvider),
  );
  ref.onDispose(() {
    unawaited(factory.dispose());
  });
  return factory;
});
