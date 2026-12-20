import 'dart:async';

import 'package:teilo/core/auth/auth_gateway.dart';
import 'package:teilo/core/config/cached_config.dart';

/// Mutable scripted auth gateway for unit and integration tests.
///
/// The fake records every high-level call, emits scripted session changes on
/// [authStateChanges] and can return scripted results or failures. It never
/// touches the network or secure storage.
class FakeAuthGateway implements AuthGateway {
  /// Creates a fake auth gateway.
  new({
    this.restoredSession,
    this.refreshedSession,
    this.signUpResult = const SignUpResult(requiresEmailConfirmation: false),
    this.signInSession,
    this.signInError,
    this.signUpError,
    this.refreshError,
    this.socialSignInError,
    this.signOutError,
    this.onSignIn,
    this.onSignUp,
    this.exchangeResult,
    this.exchangeError,
  });

  /// Session returned by [restoreSession].
  AuthSession? restoredSession;

  /// Session returned by [refreshSession], or `null` to fail refresh.
  AuthSession? refreshedSession;

  /// Result returned by [signUp].
  SignUpResult signUpResult;

  /// Optional scripted session emitted and persisted by [signInWithPassword].
  ///
  /// When `null`, a synthetic session is built from the supplied email.
  AuthSession? signInSession;

  /// Optional error thrown by [signInWithPassword].
  Exception? signInError;

  /// Optional error thrown by [signUp].
  Exception? signUpError;

  /// Optional error thrown by [refreshSession].
  Exception? refreshError;

  /// Optional error thrown by the social sign-in methods.
  Exception? socialSignInError;

  /// Optional error thrown by [signOut] after clearing local state.
  Exception? signOutError;

  /// Optional callback invoked after a successful password sign-in.
  void Function(String email, String password)? onSignIn;

  /// Optional callback invoked after sign-up.
  void Function(String email, String password, String displayName)? onSignUp;

  /// Optional scripted result returned by [exchangeAuthCode].
  AuthLinkResult? exchangeResult;

  /// Optional error thrown by [exchangeAuthCode].
  Exception? exchangeError;

  final StreamController<AuthSession?> _authStates =
      StreamController<AuthSession?>.broadcast();

  /// Recorded operation names in invocation order.
  final List<String> calls = <String>[];

  /// Emails passed to [signInWithPassword] in invocation order.
  final List<String> signInEmails = <String>[];

  /// Emails passed to [resendVerificationEmail] in invocation order.
  final List<String> resendEmails = <String>[];

  /// Emails passed to [sendPasswordReset] in invocation order.
  final List<String> resetEmails = <String>[];

  /// New passwords passed to [updatePassword] in invocation order.
  final List<String> updatedPasswords = <String>[];

  /// Display names passed to [signUp] in invocation order.
  final List<String> signUpDisplayNames = <String>[];

  /// `redirectTo` values passed to [signUp] in invocation order.
  final List<String?> signUpRedirects = <String?>[];

  /// `redirectTo` values passed to [resendVerificationEmail] in order.
  final List<String?> resendRedirects = <String?>[];

  /// `redirectTo` values passed to [sendPasswordReset] in order.
  final List<String?> resetRedirects = <String?>[];

  /// Authorization codes passed to [exchangeAuthCode] in invocation order.
  final List<String> exchangeCodes = <String>[];

  /// Current session tracked by the fake.
  AuthSession? currentSession;

  /// Number of [signOut] calls.
  int signOutCalls = 0;

  /// Number of [clearLocalSession] calls.
  int clearLocalSessionCalls = 0;

  /// Number of [clearRecoverySession] calls.
  int clearRecoverySessionCalls = 0;

  /// Number of [dispose] calls.
  int disposeCalls = 0;

  /// Whether [dispose] has been called.
  bool get isDisposed => disposeCalls > 0;

  /// Whether the auth-state stream has a listener.
  bool get hasAuthStateListener => _authStates.hasListener;

  @override
  Stream<AuthSession?> authStateChanges() {
    calls.add('authStateChanges');
    return _authStates.stream;
  }

  /// Emits [session] to listeners of [authStateChanges].
  void emitAuthState(AuthSession? session) {
    currentSession = session;
    if (!_authStates.isClosed) {
      _authStates.add(session);
    }
  }

  @override
  Future<AuthSession?> restoreSession() async {
    calls.add('restoreSession');
    return restoredSession;
  }

  @override
  Future<AuthSession?> refreshSession() async {
    calls.add('refreshSession');
    final error = refreshError;
    if (error != null) {
      throw error;
    }
    final session = refreshedSession;
    if (session != null) {
      restoredSession = session;
      currentSession = session;
      emitAuthState(session);
    }
    return session;
  }

  @override
  Future<void> signInWithPassword(String email, String password) async {
    calls.add('signInWithPassword');
    signInEmails.add(email);
    final error = signInError;
    if (error != null) {
      throw error;
    }
    onSignIn?.call(email, password);
    final session =
        signInSession ??
        AuthSession(
          userId: 'user-1',
          accessToken: 'access-token-1',
          refreshToken: 'refresh-token-1',
          email: email,
        );
    restoredSession = session;
    emitAuthState(session);
  }

  @override
  Future<SignUpResult> signUp(
    String email,
    String password,
    String displayName, {
    String? redirectTo,
  }) async {
    calls.add('signUp');
    signUpDisplayNames.add(displayName);
    signUpRedirects.add(redirectTo);
    final error = signUpError;
    if (error != null) {
      throw error;
    }
    onSignUp?.call(email, password, displayName);
    final result = signUpResult;
    if (!result.requiresEmailConfirmation) {
      final session = AuthSession(
        userId: 'user-1',
        accessToken: 'access-token-1',
        refreshToken: 'refresh-token-1',
        email: email,
      );
      restoredSession = session;
      emitAuthState(session);
    }
    return result;
  }

  @override
  Future<void> resendVerificationEmail(
    String email, {
    String? redirectTo,
  }) async {
    calls.add('resendVerificationEmail');
    resendEmails.add(email);
    resendRedirects.add(redirectTo);
  }

  @override
  Future<AuthLinkResult> exchangeAuthCode(String code) async {
    calls.add('exchangeAuthCode');
    exchangeCodes.add(code);
    final error = exchangeError;
    if (error != null) {
      throw error;
    }
    final scripted = exchangeResult;
    if (scripted != null) {
      if (scripted is AuthLinkSignedIn) {
        restoredSession = scripted.session;
        currentSession = scripted.session;
      }
      return scripted;
    }
    final session =
        signInSession ??
        const AuthSession(
          userId: 'user-1',
          accessToken: 'access-token-1',
          refreshToken: 'refresh-token-1',
          email: 'alice@example.com',
        );
    restoredSession = session;
    currentSession = session;
    return AuthLinkSignedIn(session: session);
  }

  @override
  Future<void> signInWithGoogle() async {
    calls.add('signInWithGoogle');
    final error = socialSignInError;
    if (error != null) {
      throw error;
    }
    const session = AuthSession(
      userId: 'google-user',
      accessToken: 'google-access-token',
      refreshToken: 'google-refresh-token',
      email: 'google@example.com',
    );
    restoredSession = session;
    emitAuthState(session);
  }

  @override
  Future<void> signInWithApple() async {
    calls.add('signInWithApple');
    final error = socialSignInError;
    if (error != null) {
      throw error;
    }
    const session = AuthSession(
      userId: 'apple-user',
      accessToken: 'apple-access-token',
      refreshToken: 'apple-refresh-token',
      email: 'apple@example.com',
    );
    restoredSession = session;
    emitAuthState(session);
  }

  @override
  Future<void> sendPasswordReset(String email, {String? redirectTo}) async {
    calls.add('sendPasswordReset');
    resetEmails.add(email);
    resetRedirects.add(redirectTo);
  }

  @override
  Future<void> updatePassword(String newPassword) async {
    calls.add('updatePassword');
    updatedPasswords.add(newPassword);
  }

  @override
  Future<void> signOut() async {
    calls.add('signOut');
    signOutCalls++;
    restoredSession = null;
    currentSession = null;
    if (!_authStates.isClosed) {
      _authStates.add(null);
    }
    final error = signOutError;
    if (error != null) {
      throw error;
    }
  }

  @override
  Future<void> clearRecoverySession() async {
    calls.add('clearRecoverySession');
    clearRecoverySessionCalls++;
    restoredSession = null;
    currentSession = null;
  }

  @override
  Future<void> clearLocalSession() async {
    calls.add('clearLocalSession');
    clearLocalSessionCalls++;
    restoredSession = null;
    currentSession = null;
    if (!_authStates.isClosed) {
      _authStates.add(null);
    }
  }

  @override
  Future<void> dispose() async {
    calls.add('dispose');
    disposeCalls++;
    if (!_authStates.isClosed) {
      await _authStates.close();
    }
  }
}

/// Factory that creates and tracks [FakeAuthGateway] instances per server.
///
/// Like the production factory, creating a new gateway disposes the previously
/// active one.
class FakeAuthGatewayFactory implements AuthGatewayFactory {
  /// Creates a fake factory using [builder] for each gateway.
  new({FakeAuthGateway Function(ServerConfig config)? builder})
    : _builder = builder ?? ((_) => FakeAuthGateway());

  final FakeAuthGateway Function(ServerConfig config) _builder;

  /// Configurations passed to [create] in order.
  final List<ServerConfig> createdConfigs = <ServerConfig>[];

  /// Gateways created in order.
  final List<FakeAuthGateway> gateways = <FakeAuthGateway>[];

  /// The most recently created gateway, if any.
  FakeAuthGateway? active;

  @override
  Future<AuthGateway> create(ServerConfig config) async {
    createdConfigs.add(config);
    final previous = active;
    if (previous != null) {
      await previous.dispose();
    }
    final gateway = _builder(config);
    active = gateway;
    gateways.add(gateway);
    return gateway;
  }
}
