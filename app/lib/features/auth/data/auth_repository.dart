import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/auth/auth_gateway.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/config/cached_config.dart';
import 'package:teilo/core/config/config_repository.dart';
import 'package:teilo/core/sync/notice_controller.dart';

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

  /// Signs in with email and password.
  Future<void> signInWithPassword(String email, String password) {
    return _requireGateway().signInWithPassword(email, password);
  }

  /// Creates an account and reports whether email confirmation is required.
  Future<SignUpResult> signUp(
    String email,
    String password,
    String displayName,
  ) {
    return _requireGateway().signUp(email, password, displayName);
  }

  /// Signs in with a Google ID token.
  Future<void> signInWithGoogle() {
    return _requireGateway().signInWithGoogle();
  }

  /// Signs in with an Apple identity token.
  Future<void> signInWithApple() {
    return _requireGateway().signInWithApple();
  }

  /// Sends a password reset email.
  Future<void> sendPasswordReset(String email) {
    return _requireGateway().sendPasswordReset(email);
  }

  /// Resends the sign-up confirmation email.
  Future<void> resendVerificationEmail(String email) {
    return _requireGateway().resendVerificationEmail(email);
  }

  /// Updates the signed-in user's password.
  Future<void> updatePassword(String newPassword) {
    return _requireGateway().updatePassword(newPassword);
  }

  /// Signs out through the gateway and wipes local user data.
  ///
  /// Device metadata (`server_url`, `installation_id`) is preserved by
  /// [BootController.signOut].
  Future<void> signOut({bool discardPending = false}) {
    return _ref
        .read(bootControllerProvider.notifier)
        .signOut(discardPending: discardPending);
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
    _ref
        .read(noticeControllerProvider.notifier)
        .enqueue(const NoticeEvent.serverChanged());
  }
}

/// Provides the shared [AuthRepository].
final authRepositoryProvider = Provider<AuthRepository>(AuthRepository.new);
