import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/auth/auth_gateway.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/config/cached_config.dart';
import 'package:teilo/core/config/config_repository.dart';
import 'package:teilo/core/sync/notice_controller.dart';

/// Tracks whether a valid password-recovery link exchange is active.
class PasswordRecoveryController extends Notifier<bool> {
  @override
  bool build() => false;

  /// Marks a valid recovery session active after a successful code exchange.
  void activate() {
    state = true;
  }

  /// Clears the active recovery session state.
  void clear() {
    state = false;
  }
}

/// Provides whether a password-recovery link exchange is currently active.
final passwordRecoveryProvider =
    NotifierProvider<PasswordRecoveryController, bool>(
      PasswordRecoveryController.new,
    );

/// Application auth repository wrapping the attached [AuthGateway], session
/// lifecycle and server selection.
///
/// Screens call this repository instead of touching the gateway directly so
/// sign-out, local wipe and server-change notices stay in one place.
class AuthRepository {
  /// Creates an auth repository backed by the container reference.
  const new(this._ref);

  final Ref _ref;

  AuthGateway _requireGateway() {
    final gateway = _ref.read(authControllerProvider.notifier).gateway();
    if (gateway == null) {
      throw StateError('Auth gateway is not attached.');
    }
    return gateway;
  }

  String? _codeOf(Uri link) {
    final error = link.queryParameters['error'];
    final errorCode = link.queryParameters['error_code'];
    if ((error != null && error.isNotEmpty) ||
        (errorCode != null && errorCode.isNotEmpty)) {
      return null;
    }
    final code = link.queryParameters['code']?.trim();
    if (code == null || code.isEmpty) {
      return null;
    }
    return code;
  }

  /// Signs in with email and password.
  Future<void> signInWithPassword(String email, String password) {
    return _requireGateway().signInWithPassword(email, password);
  }

  /// Creates an account and reports whether email confirmation is required.
  ///
  /// Uses the configured `/auth/callback` deep link as the confirmation
  /// `redirectTo` target.
  Future<SignUpResult> signUp(
    String email,
    String password,
    String displayName,
  ) {
    return _requireGateway().signUp(
      email,
      password,
      displayName,
      redirectTo: AuthRedirects.authCallback,
    );
  }

  /// Signs in with a Google ID token.
  Future<void> signInWithGoogle() {
    return _requireGateway().signInWithGoogle();
  }

  /// Signs in with an Apple identity token.
  Future<void> signInWithApple() {
    return _requireGateway().signInWithApple();
  }

  /// Sends a password reset email using the `/reset-password` deep link.
  Future<void> sendPasswordReset(String email) {
    return _requireGateway().sendPasswordReset(
      email,
      redirectTo: AuthRedirects.resetPassword,
    );
  }

  /// Resends the sign-up confirmation email using `/auth/callback`.
  Future<void> resendVerificationEmail(String email) {
    return _requireGateway().resendVerificationEmail(
      email,
      redirectTo: AuthRedirects.authCallback,
    );
  }

  /// Handles an email-confirmation `/auth/callback` deep link.
  ///
  /// Extracts and exchanges the PKCE `code` without logging it, then applies
  /// the resulting signed-in session to [AuthController]. Error links and
  /// non-confirmation exchanges throw [AuthGatewayException].
  Future<void> handleAuthCallback(Uri link) async {
    final code = _codeOf(link);
    if (code == null) {
      throw const AuthGatewayException.fromCode(AuthErrorCode.unknown);
    }
    final result = await _requireGateway().exchangeAuthCode(code);
    if (result is! AuthLinkSignedIn) {
      throw const AuthGatewayException.fromCode(AuthErrorCode.unknown);
    }
    await _ref
        .read(authControllerProvider.notifier)
        .onAuthStateChanged(result.session);
  }

  /// Handles a password-recovery `/reset-password` deep link.
  ///
  /// Exchanges the PKCE `code` for a local recovery session and marks
  /// [passwordRecoveryProvider] active so the Reset password screen can be
  /// reached even when another session is signed in. The recovery session is
  /// not applied to [AuthController] and is not persisted.
  Future<void> handlePasswordRecovery(Uri link) async {
    final code = _codeOf(link);
    if (code == null) {
      throw const AuthGatewayException.fromCode(AuthErrorCode.unknown);
    }
    final result = await _requireGateway().exchangeAuthCode(code);
    if (result is! AuthLinkPasswordRecovery) {
      throw const AuthGatewayException.fromCode(AuthErrorCode.unknown);
    }
    _ref.read(passwordRecoveryProvider.notifier).activate();
  }

  /// Updates the password and, during a recovery flow, clears the recovery
  /// session/signs out so the user can sign in with the new password.
  Future<void> updatePassword(String newPassword) async {
    final gateway = _requireGateway();
    await gateway.updatePassword(newPassword);
    if (!_ref.read(passwordRecoveryProvider)) {
      return;
    }
    if (_ref.read(authControllerProvider) is AuthSignedIn) {
      await _ref
          .read(bootControllerProvider.notifier)
          .completeSignOut(discardPending: true);
    } else {
      await gateway.clearRecoverySession();
    }
    _ref.read(passwordRecoveryProvider.notifier).clear();
  }

  /// Signs out through the gateway and wipes local user data.
  ///
  /// Device metadata (`server_url`, `installation_id`) is preserved by
  /// [BootController.signOut].
  Future<void> signOut({bool discardPending = false}) async {
    await _ref
        .read(bootControllerProvider.notifier)
        .signOut(discardPending: discardPending);
    _ref.read(passwordRecoveryProvider.notifier).clear();
  }

  /// Saves [serverUrl] while signed out and enqueues a typed saved notice.
  ///
  /// Fetches `/v1/config` once unless [config] was already validated. On
  /// success clears local session data, persists the normalized server URL,
  /// attaches a fresh gateway and enqueues [ServerSavedNotice].
  Future<void> saveServer(Uri serverUrl, {ServerConfig? config}) async {
    final normalized = normalizeServerUrl(serverUrl);
    final resolved =
        config ??
        await _ref
            .read(configRepositoryProvider)
            .fetchConfig(Uri.parse(normalized));
    await _ref
        .read(bootControllerProvider.notifier)
        .saveServer(Uri.parse(normalized), config: resolved);
    _ref.read(passwordRecoveryProvider.notifier).clear();
    _ref
        .read(noticeControllerProvider.notifier)
        .enqueue(const NoticeEvent.serverSaved());
  }

  /// Changes the server while signed in: validates config, signs out, wipes
  /// local DB/outbox/session, attaches a fresh gateway and enqueues a typed
  /// changed notice.
  ///
  /// Fetches `/v1/config` once unless [config] was already validated. A failed
  /// fetch leaves the current server, session and data untouched.
  Future<void> changeServer(Uri serverUrl, {ServerConfig? config}) async {
    final normalized = normalizeServerUrl(serverUrl);
    final resolved =
        config ??
        await _ref
            .read(configRepositoryProvider)
            .fetchConfig(Uri.parse(normalized));
    await _ref
        .read(bootControllerProvider.notifier)
        .changeServer(Uri.parse(normalized), config: resolved, force: true);
    _ref.read(passwordRecoveryProvider.notifier).clear();
    _ref
        .read(noticeControllerProvider.notifier)
        .enqueue(const NoticeEvent.serverChanged());
  }
}

/// Provides the shared [AuthRepository].
final authRepositoryProvider = Provider<AuthRepository>(AuthRepository.new);
