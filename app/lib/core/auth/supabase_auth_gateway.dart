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

/// Builds a directly-constructed [SupabaseClient] for [config].
///
/// This intentionally avoids the static `Supabase.initialize` singleton so a
/// server change can dispose the old client and construct a fresh client for
/// the new auth URL in-process.
SupabaseClient createSupabaseClient(
  ServerConfig config,
  SecureSessionStore sessionStore,
) {
  return SupabaseClient(
    config.authUrl.toString(),
    config.publishableKey,
    authOptions: FlutterAuthClientOptions(
      localStorage: sessionStore,
      detectSessionInUri: false,
    ),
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
  bool _disposed = false;

  /// The auth URL this gateway was constructed for.
  Uri get authUrl => _config.authUrl;

  @override
  Stream<AuthSession?> authStateChanges() => _authStates.stream;

  @override
  Future<AuthSession?> restoreSession() async {
    final raw = await _sessionStore.accessToken();
    if (raw == null || raw.isEmpty) {
      final current = _auth.currentSession;
      return current == null ? null : _mapSession(current);
    }
    try {
      await _auth.setInitialSession(raw);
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
    try {
      final response = await _auth.refreshSession();
      final session = response.session;
      if (session == null) {
        return null;
      }
      await _persistSession(session);
      return _mapSession(session);
    } on Object catch (error) {
      _debugLog('auth refresh failed (${error.runtimeType})');
      return null;
    }
  }

  @override
  Future<void> signInWithPassword(String email, String password) async {
    await _guard(
      () => _auth.signInWithPassword(email: email, password: password),
    );
  }

  @override
  Future<SignUpResult> signUp(
    String email,
    String password,
    String displayName,
  ) async {
    final response = await _guard(
      () => _auth.signUp(
        email: email,
        password: password,
        data: <String, dynamic>{'display_name': displayName},
      ),
    );
    return SignUpResult(requiresEmailConfirmation: response.session == null);
  }

  @override
  Future<void> resendVerificationEmail(String email) async {
    await _guard(() => _auth.resend(email: email, type: OtpType.signup));
  }

  @override
  Future<void> signInWithGoogle() async {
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
  Future<void> sendPasswordReset(String email) async {
    await _guard(() => _auth.resetPasswordForEmail(email));
  }

  @override
  Future<void> updatePassword(String newPassword) async {
    await _guard(() => _auth.updateUser(UserAttributes(password: newPassword)));
  }

  @override
  Future<void> signOut() async {
    try {
      await _auth.signOut();
    } on Object catch (error) {
      _debugLog('auth remote sign-out failed (${error.runtimeType})');
    }
    try {
      await _sessionStore.removePersistedSession();
    } on Object catch (error) {
      _debugLog('auth sign-out storage cleanup failed (${error.runtimeType})');
    }
  }

  @override
  Future<void> dispose() async {
    if (_disposed) {
      return;
    }
    _disposed = true;
    await _subscription.cancel();
    await _authStates.close();
    await _client.dispose();
  }

  void _onAuthState(AuthState state) {
    final session = state.session;
    if (session != null) {
      _eventQueue = _eventQueue.then((_) => _persistAndEmit(session));
    } else if (state.event == AuthChangeEvent.signedOut) {
      _eventQueue = _eventQueue.then((_) => _clearAndEmitNull());
    }
  }

  Future<void> _persistAndEmit(Session session) async {
    await _persistSession(session);
    _emit(_mapSession(session));
  }

  Future<void> _clearAndEmitNull() async {
    try {
      await _sessionStore.removePersistedSession();
    } on Object catch (error) {
      _debugLog('auth persist cleanup failed (${error.runtimeType})');
    }
    _emit(null);
  }

  Future<void> _persistSession(Session session) async {
    try {
      await _sessionStore.persistSession(jsonEncode(session.toJson()));
    } on Object catch (error) {
      _debugLog('auth persist failed (${error.runtimeType})');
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

  /// The gateway created most recently, if any.
  SupabaseAuthGateway? get active => _active;

  @override
  Future<AuthGateway> create(ServerConfig config) async {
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
  Future<void> dispose() async {
    final previous = _active;
    _active = null;
    _activeAuthUrl = null;
    if (previous != null) {
      await previous.dispose();
    }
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
