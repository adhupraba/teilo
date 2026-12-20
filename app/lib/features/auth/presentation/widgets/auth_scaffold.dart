import 'dart:math' as math;

import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/auth/auth_gateway.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

const double _gridLineWidth = 1;
const double _dividerHeight = 1;

/// Shared stack for auth and boot screens: graphite stage, blueprint grid and
/// ambient signal/acid glows.
class AuthBackdrop extends StatelessWidget {
  /// Creates the auth backdrop.
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final transparent = TeiloColors.graphite.withValues(
      alpha: TeiloAlphas.none,
    );
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          const ColoredBox(color: TeiloColors.graphite),
          const CustomPaint(painter: _BlueprintGridPainter()),
          Positioned(
            left: -TeiloSizes.glowExtent / TeiloSpacing.x4,
            top: -TeiloSizes.glowExtent / TeiloSpacing.x4,
            width: TeiloSizes.glowExtent,
            height: TeiloSizes.glowExtent,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: <Color>[TeiloColors.glowSignal, transparent],
                ),
              ),
            ),
          ),
          Positioned(
            right: -TeiloSizes.glowExtent / TeiloSpacing.x4,
            bottom: -TeiloSizes.glowExtent / TeiloSpacing.x4,
            width: TeiloSizes.glowExtent,
            height: TeiloSizes.glowExtent,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: <Color>[TeiloColors.glowAcid, transparent],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BlueprintGridPainter extends CustomPainter {
  const new();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = TeiloColors.gridLine
      ..strokeWidth = _gridLineWidth;
    for (var x = TeiloSizes.grid; x < size.width; x += TeiloSizes.grid) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (var y = TeiloSizes.grid; y < size.height; y += TeiloSizes.grid) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _BlueprintGridPainter oldDelegate) => false;
}

/// Shared auth screen scaffold with backdrop, scrollable body and optional
/// full-screen overlay (for compact confirmation sheets).
class AuthScaffold extends StatelessWidget {
  /// Creates an auth scaffold around [child].
  const new({super.key, required this.child, this.overlay});

  /// Scrollable content of the auth screen.
  final Widget child;

  /// Optional full-screen overlay rendered above the content.
  final Widget? overlay;

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    final isIos = Theme.of(context).platform == TargetPlatform.iOS;
    final desiredTop = isIos
        ? TeiloSizes.safeContentTopIos
        : TeiloSizes.safeContentTopAndroid;
    final top = math.max(0, desiredTop - padding.top);
    final horizontal = math.max(TeiloSpacing.authHorizontal, padding.left);
    final right = math.max(TeiloSpacing.authHorizontal, padding.right);

    return Scaffold(
      backgroundColor: TeiloColors.graphite,
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          const AuthBackdrop(),
          SafeArea(
            top: false,
            bottom: false,
            left: false,
            right: false,
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                horizontal,
                top + padding.top,
                right,
                padding.bottom + TeiloSpacing.x20,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: TeiloSizes.sheetMaxWidth,
                ),
                child: child,
              ),
            ),
          ),
          if (overlay != null) Positioned.fill(child: overlay!),
        ],
      ),
    );
  }
}

/// Top navigation bar for auth screens with a 44 dp back key and centered mono
/// title.
class AuthTopBar extends StatelessWidget {
  /// Creates an auth top bar.
  const new({
    super.key,
    required this.title,
    this.onBack,
    this.backKey = const Key('auth-back'),
  });

  /// Centered mono title.
  final String title;

  /// Back action.
  final VoidCallback? onBack;

  /// Optional key applied to the back key.
  final Key backKey;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isIos = Theme.of(context).platform == TargetPlatform.iOS;
    final backIcon = isIos ? LucideIcons.chevronLeft : LucideIcons.arrowLeft;
    return Row(
      children: <Widget>[
        TeiloKey(
          '',
          key: backKey,
          icon: backIcon,
          semanticLabel: l10n.back,
          onTap: onBack,
        ),
        Expanded(
          child: Center(
            child: Text(
              title.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TeiloTypography.labelMono,
            ),
          ),
        ),
        const SizedBox(width: TeiloSizes.minTouchTarget),
      ],
    );
  }
}

/// Kicker + large display heading used across auth screens.
class AuthHeader extends StatelessWidget {
  /// Creates an auth header.
  const new({
    super.key,
    required this.title,
    this.kicker,
    this.centered = false,
  });

  /// Optional mono kicker above the title.
  final String? kicker;

  /// Display heading.
  final String title;

  /// Whether the header is centered (icon-led states).
  final bool centered;

  @override
  Widget build(BuildContext context) {
    final kickerText = kicker;
    return Column(
      crossAxisAlignment: centered
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: <Widget>[
        if (kickerText != null) ...<Widget>[
          Text(
            kickerText.toUpperCase(),
            textAlign: centered ? TextAlign.center : TextAlign.start,
            style: TeiloTypography.labelMono,
          ),
          const SizedBox(height: TeiloSpacing.x1),
        ],
        Text(
          title,
          textAlign: centered ? TextAlign.center : TextAlign.start,
          style: TeiloTypography.title,
        ),
      ],
    );
  }
}

/// Centered paper icon tile used by Check email, Forgot sentence and Reset
/// success states.
class AuthIconTile extends StatelessWidget {
  /// Creates a paper icon tile with [icon].
  const new(this.icon, {super.key});

  /// Lucide icon painted in ink.
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('auth-icon-tile'),
      width: TeiloSizes.authIconTile,
      height: TeiloSizes.authIconTile,
      decoration: BoxDecoration(
        color: TeiloColors.paper,
        borderRadius: TeiloBorders.all(TeiloRadii.xxl),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: TeiloSizes.authIconGlyph, color: TeiloColors.ink),
    );
  }
}

/// Divider with a centered mono label and hairline rules.
class AuthDivider extends StatelessWidget {
  /// Creates a labeled divider.
  const new(this.label, {super.key});

  /// Mono label rendered uppercase.
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: Container(
            height: _dividerHeight,
            color: TeiloColors.lineHairline,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: TeiloSpacing.x6),
          child: Text(label.toUpperCase(), style: TeiloTypography.labelMono),
        ),
        Expanded(
          child: Container(
            height: _dividerHeight,
            color: TeiloColors.lineHairline,
          ),
        ),
      ],
    );
  }
}

/// Centered swap line pairing muted copy with an inline signal text action.
class AuthSwapLine extends StatelessWidget {
  /// Creates a swap line.
  const new({
    super.key,
    required this.prompt,
    required this.actionLabel,
    this.onTap,
  });

  /// Muted leading copy.
  final String prompt;

  /// Inline action label.
  final String actionLabel;

  /// Action callback.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        Text(
          prompt,
          style: TeiloTypography.bodySmall.copyWith(color: TeiloColors.muted),
        ),
        const SizedBox(width: TeiloSpacing.x1),
        TeiloTextButton(
          actionLabel,
          variant: TeiloTextButtonVariant.inline,
          onTap: onTap,
        ),
      ],
    );
  }
}

/// Small mono note/hint copy used at the bottom of auth forms.
class AuthNote extends StatelessWidget {
  /// Creates an auth note.
  const new(this.text, {super.key, this.centered = false});

  /// Note copy.
  final String text;

  /// Whether the note is center aligned.
  final bool centered;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      textAlign: centered ? TextAlign.center : TextAlign.start,
      style: TeiloTypography.labelMonoSmall,
    );
  }
}

/// Muted supporting hint copy.
class AuthHint extends StatelessWidget {
  /// Creates an auth hint.
  const new(this.text, {super.key});

  /// Hint copy.
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TeiloTypography.bodySmall.copyWith(color: TeiloColors.muted),
    );
  }
}

/// Rose-tinted inline error card with optional action key.
class AuthErrorCard extends StatelessWidget {
  /// Creates an error card for [message].
  const new(this.message, {super.key, this.action});

  /// Error copy.
  final String message;

  /// Optional retry or recovery action.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final actionWidget = action;
    return Container(
      key: const Key('auth-error-card'),
      padding: const EdgeInsets.all(TeiloSpacing.x6),
      decoration: BoxDecoration(
        color: TeiloColors.roseTint08,
        borderRadius: TeiloBorders.all(TeiloRadii.key),
        border: Border.all(color: TeiloColors.roseBorder35),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Padding(
                padding: EdgeInsets.only(top: TeiloSpacing.x1),
                child: Icon(
                  LucideIcons.circleAlert,
                  size: TeiloSizes.iconSmall,
                  color: TeiloColors.rose,
                ),
              ),
              const SizedBox(width: TeiloSpacing.x3),
              Expanded(child: Text(message, style: TeiloTypography.bodySmall)),
            ],
          ),
          if (actionWidget != null) ...<Widget>[
            const SizedBox(height: TeiloSpacing.x4),
            actionWidget,
          ],
        ],
      ),
    );
  }
}

/// Validates a trimmed email address with a pragmatic pattern.
bool isValidEmail(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) {
    return false;
  }
  return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(trimmed);
}

/// Maps an auth failure or raw error to localised inline error copy.
String authErrorMessage(AppLocalizations l10n, Object error) {
  if (error is AuthGatewayException) {
    return switch (error.code) {
      AuthErrorCode.invalidCredentials => l10n.errorInvalidCredentials,
      AuthErrorCode.emailNotConfirmed => l10n.errorEmailNotConfirmed,
      AuthErrorCode.emailInUse => l10n.errorEmailInUse,
      AuthErrorCode.weakPassword => l10n.errorWeakPassword,
      AuthErrorCode.rateLimited => l10n.errorRateLimited,
      AuthErrorCode.network => l10n.errorNetwork,
      AuthErrorCode.cancelled || AuthErrorCode.unknown => l10n.errorUnknown,
    };
  }
  return l10n.errorUnknown;
}

/// Builds an auth route location preserving optional [redirect] and [email].
String authLocation(
  String path, {
  String? redirect,
  String? email,
  String? from,
}) {
  final query = <String, String>{
    if (redirect != null && redirect.isNotEmpty) 'redirect': redirect,
    if (email != null && email.isNotEmpty) 'email': email,
    if (from != null && from.isNotEmpty) 'from': from,
  };
  if (query.isEmpty) {
    return path;
  }
  return Uri(path: path, queryParameters: query).toString();
}

/// Returns the safe internal `from` query parameter for the current route, or
/// `null` when absent or invalid.
String? authFromOf(BuildContext context) {
  try {
    final raw = GoRouterState.of(context).uri.queryParameters['from'];
    if (raw == null || raw.isEmpty) {
      return null;
    }
    final parsed = Uri.tryParse(raw);
    if (parsed == null || parsed.hasScheme || parsed.host.isNotEmpty) {
      return null;
    }
    if (!parsed.path.startsWith('/') || parsed.path == '/') {
      return null;
    }
    return parsed.path;
  } on Object {
    return null;
  }
}

/// Reads a safe internal `redirect` query parameter from the current route.
///
/// Returns `null` when the screen is rendered outside a GoRouter (for example
/// focused widget tests).
String? authRedirectOf(BuildContext context) {
  try {
    final raw = GoRouterState.of(context).uri.queryParameters['redirect'];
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
    return parsed.toString();
  } on Object {
    return null;
  }
}

/// Formats a server URL as the quiet host label (scheme and trailing slash
/// stripped) used on Welcome and Sign in.
String serverHostLabel(String? serverUrl) {
  if (serverUrl == null || serverUrl.trim().isEmpty) {
    return '';
  }
  final trimmed = serverUrl.trim();
  final uri = Uri.tryParse(trimmed);
  if (uri == null || uri.host.isEmpty) {
    var value = trimmed.replaceFirst(RegExp('^https?://'), '');
    if (value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    return value;
  }
  final port = uri.hasPort ? ':${uri.port}' : '';
  final path = uri.path == '/' ? '' : uri.path;
  return '${uri.host}$port$path';
}
