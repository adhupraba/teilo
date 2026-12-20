import 'package:flutter/foundation.dart';
import 'package:teilo/core/api/token_provider.dart';
import 'package:teilo/core/config/cached_config.dart';

/// Signed-in session returned by an [AuthGateway].
@immutable
class AuthSession {
  /// Creates an auth session.
  const new({
    required this.userId,
    required this.accessToken,
    this.refreshToken,
    this.email,
  });

  /// Stable user id.
  final String userId;

  /// Bearer access token for API requests.
  final String accessToken;

  /// Refresh token, when the provider issued one.
  final String? refreshToken;

  /// Account email, when available.
  final String? email;

  @override
  bool operator ==(Object other) {
    return other is AuthSession &&
        other.userId == userId &&
        other.accessToken == accessToken &&
        other.refreshToken == refreshToken &&
        other.email == email;
  }

  @override
  int get hashCode => Object.hash(userId, accessToken, refreshToken, email);

  @override
  String toString() {
    return 'AuthSession(userId: $userId, accessToken: <redacted>, '
        'refreshToken: <redacted>, email: <redacted>)';
  }
}

/// Signed-in user identity used by boot and router guards.
@immutable
class AuthUser {
  /// Creates an auth user.
  const new({required this.userId, required this.displayName, this.email});

  /// Builds an auth user from an [AuthSession] when profile data is not yet
  /// available.
  factory fromSession(AuthSession session) {
    return AuthUser(
      userId: session.userId,
      email: session.email,
      displayName: _displayNameFallback(session.email),
    );
  }

  /// Stable user id.
  final String userId;

  /// Account email, when available.
  final String? email;

  /// Display name shown before profile bootstrap completes.
  final String displayName;

  @override
  bool operator ==(Object other) {
    return other is AuthUser &&
        other.userId == userId &&
        other.email == email &&
        other.displayName == displayName;
  }

  @override
  int get hashCode => Object.hash(userId, email, displayName);

  @override
  String toString() {
    return 'AuthUser(userId: $userId, email: <redacted>, '
        'displayName: <redacted>)';
  }
}

String _displayNameFallback(String? email) {
  if (email == null || email.isEmpty) {
    return '';
  }
  final at = email.indexOf('@');
  return at > 0 ? email.substring(0, at) : email;
}

/// Outcome of [AuthGateway.signUp].
@immutable
class SignUpResult {
  /// Creates a sign-up result.
  const new({required this.requiresEmailConfirmation});

  /// Whether the server requires email confirmation before a session exists.
  final bool requiresEmailConfirmation;

  @override
  bool operator ==(Object other) {
    return other is SignUpResult &&
        other.requiresEmailConfirmation == requiresEmailConfirmation;
  }

  @override
  int get hashCode => requiresEmailConfirmation.hashCode;
}

/// Stable auth error codes safe to map to UI copy without leaking details.
enum AuthErrorCode {
  /// Invalid email or password.
  invalidCredentials,

  /// Account email has not been confirmed yet.
  emailNotConfirmed,

  /// An account with this email already exists.
  emailInUse,

  /// Password does not meet the server policy.
  weakPassword,

  /// Too many auth requests.
  rateLimited,

  /// The user dismissed an interactive sign-in flow.
  cancelled,

  /// Network or server transport failure.
  network,

  /// Unrecognised auth failure.
  unknown,
}

/// Safe error surfaced by [AuthGateway] implementations.
///
/// Messages and string representations never contain emails, passwords, tokens
/// or raw provider error text.
class AuthGatewayException implements Exception {
  /// Creates an auth gateway error for [code].
  const new({required this.code});

  /// Creates an auth gateway error from a stable [code].
  const new fromCode(this.code);

  /// Stable machine-readable error code.
  final AuthErrorCode code;

  /// Stable localisation key derived from [code].
  String get messageKey => 'auth.${code.name}';

  @override
  String toString() => 'AuthGatewayException(${code.name}, $messageKey)';
}

/// Default app-scheme redirect targets registered for Supabase Auth emails.
///
/// The matching deep links are `/auth/callback` (email confirmation) and
/// `/reset-password` (password recovery); both must be allow-listed as
/// redirect URLs in the Supabase Auth project configuration.
abstract final class AuthRedirects {
  /// Deep link used for sign-up confirmation and resend verification emails.
  static const String authCallback = 'teilo://auth/callback';

  /// Deep link used for password recovery emails.
  static const String resetPassword = 'teilo://reset-password';
}

/// Result of exchanging a PKCE authorization code from an auth deep link.
@immutable
sealed class AuthLinkResult {
  /// Creates an auth link result.
  const new();
}

/// Confirmation link exchanged for a normal signed-in session.
@immutable
final class AuthLinkSignedIn extends AuthLinkResult {
  /// Creates a signed-in exchange result for [session].
  const new({required this.session});

  /// Exchanged session.
  final AuthSession session;

  @override
  bool operator ==(Object other) {
    return other is AuthLinkSignedIn && other.session == session;
  }

  @override
  int get hashCode => Object.hash(runtimeType, session);

  @override
  String toString() => 'AuthLinkSignedIn(${session.userId})';
}

/// Recovery link exchanged for a password-recovery session.
@immutable
final class AuthLinkPasswordRecovery extends AuthLinkResult {
  /// Creates a recovery exchange result for [session].
  const new({required this.session});

  /// Recovery session; kept only for the reset screen and not persisted.
  final AuthSession session;

  @override
  bool operator ==(Object other) {
    return other is AuthLinkPasswordRecovery && other.session == session;
  }

  @override
  int get hashCode => Object.hash(runtimeType, session);

  @override
  String toString() => 'AuthLinkPasswordRecovery(${session.userId})';
}

/// Identity gateway used by boot, auth screens and the sync token provider.
abstract interface class AuthGateway {
  /// Emits every session change; `null` means signed out.
  Stream<AuthSession?> authStateChanges();

  /// Restores a persisted session without user interaction.
  Future<AuthSession?> restoreSession();

  /// Refreshes the current session once, returning `null` on failure.
  Future<AuthSession?> refreshSession();

  /// Signs in with email and password.
  Future<void> signInWithPassword(String email, String password);

  /// Creates an account and reports whether email confirmation is required.
  ///
  /// [redirectTo] is forwarded to the auth provider as the confirmation deep
  /// link target.
  Future<SignUpResult> signUp(
    String email,
    String password,
    String displayName, {
    String? redirectTo,
  });

  /// Resends the sign-up confirmation email.
  ///
  /// [redirectTo] is forwarded to the auth provider as the confirmation deep
  /// link target.
  Future<void> resendVerificationEmail(String email, {String? redirectTo});

  /// Starts Google ID-token sign-in.
  Future<void> signInWithGoogle();

  /// Starts Apple ID-token sign-in.
  Future<void> signInWithApple();

  /// Sends a password reset email.
  ///
  /// [redirectTo] is forwarded to the auth provider as the recovery deep link
  /// target.
  Future<void> sendPasswordReset(String email, {String? redirectTo});

  /// Exchanges a PKCE authorization [code] from an auth deep link.
  ///
  /// Implementations must not log [code]. A confirmation exchange persists the
  /// signed-in session and returns [AuthLinkSignedIn] without emitting through
  /// [authStateChanges] (the caller applies it); a recovery exchange keeps the
  /// session local to the gateway for a subsequent password update, does not
  /// persist it, and returns [AuthLinkPasswordRecovery].
  Future<AuthLinkResult> exchangeAuthCode(String code);

  /// Updates the signed-in user's password.
  Future<void> updatePassword(String newPassword);

  /// Signs out and clears the persisted session.
  Future<void> signOut();

  /// Clears a local password-recovery session without emitting a signed-out
  /// event to [authStateChanges].
  Future<void> clearRecoverySession();

  /// Clears the in-memory and persisted local session without requiring a
  /// successful network call, suppressing later stale session events.
  Future<void> clearLocalSession();

  /// Releases the underlying client and subscriptions.
  Future<void> dispose();
}

/// Creates a fresh [AuthGateway] for the selected server configuration.
abstract interface class AuthGatewayFactory {
  /// Creates a gateway for [config], disposing any previously created gateway.
  Future<AuthGateway> create(ServerConfig config);
}

/// Apple identity token and its nonce for Supabase ID-token sign-in.
class AppleIdToken {
  /// Creates an Apple identity token result.
  const new({required this.idToken, this.nonce});

  /// Apple identity token (JWT).
  final String idToken;

  /// Raw nonce embedded in the token request, when used.
  final String? nonce;
}

/// Injectable adapter for native Google and Apple sign-in SDKs.
abstract interface class SocialSignIn {
  /// Obtains a Google ID token, or `null` when cancelled.
  Future<String?> googleIdToken();

  /// Obtains an Apple identity token and nonce, or `null` when cancelled.
  Future<AppleIdToken?> appleIdToken();
}

/// [TokenProvider] backed by an [AuthGateway] session.
///
/// Refreshes at most once through [AuthGateway.refreshSession] and exposes an
/// idempotent [onSignOut] callback compatible with `DioClient`/`AuthInterceptor`.
class GatewayTokenProvider implements TokenProvider {
  /// Creates a token provider for the gateway and the current session.
  new({required this._gateway, this.currentSession, this._onSignOut});

  final AuthGateway _gateway;
  final Future<void> Function()? _onSignOut;

  /// The cached session used for access tokens.
  AuthSession? currentSession;

  Future<bool>? _refreshInFlight;
  Future<void>? _signOutInFlight;
  int _generation = 0;
  bool _detached = false;

  /// Whether this provider was detached from its gateway/controller.
  bool get isDetached => _detached;

  /// Callback for `DioClient.onSignOut` after a failed refresh or second 401.
  Future<void> Function() get onSignOut => notifySignOut;

  @override
  Future<String?> accessToken() async => currentSession?.accessToken;

  /// Clears the cached session and invalidates any in-flight refresh so it
  /// cannot restore a token after sign-out.
  void clearSession() {
    _generation++;
    _refreshInFlight = null;
    currentSession = null;
  }

  /// Detaches this provider from its server/gateway and ignores all later
  /// sign-out callbacks and refresh results.
  void detach() {
    _generation++;
    _detached = true;
    _refreshInFlight = null;
    currentSession = null;
  }

  @override
  Future<bool> refreshSession() {
    if (_detached) {
      return Future<bool>.syncValue(false);
    }
    final existing = _refreshInFlight;
    if (existing != null) {
      return existing;
    }
    final generation = _generation;
    late final Future<bool> future;
    future = _performRefresh(generation).whenComplete(() {
      if (identical(_refreshInFlight, future)) {
        _refreshInFlight = null;
      }
    });
    _refreshInFlight = future;
    return future;
  }

  /// Clears the cached token and invokes the sign-out callback at most once
  /// for concurrent calls. Detached providers ignore sign-out notifications.
  Future<void> notifySignOut() {
    if (_detached) {
      return Future<void>.value();
    }
    final hadSession = currentSession != null;
    _generation++;
    _refreshInFlight = null;
    currentSession = null;
    final callback = _onSignOut;
    final existing = _signOutInFlight;
    if (existing != null) {
      return existing;
    }
    if (!hadSession || callback == null) {
      return Future<void>.value();
    }
    late final Future<void> future;
    future = _invokeSignOut(callback).whenComplete(() {
      if (identical(_signOutInFlight, future)) {
        _signOutInFlight = null;
      }
    });
    _signOutInFlight = future;
    return future;
  }

  Future<bool> _performRefresh(int generation) async {
    try {
      final refreshed = await _gateway.refreshSession();
      if (refreshed == null || _detached || generation != _generation) {
        return false;
      }
      currentSession = refreshed;
      return true;
    } on Object {
      return false;
    }
  }

  Future<void> _invokeSignOut(Future<void> Function() callback) async {
    try {
      await callback();
    } on Object {
      // Sign-out notification must not mask the auth failure.
    }
  }
}
