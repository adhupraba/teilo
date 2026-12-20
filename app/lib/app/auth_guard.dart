import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/config/boot_controller.dart';

/// Pure redirect guard for Teilo's router.
///
/// Holds boot on the splash until config, session restore and bootstrap settle,
/// sends unauthenticated visitors to Welcome while preserving a safe internal
/// redirect (for invite links), and sends authenticated visitors away from
/// auth routes to their pending target or Groups.
class AuthGuard {
  /// Creates a guard from the current [auth], [boot] and recovery states.
  const new({
    required this.auth,
    required this.boot,
    this.passwordRecovery = false,
  });

  /// Current authentication state.
  final AuthState auth;

  /// Current boot state.
  final BootState boot;

  /// Whether a valid password-recovery link session is active.
  final bool passwordRecovery;

  /// Routes that belong to the unauthenticated auth flow.
  static const Set<String> authRoutes = <String>{
    '/welcome',
    '/sign-in',
    '/sign-up',
    '/check-email',
    '/forgot-password',
    '/reset-password',
    '/server',
    '/auth/callback',
  };

  /// Routes available while signed out.
  static const Set<String> publicRoutes = <String>{
    ...authRoutes,
    '/join-error',
  };

  /// Returns the redirect location for [uri], or `null` to allow it.
  String? redirect(Uri uri) {
    final path = _normalizePath(uri.path);
    final redirectParam = _safeInternalRedirect(
      uri.queryParameters['redirect'],
    );

    if (_bootLoading) {
      if (path == '/boot') {
        return null;
      }
      final target = path == '/welcome'
          ? redirectParam
          : redirectParam ?? _safePendingTarget(uri.toString());
      return target == null
          ? '/boot'
          : '/boot?redirect=${Uri.encodeComponent(target)}';
    }

    if (_serverUnreachable) {
      if (path == '/welcome' || path == '/server') {
        return null;
      }
      final candidate = path == '/boot'
          ? redirectParam
          : _safeInternalRedirect(uri.toString());
      final pending = candidate ?? redirectParam;
      return pending == null
          ? '/welcome'
          : '/welcome?redirect=${Uri.encodeComponent(pending)}';
    }

    if (path == '/' || path.isEmpty) {
      return _signedIn ? '/groups' : '/welcome';
    }

    if (!_isKnownPath(path)) {
      return _signedIn ? '/groups' : '/welcome';
    }

    if (path == '/boot') {
      final pending = _safePendingTarget(uri.queryParameters['redirect']);
      if (pending != null) {
        return pending;
      }
      return _signedIn ? '/groups' : '/welcome';
    }

    if (_signedIn) {
      if (authRoutes.contains(path)) {
        if (path == '/reset-password' && passwordRecovery) {
          return null;
        }
        return redirectParam ?? '/groups';
      }
      return null;
    }

    if (publicRoutes.contains(path)) {
      return null;
    }

    if (path == '/account/server') {
      return '/welcome';
    }

    final target = _safeInternalRedirect(uri.toString());
    if (target == null) {
      return '/welcome';
    }
    return '/welcome?redirect=${Uri.encodeComponent(target)}';
  }

  bool get _bootLoading => boot is BootLoading || auth is AuthBootstrapping;

  bool get _serverUnreachable => boot is BootServerUnreachable;

  bool get _signedIn => auth is AuthSignedIn || boot is BootReadyAuthenticated;

  static bool _isKnownPath(String path) {
    if (_exactPaths.contains(path)) {
      return true;
    }
    final segments = path
        .split('/')
        .where((segment) => segment.isNotEmpty)
        .toList(growable: false);
    if (segments.isEmpty) {
      return false;
    }
    switch (segments.first) {
      case 'groups':
        if (segments.length == 2 && segments[1].isNotEmpty) {
          return true;
        }
        if (segments.length == 3 && segments[1].isNotEmpty) {
          return _groupSubroutes.contains(segments[2]);
        }
        if (segments.length == 4) {
          return segments[1].isNotEmpty &&
              segments[2] == 'expenses' &&
              segments[3].isNotEmpty;
        }
        return segments.length == 5 &&
            segments[1].isNotEmpty &&
            segments[2] == 'expenses' &&
            segments[3].isNotEmpty &&
            segments[4] == 'edit';
      case 'friends':
        return segments.length == 2 && segments[1].isNotEmpty;
      case 'account':
        if (segments.length == 2) {
          return _accountSubroutes.contains(segments[1]);
        }
        return segments.length == 3 &&
            segments[1] == 'left-groups' &&
            segments[2].isNotEmpty;
      case 'invite':
      case 'join':
        return segments.length == 2 && segments[1].isNotEmpty;
      default:
        return false;
    }
  }

  static const Set<String> _exactPaths = <String>{
    '/boot',
    '/welcome',
    '/sign-in',
    '/sign-up',
    '/check-email',
    '/forgot-password',
    '/reset-password',
    '/server',
    '/auth/callback',
    '/join-error',
    '/groups',
    '/friends',
    '/activity',
    '/account',
    '/account/profile',
    '/account/notifications',
    '/account/left-groups',
    '/account/about',
    '/account/server',
  };

  static const Set<String> _groupSubroutes = <String>{
    'payments',
    'settle',
    'stats',
    'settings',
    'members',
  };

  static const Set<String> _accountSubroutes = <String>{
    'profile',
    'notifications',
    'left-groups',
    'about',
    'server',
  };

  static String _normalizePath(String path) {
    if (path.isEmpty) {
      return '/';
    }
    if (path.length > 1 && path.endsWith('/')) {
      return path.substring(0, path.length - 1);
    }
    return path;
  }

  static String? _safeInternalRedirect(String? raw) {
    final parsed = _parseInternal(raw);
    if (parsed == null) {
      return null;
    }
    final path = _normalizePath(parsed.path);
    if (path == '/' || path == '/boot' || authRoutes.contains(path)) {
      return null;
    }
    return parsed.toString();
  }

  static String? _safePendingTarget(String? raw) {
    final parsed = _parseInternal(raw);
    if (parsed == null) {
      return null;
    }
    final path = _normalizePath(parsed.path);
    if (path == '/' || path == '/boot') {
      return null;
    }
    return parsed.toString();
  }

  static Uri? _parseInternal(String? raw) {
    if (raw == null || raw.isEmpty) {
      return null;
    }
    final parsed = Uri.tryParse(raw);
    if (parsed == null || parsed.hasScheme || parsed.host.isNotEmpty) {
      return null;
    }
    if (!parsed.path.startsWith('/')) {
      return null;
    }
    return parsed;
  }
}
