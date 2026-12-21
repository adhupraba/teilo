import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/routes.dart';
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/config/server_host.dart';
import 'package:teilo/core/sync/notice_controller.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/sync/sync_state.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/motion/stagger.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/account/data/account_repository.dart';
import 'package:teilo/features/account/presentation/signout_sheet.dart';
import 'package:teilo/features/account/presentation/widgets/settings_row.dart';
import 'package:teilo/features/auth/data/auth_repository.dart';
import 'package:teilo/features/common/presentation/confirm_sheet.dart';
import 'package:teilo/features/common/presentation/notice_copy.dart';
import 'package:teilo/features/sync_status/presentation/sync_status_sheet.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Account tab root (`ui-spec.md` §5.21).
class AccountScreen extends ConsumerStatefulWidget {
  /// Creates the Account tab root.
  const new({super.key});

  @override
  ConsumerState<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends ConsumerState<AccountScreen> {
  bool _deleting = false;
  bool _signingOut = false;

  void _open(String location) {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      unawaited(router.push(location));
    }
  }

  Future<void> _requestDeleteAccount() async {
    if (_deleting) {
      return;
    }
    await showConfirmSheet(
      context,
      kind: ConfirmKind.deleteAccount,
      onConfirm: () => unawaited(_deleteAccount()),
    );
  }

  Future<void> _deleteAccount() async {
    if (_deleting) {
      return;
    }
    setState(() {
      _deleting = true;
    });
    try {
      await ref.read(accountRepositoryProvider).deleteAccount();
      if (!mounted) {
        return;
      }
      final router = GoRouter.maybeOf(context);
      if (router != null) {
        router.go(TeiloRoutes.welcome);
      }
    } on Object {
      if (!mounted) {
        return;
      }
      setState(() {
        _deleting = false;
      });
    }
  }

  Future<void> _openSyncStatus() {
    return showSyncStatusSheet(context);
  }

  Future<void> _signOut() async {
    if (_signingOut || _deleting || !mounted) {
      return;
    }
    final sync = ref.read(syncControllerProvider);
    if (sync.pendingCount > 0) {
      await showSignoutSheet(context);
      return;
    }
    setState(() {
      _signingOut = true;
    });
    try {
      await ref.read(syncControllerProvider.notifier).syncNow();
      if (!mounted) {
        return;
      }
      if (ref.read(syncControllerProvider).pendingCount > 0) {
        setState(() {
          _signingOut = false;
        });
        await showSignoutSheet(context);
        return;
      }
      await ref.read(authRepositoryProvider).signOut();
      if (!mounted) {
        return;
      }
      ref.read(noticeControllerProvider.notifier).clear();
      final router = GoRouter.maybeOf(context);
      if (router != null) {
        router.go(TeiloRoutes.welcome);
      }
    } on Object {
      if (!mounted) {
        return;
      }
      setState(() {
        _signingOut = false;
      });
      ref
          .read(noticeControllerProvider.notifier)
          .enqueue(const NoticeEvent.signOutFailed());
    }
  }

  String _syncSubtitle(AppLocalizations l10n, SyncState sync) {
    final status = sync.status;
    if (status is SyncSyncing) {
      return l10n.accountSyncSyncing;
    }
    if (status is SyncOffline) {
      return l10n.accountSyncOffline;
    }
    if (status is SyncRetrying) {
      return l10n.accountSyncRetrying;
    }
    if (sync.pendingCount > 0) {
      return l10n.accountSyncPending(sync.pendingCount);
    }
    return l10n.accountSyncUpToDate;
  }

  TeiloTone _syncTone(SyncState sync) {
    final status = sync.status;
    if (status is SyncOffline) {
      return TeiloTone.rose;
    }
    if (status is SyncSyncing ||
        status is SyncRetrying ||
        sync.pendingCount > 0) {
      return TeiloTone.sig;
    }
    return TeiloTone.acid;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final profileData = ref.watch(accountProfileProvider).value;
    final summary = ref.watch(accountSummaryProvider);
    final sync = ref.watch(syncControllerProvider);
    final resolvedHost = ref.watch(accountServerHostProvider).value;
    final authController = ref.read(authControllerProvider.notifier);
    final fallbackUrl =
        authController.serverUrl() ?? ref.watch(apiBaseUrlProvider);
    final host = resolvedHost != null && resolvedHost.isNotEmpty
        ? resolvedHost
        : serverHostLabel(fallbackUrl);
    final noticeState = ref.watch(noticeControllerProvider);
    final overlayHosted = ref.watch(noticeOverlayHostedProvider);
    final currentNotice = noticeState.current;
    final noticeText = currentNotice == null
        ? null
        : accountNoticeCopy(l10n, currentNotice);
    final padding = MediaQuery.paddingOf(context);
    final isIos = Theme.of(context).platform == TargetPlatform.iOS;
    final desiredTop = isIos
        ? TeiloSizes.safeContentTopIos
        : TeiloSizes.safeContentTopAndroid;
    final top = math.max(0, desiredTop - padding.top) + padding.top;
    final left = math.max(TeiloSpacing.screenHorizontal, padding.left);
    final right = math.max(TeiloSpacing.screenHorizontal, padding.right);
    final bottom = padding.bottom + TeiloSpacing.tabRootBottomPadding;

    final profile = profileData?.profile;
    final displayName = profile?.displayName ?? '';
    final email = profile?.email ?? '';
    final initials = profileInitials(displayName);
    final tone = profileAvatarTone(profile?.avatarColor);
    final notificationsSubtitle = summary == null
        ? ''
        : l10n.accountNotificationsSummary(
            summary.typesOn,
            summary.mutedGroups,
          );
    final syncSubtitle = _syncSubtitle(l10n, sync);
    final syncTone = _syncTone(sync);

    return Scaffold(
      key: const Key('account-screen'),
      backgroundColor: TeiloColors.graphite,
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          SingleChildScrollView(
            key: const Key('account-scroll'),
            padding: EdgeInsets.fromLTRB(left, top, right, bottom),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                StaggeredEntrance(
                  0,
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        l10n.accountKicker.toUpperCase(),
                        key: const Key('account-kicker'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TeiloTypography.labelMono,
                      ),
                      const SizedBox(height: TeiloSpacing.x3),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          l10n.tabAccount,
                          key: const Key('account-title'),
                          maxLines: 1,
                          style: TeiloTypography.greet,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: TeiloSpacing.x6),
                StaggeredEntrance(
                  1,
                  TeiloTile(
                    key: const Key('account-profile-tile'),
                    padding: const EdgeInsets.fromLTRB(
                      TeiloSpacing.x8,
                      TeiloSpacing.x10,
                      TeiloSpacing.x8,
                      TeiloSpacing.x9,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        TeiloAvatar(
                          initials,
                          tone,
                          size: TeiloSizes.avatarLarge,
                        ),
                        const SizedBox(height: TeiloSpacing.x4),
                        Text(
                          displayName,
                          key: const Key('account-profile-name'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TeiloTypography.bodyGroupName,
                        ),
                        const SizedBox(height: TeiloSpacing.x1),
                        Text(
                          email.toUpperCase(),
                          key: const Key('account-profile-email'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TeiloTypography.labelMono,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: TeiloSpacing.x5),
                StaggeredEntrance(
                  2,
                  SettingsRowsTile(
                    children: <Widget>[
                      SettingsRow(
                        key: const Key('account-row-profile'),
                        leading: const SettingsIconTile(LucideIcons.userRound),
                        title: l10n.profileTitle,
                        subtitle: l10n.accountRowProfileSub,
                        onTap: () => _open(TeiloRoutes.accountProfile),
                      ),
                      SettingsRow(
                        key: const Key('account-row-notifications'),
                        leading: const SettingsIconTile(LucideIcons.bell),
                        title: l10n.notificationsTitle,
                        subtitle: notificationsSubtitle,
                        onTap: () => _open(TeiloRoutes.accountNotifications),
                      ),
                      SettingsRow(
                        key: const Key('account-row-sync'),
                        leading: _SyncIconTile(tone: syncTone),
                        title: l10n.accountSyncStatus,
                        subtitle: syncSubtitle,
                        subtitleSwitcherKey: const Key(
                          'account-sync-subtitle-switcher',
                        ),
                        onTap: () => unawaited(_openSyncStatus()),
                      ),
                      SettingsRow(
                        key: const Key('account-row-server'),
                        leading: const SettingsIconTile(LucideIcons.server),
                        title: l10n.accountRowServer,
                        subtitle: host.isEmpty
                            ? l10n.serverValidating
                            : l10n.accountServerSub(host),
                        onTap: () => _open(TeiloRoutes.accountServer),
                      ),
                      SettingsRow(
                        key: const Key('account-row-left-groups'),
                        leading: const SettingsIconTile(LucideIcons.logOut),
                        title: l10n.leftGroupsTitle,
                        subtitle: l10n.leftGroupsKicker,
                        onTap: () => _open(TeiloRoutes.accountLeftGroups),
                      ),
                      SettingsRow(
                        key: const Key('account-row-about'),
                        leading: const SettingsIconTile(LucideIcons.info),
                        title: l10n.aboutTitle,
                        subtitle: l10n.accountRowAboutSub,
                        onTap: () => _open(TeiloRoutes.accountAbout),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: TeiloSpacing.x5),
                StaggeredEntrance(
                  3,
                  SettingsRowsTile(
                    children: <Widget>[
                      SettingsRow(
                        key: const Key('account-row-sign-out'),
                        showChevron: false,
                        title: l10n.accountSignOut,
                        subtitle: _signingOut
                            ? l10n.accountSigningOut
                            : l10n.accountSignOutSub,
                        trailing: _signingOut
                            ? const Icon(
                                LucideIcons.loaderCircle,
                                size: TeiloSizes.iconSmall,
                                color: TeiloColors.signal,
                              )
                            : null,
                        onTap: _signingOut ? null : () => unawaited(_signOut()),
                      ),
                      SettingsRow(
                        key: const Key('account-row-delete-account'),
                        showChevron: false,
                        danger: true,
                        title: l10n.accountDelete,
                        subtitle: l10n.accountDeleteSub,
                        onTap: () => unawaited(_requestDeleteAccount()),
                      ),
                    ],
                  ),
                ),
                StaggeredEntrance(
                  4,
                  Padding(
                    padding: const EdgeInsets.only(top: TeiloSpacing.x10),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            l10n.accountFooterVersion.toUpperCase(),
                            key: const Key('account-footer-version'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TeiloTypography.labelMonoSmall,
                          ),
                        ),
                        const SizedBox(width: TeiloSpacing.x4),
                        Text(
                          l10n.welcomeFooterNoTelemetry.toUpperCase(),
                          key: const Key('account-footer-telemetry'),
                          maxLines: 1,
                          style: TeiloTypography.labelMonoSmall,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (noticeText != null && !overlayHosted)
            Positioned(
              left: TeiloSpacing.x6,
              right: TeiloSpacing.x6,
              bottom: padding.bottom + TeiloSpacing.x20,
              child: TeiloNoticeToast(noticeText, () {
                ref.read(noticeControllerProvider.notifier).dismiss();
              }, key: const Key('account-notice')),
            ),
        ],
      ),
    );
  }
}

class _SyncIconTile extends StatelessWidget {
  const new({required this.tone});

  final TeiloTone tone;

  @override
  Widget build(BuildContext context) {
    final motion = TeiloMotion.resolve(context);
    final fill = TeiloToneColors.fill(tone);
    final tint = switch (tone) {
      TeiloTone.acid => TeiloColors.acidTint07,
      TeiloTone.rose => TeiloColors.roseTint08,
      _ => TeiloColors.signalTint12,
    };
    final border = switch (tone) {
      TeiloTone.acid => TeiloColors.acidBorder30,
      TeiloTone.rose => TeiloColors.roseBorder35,
      _ => TeiloColors.signalBorder42,
    };
    return AnimatedContainer(
      key: const Key('account-sync-icon'),
      duration: motion.emphasized,
      curve: motion.easeStandard,
      width: TeiloSizes.categoryTile,
      height: TeiloSizes.categoryTile,
      decoration: BoxDecoration(
        color: tint,
        borderRadius: TeiloBorders.all(TeiloRadii.categoryTile),
        border: Border.all(color: border),
      ),
      alignment: Alignment.center,
      child: Icon(
        LucideIcons.refreshCw,
        size: TeiloSizes.iconSmall,
        color: fill,
      ),
    );
  }
}
