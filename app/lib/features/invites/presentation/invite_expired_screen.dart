import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/routes.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/motion/stagger.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/auth/presentation/widgets/auth_scaffold.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Variants of the generic invite error screen (`ui-spec.md` §5.29).
enum InviteErrorKind {
  /// Expired, revoked or exhausted invite with no group/inviter data.
  expired,

  /// Unknown, malformed or unavailable invite link; offers Retry.
  invalid,
}

/// Invite expired / error screen (`ui-spec.md` §5.29).
///
/// Shows only generic copy and never displays a token, group name, inviter or
/// member data. The expired variant points back to Groups; the invalid variant
/// offers Retry when a retry callback is available.
class InviteExpiredScreen extends StatelessWidget {
  /// Creates the invite error screen.
  const new({super.key, this.kind = InviteErrorKind.expired, this.onRetry});

  /// Error variant to render.
  final InviteErrorKind kind;

  /// Retry callback for the invalid-link variant, when available.
  final VoidCallback? onRetry;

  void _goBack(BuildContext context) {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.go(TeiloRoutes.groups);
      return;
    }
    Navigator.maybePop(context);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final invalid = kind == InviteErrorKind.invalid;
    final retry = invalid ? onRetry : null;
    final title = invalid ? l10n.inviteInvalidTitle : l10n.inviteExpiredTitle;
    final body = invalid ? l10n.inviteInvalidBody : l10n.inviteExpiredBody;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _goBack(context);
        }
      },
      child: AuthScaffold(
        key: Key(invalid ? 'invite-invalid-screen' : 'invite-expired-screen'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            StaggeredEntrance(
              0,
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  const SizedBox(height: TeiloSpacing.x16),
                  const Center(child: AuthIconTile(LucideIcons.circleAlert)),
                  const SizedBox(height: TeiloSpacing.x9),
                  AuthHeader(title: title, centered: true),
                  const SizedBox(height: TeiloSpacing.x4),
                  Text(
                    body,
                    key: const Key('invite-error-body'),
                    textAlign: TextAlign.center,
                    style: TeiloTypography.bodyLede,
                  ),
                ],
              ),
            ),
            const SizedBox(height: TeiloSpacing.x11),
            StaggeredEntrance(
              1,
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (retry != null) ...<Widget>[
                    TeiloCta(
                      l10n.retry,
                      key: const Key('invite-error-retry'),
                      onTap: retry,
                    ),
                    const SizedBox(height: TeiloSpacing.x4),
                    TeiloKey(
                      l10n.inviteBackToGroups,
                      key: const Key('invite-back-groups-secondary'),
                      size: TeiloKeySize.tall,
                      fullWidth: true,
                      onTap: () => _goBack(context),
                    ),
                  ] else
                    TeiloCta(
                      l10n.inviteBackToGroups,
                      key: const Key('invite-back-groups'),
                      onTap: () => _goBack(context),
                    ),
                ],
              ),
            ),
            const SizedBox(height: TeiloSpacing.x8),
            StaggeredEntrance(
              2,
              AuthNote(l10n.inviteExpiredNote, centered: true),
            ),
          ],
        ),
      ),
    );
  }
}
