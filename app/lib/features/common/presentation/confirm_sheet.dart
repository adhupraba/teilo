import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Destructive or irreversible confirmation kinds rendered by [ConfirmSheet].
enum ConfirmKind {
  /// Leave the named group (moves to Left groups, read-only).
  leaveGroup,

  /// Permanently delete the named group (only allowed when empty).
  deleteGroup,

  /// Soft-delete an expense.
  deleteExpense,

  /// Soft-delete a settlement payment.
  deleteSettlement,

  /// Permanently delete the account and anonymise the profile.
  deleteAccount,

  /// Remove the named zero-balance member from a group.
  removeMember,

  /// Change the server (sign out and wipe local data).
  changeServer,
}

/// Reusable compact confirmation sheet (`ui-spec.md` §5.33).
///
/// Shows the mono `Please confirm` kicker, a 24 px title, lede body, rose
/// danger CTA and a tall Cancel key. Placed by callers as a full-screen overlay
/// (for example a `Positioned.fill` child) or through [showConfirmSheet].
class ConfirmSheet extends StatelessWidget {
  /// Creates a [ConfirmSheet] for [kind].
  const new({
    super.key,
    required this.kind,
    this.groupName = '',
    this.memberName = '',
    this.onConfirm,
    this.onCancel,
  });

  /// Confirmation kind selecting the title, body and CTA copy.
  final ConfirmKind kind;

  /// Group name interpolated by group-scoped kinds.
  final String groupName;

  /// Member name interpolated by [ConfirmKind.removeMember].
  final String memberName;

  /// Called when the danger CTA is activated.
  final VoidCallback? onConfirm;

  /// Called when Cancel or the scrim is activated.
  final VoidCallback? onCancel;

  /// Localised title for [kind].
  static String titleFor(
    AppLocalizations l10n,
    ConfirmKind kind, {
    String groupName = '',
    String memberName = '',
  }) {
    return switch (kind) {
      ConfirmKind.leaveGroup => l10n.confirmLeaveTitle(groupName),
      ConfirmKind.deleteGroup => l10n.confirmDeleteGroupTitle(groupName),
      ConfirmKind.deleteExpense => l10n.confirmDeleteExpenseTitle,
      ConfirmKind.deleteSettlement => l10n.confirmDeleteSettlementTitle,
      ConfirmKind.deleteAccount => l10n.confirmDeleteAccountTitle,
      ConfirmKind.removeMember => l10n.confirmRemoveMemberTitle(memberName),
      ConfirmKind.changeServer => l10n.confirmChangeServerTitle,
    };
  }

  /// Localised body copy for [kind].
  static String bodyFor(
    AppLocalizations l10n,
    ConfirmKind kind, {
    String groupName = '',
    String memberName = '',
  }) {
    return switch (kind) {
      ConfirmKind.leaveGroup => l10n.confirmLeaveBody,
      ConfirmKind.deleteGroup => l10n.confirmDeleteGroupBody,
      ConfirmKind.deleteExpense => l10n.confirmDeleteExpenseBody,
      ConfirmKind.deleteSettlement => l10n.confirmDeleteSettlementBody,
      ConfirmKind.deleteAccount => l10n.confirmDeleteAccountBody,
      ConfirmKind.removeMember => l10n.confirmRemoveMemberBody(memberName),
      ConfirmKind.changeServer => l10n.confirmChangeServerBody,
    };
  }

  /// Localised danger CTA label for [kind].
  static String ctaFor(AppLocalizations l10n, ConfirmKind kind) {
    return switch (kind) {
      ConfirmKind.leaveGroup => l10n.confirmLeaveCta,
      ConfirmKind.deleteGroup => l10n.confirmDeleteGroupCta,
      ConfirmKind.deleteExpense => l10n.confirmDeleteExpenseCta,
      ConfirmKind.deleteSettlement => l10n.confirmDeleteSettlementCta,
      ConfirmKind.deleteAccount => l10n.confirmDeleteAccountCta,
      ConfirmKind.removeMember => l10n.confirmRemoveMemberCta,
      ConfirmKind.changeServer => l10n.confirmChangeServerCta,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final title = titleFor(
      l10n,
      kind,
      groupName: groupName,
      memberName: memberName,
    );
    final body = bodyFor(
      l10n,
      kind,
      groupName: groupName,
      memberName: memberName,
    );
    final cta = ctaFor(l10n, kind);

    return TeiloHSheet(
      key: const Key('confirm-sheet'),
      onDismiss: onCancel,
      child: Padding(
        padding: const EdgeInsets.only(top: TeiloSpacing.x3),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              l10n.confirmKicker.toUpperCase(),
              key: const Key('confirm-kicker'),
              style: TeiloTypography.labelMono,
            ),
            const SizedBox(height: TeiloSpacing.x4),
            Text(
              title,
              key: const Key('confirm-title'),
              style: TeiloTypography.confirmTitle,
            ),
            const SizedBox(height: TeiloSpacing.x5),
            Text(
              body,
              key: const Key('confirm-body'),
              style: TeiloTypography.bodyLede,
            ),
            const SizedBox(height: TeiloSpacing.x9),
            TeiloCta(
              cta,
              key: const Key('confirm-cta'),
              state: TeiloCtaState.danger,
              onTap: onConfirm,
            ),
            const SizedBox(height: TeiloSpacing.x5),
            TeiloKey(
              l10n.cancel,
              key: const Key('confirm-cancel'),
              size: TeiloKeySize.tall,
              fullWidth: true,
              onTap: onCancel,
            ),
          ],
        ),
      ),
    );
  }
}

/// Shows [ConfirmSheet] as a full-screen modal overlay above [context].
///
/// Cancel, scrim tap or Escape dismisses without calling [onConfirm].
/// Confirming closes the sheet and then invokes [onConfirm].
Future<void> showConfirmSheet(
  BuildContext context, {
  required ConfirmKind kind,
  String groupName = '',
  String memberName = '',
  VoidCallback? onConfirm,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierColor: TeiloColors.graphite.withValues(alpha: TeiloAlphas.none),
    transitionDuration: TeiloMotion.resolve(context).standard,
    pageBuilder: (dialogContext, animation, secondaryAnimation) {
      return Material(
        type: MaterialType.transparency,
        child: ConfirmSheet(
          kind: kind,
          groupName: groupName,
          memberName: memberName,
          onCancel: () => Navigator.of(dialogContext).pop(),
          onConfirm: () {
            Navigator.of(dialogContext).pop();
            onConfirm?.call();
          },
        ),
      );
    },
  );
}
