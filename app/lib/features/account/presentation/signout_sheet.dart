import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/routes.dart';
import 'package:teilo/core/sync/notice_controller.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/sync/sync_state.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/auth/data/auth_repository.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Pending/clean Sign out compact sheet (`ui-spec.md` §5.32).
class SignoutSheet extends ConsumerStatefulWidget {
  /// Creates the Sign out sheet.
  const new({super.key, this.onClose, this.onSignedOut});

  /// Called when Cancel or the scrim dismisses the sheet.
  final VoidCallback? onClose;

  /// Called after sign-out completes, for tests and external callers.
  final VoidCallback? onSignedOut;

  @override
  ConsumerState<SignoutSheet> createState() => _SignoutSheetState();
}

class _SignoutSheetState extends ConsumerState<SignoutSheet> {
  bool _syncing = false;
  bool _signingOut = false;
  String? _inlineError;

  void _close() {
    if (_signingOut) {
      return;
    }
    final close = widget.onClose;
    if (close != null) {
      close();
      return;
    }
    final navigator = Navigator.maybeOf(context);
    if (navigator != null && navigator.canPop()) {
      navigator.pop();
    }
  }

  Future<void> _syncNow() async {
    if (_syncing || _signingOut) {
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    setState(() {
      _syncing = true;
      _inlineError = null;
    });
    try {
      await ref.read(syncControllerProvider.notifier).syncNow();
      final status = ref.read(syncControllerProvider).status;
      if (status is SyncRetrying || status is SyncOffline) {
        if (mounted) {
          setState(() {
            _inlineError = l10n.syncFailedNotice;
          });
          ref
              .read(noticeControllerProvider.notifier)
              .enqueue(const NoticeEvent.syncFailed());
        }
      }
    } on Object {
      if (mounted) {
        setState(() {
          _inlineError = l10n.syncFailedNotice;
        });
        ref
            .read(noticeControllerProvider.notifier)
            .enqueue(const NoticeEvent.syncFailed());
      }
    } finally {
      if (mounted) {
        setState(() {
          _syncing = false;
        });
      }
    }
  }

  Future<void> _performSignOut({required bool discard}) async {
    if (_signingOut) {
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    final router = GoRouter.maybeOf(context);
    final navigator = Navigator.maybeOf(context);
    setState(() {
      _signingOut = true;
      _syncing = false;
      _inlineError = null;
    });
    try {
      await ref.read(authRepositoryProvider).signOut(discardPending: discard);
      final notices = ref.read(noticeControllerProvider.notifier)..clear();
      if (discard) {
        notices.enqueue(const NoticeEvent.signedOutDiscarded());
      }
      if (navigator != null && navigator.canPop()) {
        navigator.pop();
      }
      if (router != null) {
        router.go(TeiloRoutes.welcome);
      }
      widget.onSignedOut?.call();
    } on Object {
      if (mounted) {
        setState(() {
          _signingOut = false;
          _inlineError = l10n.signOutFailedNotice;
        });
        ref
            .read(noticeControllerProvider.notifier)
            .enqueue(const NoticeEvent.signOutFailed());
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final sync = ref.watch(syncControllerProvider);
    final pendingCount = sync.pendingCount;
    final hasPending = pendingCount > 0;
    final maxHeight =
        MediaQuery.sizeOf(context).height *
        TeiloComponentMetrics.compactSheetMaxHeightFraction;

    final Widget content;
    if (hasPending) {
      content = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            l10n.signoutKickerPending.toUpperCase(),
            key: const Key('signout-kicker'),
            style: TeiloTypography.labelMono,
          ),
          const SizedBox(height: TeiloSpacing.x4),
          Text(
            l10n.signoutPendingTitle(pendingCount),
            key: const Key('signout-title'),
            style: TeiloTypography.confirmTitle,
          ),
          const SizedBox(height: TeiloSpacing.x5),
          Text(
            l10n.signoutPendingBody,
            key: const Key('signout-body'),
            style: TeiloTypography.bodyLede,
          ),
          if (_inlineError != null) ...<Widget>[
            const SizedBox(height: TeiloSpacing.x5),
            Text(
              _inlineError!,
              key: const Key('signout-inline-error'),
              style: TeiloTypography.bodySmall.copyWith(
                color: TeiloColors.rose,
              ),
            ),
          ],
          const SizedBox(height: TeiloSpacing.x9),
          TeiloCta(
            l10n.signoutSyncNow(pendingCount),
            key: const Key('signout-sync-now'),
            state: _syncing ? TeiloCtaState.busy : TeiloCtaState.idle,
            onBusyLabel: l10n.syncSyncing,
            onTap: () => unawaited(_syncNow()),
          ),
          const SizedBox(height: TeiloSpacing.x5),
          TeiloKey(
            l10n.signoutDiscard(pendingCount),
            key: const Key('signout-discard'),
            variant: TeiloKeyVariant.danger,
            size: TeiloKeySize.tall,
            fullWidth: true,
            enabled: !_syncing && !_signingOut,
            onTap: () => unawaited(_performSignOut(discard: true)),
          ),
          const SizedBox(height: TeiloSpacing.x5),
          TeiloKey(
            l10n.cancel,
            key: const Key('signout-cancel'),
            size: TeiloKeySize.tall,
            fullWidth: true,
            onTap: _signingOut ? null : _close,
          ),
        ],
      );
    } else {
      content = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            l10n.signoutKickerClean.toUpperCase(),
            key: const Key('signout-kicker'),
            style: TeiloTypography.labelMono,
          ),
          const SizedBox(height: TeiloSpacing.x4),
          Text(
            l10n.signoutCleanTitle,
            key: const Key('signout-title'),
            style: TeiloTypography.confirmTitle,
          ),
          const SizedBox(height: TeiloSpacing.x5),
          Text(
            l10n.signoutCleanBody,
            key: const Key('signout-body'),
            style: TeiloTypography.bodyLede,
          ),
          if (_inlineError != null) ...<Widget>[
            const SizedBox(height: TeiloSpacing.x5),
            Text(
              _inlineError!,
              key: const Key('signout-inline-error'),
              style: TeiloTypography.bodySmall.copyWith(
                color: TeiloColors.rose,
              ),
            ),
          ],
          const SizedBox(height: TeiloSpacing.x9),
          TeiloCta(
            l10n.accountSignOut,
            key: const Key('signout-clean'),
            state: _signingOut ? TeiloCtaState.busy : TeiloCtaState.idle,
            onBusyLabel: l10n.accountSignOut,
            onTap: () => unawaited(_performSignOut(discard: false)),
          ),
          const SizedBox(height: TeiloSpacing.x5),
          TeiloKey(
            l10n.cancel,
            key: const Key('signout-cancel'),
            size: TeiloKeySize.tall,
            fullWidth: true,
            onTap: _signingOut ? null : _close,
          ),
        ],
      );
    }

    return TeiloHSheet(
      key: const Key('signout-sheet'),
      onDismiss: _close,
      dismissSemanticLabel: l10n.accountSignOut,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: SingleChildScrollView(
          key: const Key('signout-scroll'),
          child: Padding(
            padding: const EdgeInsets.only(top: TeiloSpacing.x7),
            child: content,
          ),
        ),
      ),
    );
  }
}

/// Shows [SignoutSheet] as a compact modal overlay.
Future<void> showSignoutSheet(BuildContext context) {
  return showGeneralDialog<void>(
    context: context,
    barrierColor: TeiloColors.graphite.withValues(alpha: TeiloAlphas.none),
    transitionDuration: TeiloMotion.resolve(context).standard,
    pageBuilder: (dialogContext, animation, secondaryAnimation) {
      return Material(
        type: MaterialType.transparency,
        child: SignoutSheet(onClose: () => Navigator.of(dialogContext).pop()),
      );
    },
  );
}
