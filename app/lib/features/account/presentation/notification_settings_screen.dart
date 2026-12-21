import 'dart:async';
import 'dart:math' as math;

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/routes.dart';
import 'package:teilo/core/api/models/models.dart' show NotificationPrefs;
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/motion/stagger.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/account/data/account_repository.dart';
import 'package:teilo/features/account/presentation/widgets/settings_row.dart';
import 'package:teilo/features/groups/presentation/widgets/icon_colour_picker.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';
import 'package:url_launcher/url_launcher.dart';

/// Current OS notification permission state for push alerts.
enum PushPermissionStatus {
  /// Notifications are allowed.
  granted,

  /// Notifications were denied in system settings.
  denied,

  /// The user has not yet decided.
  notDetermined,

  /// The permission state could not be determined.
  unknown,
}

/// Reads the current OS push permission status.
typedef PushPermissionStatusReader = Future<PushPermissionStatus> Function();

/// Opens the OS notification settings page.
typedef SystemSettingsOpener = Future<bool> Function();

/// Reads OS notification permission through Firebase Messaging, returning
/// [PushPermissionStatus.unknown] when Firebase is unavailable or unconfigured.
Future<PushPermissionStatus> readPushPermissionStatus() async {
  try {
    final settings = await FirebaseMessaging.instance.getNotificationSettings();
    return switch (settings.authorizationStatus) {
      AuthorizationStatus.authorized ||
      AuthorizationStatus.provisional => PushPermissionStatus.granted,
      AuthorizationStatus.denied ||
      AuthorizationStatus.deniedPermanently => PushPermissionStatus.denied,
      AuthorizationStatus.notDetermined => PushPermissionStatus.notDetermined,
    };
  } on Object {
    return PushPermissionStatus.unknown;
  }
}

/// Opens the platform notification settings via `url_launcher`.
Future<bool> openSystemNotificationSettings() async {
  try {
    return await launchUrl(Uri.parse('app-settings:'));
  } on Object {
    return false;
  }
}

/// Provides the injectable OS push permission reader.
final Provider<PushPermissionStatusReader> pushPermissionStatusReaderProvider =
    Provider<PushPermissionStatusReader>((ref) => readPushPermissionStatus);

/// Resolves the current OS push permission status.
final FutureProvider<PushPermissionStatus> pushPermissionStatusProvider =
    FutureProvider.autoDispose<PushPermissionStatus>((ref) {
      return ref.watch(pushPermissionStatusReaderProvider)();
    });

/// Provides the injectable OS settings opener.
final Provider<SystemSettingsOpener> systemSettingsOpenerProvider =
    Provider<SystemSettingsOpener>((ref) => openSystemNotificationSettings);

/// Notification settings screen (`ui-spec.md` §5.23).
class NotificationSettingsScreen extends ConsumerStatefulWidget {
  /// Creates the Notification settings screen.
  const new({super.key});

  @override
  ConsumerState<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends ConsumerState<NotificationSettingsScreen> {
  Future<void> _actionQueue = Future<void>.value();
  String? _notice;

  void _goBack() {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      if (router.canPop()) {
        router.pop();
      } else {
        router.go(TeiloRoutes.account);
      }
      return;
    }
    Navigator.maybePop(context);
  }

  void _enqueue(Future<void> Function() action) {
    _actionQueue = _actionQueue.then((_) async {
      try {
        await action();
      } on Object {
        if (!mounted) {
          return;
        }
        final l10n = AppLocalizations.of(context)!;
        setState(() {
          _notice = l10n.errorUnknown;
        });
      }
    });
  }

  void _toggleType(NotificationType type, bool enabled) {
    _enqueue(
      () => ref
          .read(accountRepositoryProvider)
          .setNotificationType(type, enabled),
    );
  }

  void _toggleMute(String groupId, bool muted) {
    _enqueue(
      () => ref.read(accountRepositoryProvider).setGroupMuted(groupId, muted),
    );
  }

  Future<void> _openSettings() async {
    await ref.read(systemSettingsOpenerProvider)();
  }

  String _typeTitle(AppLocalizations l10n, NotificationType type) {
    return switch (type) {
      NotificationType.expenseAdded => l10n.notificationsExpenseAdded,
      NotificationType.expenseUpdated => l10n.notificationsExpenseUpdated,
      NotificationType.expenseDeleted => l10n.notificationsExpenseDeleted,
      NotificationType.settlementRecorded =>
        l10n.notificationsSettlementRecorded,
      NotificationType.commentAdded => l10n.notificationsCommentAdded,
      NotificationType.memberJoined => l10n.notificationsMemberJoined,
    };
  }

  String _typeSubtitle(AppLocalizations l10n, NotificationType type) {
    return switch (type) {
      NotificationType.expenseAdded => l10n.notificationsExpenseAddedSub,
      NotificationType.expenseUpdated => l10n.notificationsExpenseUpdatedSub,
      NotificationType.expenseDeleted => l10n.notificationsExpenseDeletedSub,
      NotificationType.settlementRecorded =>
        l10n.notificationsSettlementRecordedSub,
      NotificationType.commentAdded => l10n.notificationsCommentAddedSub,
      NotificationType.memberJoined => l10n.notificationsMemberJoinedSub,
    };
  }

  bool _isEnabled(NotificationPrefs prefs, NotificationType type) {
    return switch (type) {
      NotificationType.expenseAdded => prefs.expenseAdded,
      NotificationType.expenseUpdated => prefs.expenseUpdated,
      NotificationType.expenseDeleted => prefs.expenseDeleted,
      NotificationType.settlementRecorded => prefs.settlementRecorded,
      NotificationType.commentAdded => prefs.commentAdded,
      NotificationType.memberJoined => prefs.memberJoined,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final profileData = ref.watch(accountProfileProvider).value;
    final groups =
        ref.watch(accountNotificationGroupsProvider).value ??
        const <AccountNotificationGroup>[];
    final permission = ref.watch(pushPermissionStatusProvider).value;
    final prefs = profileData?.prefs ?? defaultNotificationPrefs;
    final mutedCount = groups.where((group) => group.muted).length;
    final padding = MediaQuery.paddingOf(context);
    final isIos = Theme.of(context).platform == TargetPlatform.iOS;
    final desiredTop = isIos
        ? TeiloSizes.safeContentTopIos
        : TeiloSizes.safeContentTopAndroid;
    final top = math.max(0, desiredTop - padding.top) + padding.top;
    final left = math.max(TeiloSpacing.screenHorizontal, padding.left);
    final right = math.max(TeiloSpacing.screenHorizontal, padding.right);
    final bottom = padding.bottom + TeiloSpacing.x20;

    return Scaffold(
      key: const Key('notification-settings-screen'),
      backgroundColor: TeiloColors.graphite,
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          SingleChildScrollView(
            key: const Key('notifications-scroll'),
            padding: EdgeInsets.fromLTRB(left, top, right, bottom),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                StaggeredEntrance(0, _NotificationsTopBar(onBack: _goBack)),
                const SizedBox(height: TeiloSpacing.x6),
                StaggeredEntrance(
                  1,
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        l10n.notificationsKicker.toUpperCase(),
                        key: const Key('notifications-kicker'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TeiloTypography.labelMono,
                      ),
                      const SizedBox(height: TeiloSpacing.x3),
                      Semantics(
                        header: true,
                        child: Text(
                          l10n.notificationsTitle,
                          key: const Key('notifications-title'),
                          style: TeiloTypography.title,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: TeiloSpacing.x2),
                _SectionHeader(
                  titleKey: const Key('notifications-types-header'),
                  title: l10n.notificationsSectionTypes,
                  trailing: l10n.notificationsAllOn,
                ),
                StaggeredEntrance(
                  2,
                  SettingsRowsTile(
                    children: <Widget>[
                      for (final type in NotificationType.values)
                        SettingsToggleRow(
                          key: Key('notif-toggle-${type.key}'),
                          title: _typeTitle(l10n, type),
                          subtitle: _typeSubtitle(l10n, type),
                          value: _isEnabled(prefs, type),
                          onChanged: profileData == null
                              ? (_) {}
                              : (value) => _toggleType(type, value),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: TeiloSpacing.x4),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: TeiloSpacing.x1,
                  ),
                  child: Text(
                    l10n.notificationsPushNote,
                    key: const Key('notifications-push-note'),
                    style: TeiloTypography.hintText,
                  ),
                ),
                if (permission == PushPermissionStatus.denied) ...<Widget>[
                  const SizedBox(height: TeiloSpacing.x5),
                  _PermissionDeniedHint(
                    onOpenSettings: () => unawaited(_openSettings()),
                  ),
                ],
                _SectionHeader(
                  titleKey: const Key('notifications-muted-header'),
                  title: l10n.notificationsMutedGroups,
                  trailingKey: const Key('notifications-muted-count'),
                  trailing: l10n.notificationsMutedCount(mutedCount),
                ),
                StaggeredEntrance(
                  3,
                  SettingsRowsTile(
                    children: groups.isEmpty
                        ? <Widget>[
                            Padding(
                              key: const Key('notifications-no-groups'),
                              padding: const EdgeInsets.symmetric(
                                horizontal: TeiloSpacing.listRowHorizontal,
                                vertical: TeiloSpacing.x8,
                              ),
                              child: Text(
                                l10n.notificationsNoGroups,
                                style: TeiloTypography.bodySmall.copyWith(
                                  color: TeiloColors.muted,
                                ),
                              ),
                            ),
                          ]
                        : <Widget>[
                            for (final entry in groups)
                              SettingsToggleRow(
                                key: Key('notif-mute-${entry.group.id}'),
                                leading: TeiloGroupTile(
                                  code: groupMonogramFor(
                                    entry.group.name,
                                    fallback: l10n.groupsMonogramFallback,
                                  ),
                                  tone: groupToneForColor(entry.group.color),
                                  icon: groupIconFor(entry.group.icon),
                                  size: TeiloSizes.groupTileSmall,
                                ),
                                title: entry.group.name,
                                subtitle: l10n.notificationsMuteGroupSub,
                                value: entry.muted,
                                onChanged: profileData == null
                                    ? (_) {}
                                    : (value) =>
                                          _toggleMute(entry.group.id, value),
                              ),
                          ],
                  ),
                ),
                const SizedBox(height: TeiloSpacing.x4),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: TeiloSpacing.x1,
                  ),
                  child: Text(
                    l10n.notificationsMuteNote,
                    key: const Key('notifications-mute-note'),
                    style: TeiloTypography.hintText,
                  ),
                ),
              ],
            ),
          ),
          if (_notice != null)
            Positioned(
              left: TeiloSpacing.x6,
              right: TeiloSpacing.x6,
              bottom: padding.bottom + TeiloSpacing.x12,
              child: TeiloNoticeToast(_notice!, () {
                setState(() {
                  _notice = null;
                });
              }, key: const Key('notifications-notice')),
            ),
        ],
      ),
    );
  }
}

class _NotificationsTopBar extends StatelessWidget {
  const new({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isIos = Theme.of(context).platform == TargetPlatform.iOS;
    final backIcon = isIos ? LucideIcons.chevronLeft : LucideIcons.arrowLeft;
    return Row(
      children: <Widget>[
        TeiloKey(
          '',
          key: const Key('notifications-back'),
          icon: backIcon,
          semanticLabel: l10n.back,
          onTap: onBack,
        ),
        Expanded(
          child: Center(
            child: Text(
              l10n.tabAccount.toUpperCase(),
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

class _SectionHeader extends StatelessWidget {
  const new({
    required this.titleKey,
    required this.title,
    required this.trailing,
    this.trailingKey,
  });

  final Key titleKey;
  final String title;
  final String trailing;
  final Key? trailingKey;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        TeiloSpacing.x1,
        TeiloSpacing.sectionHeaderTop,
        TeiloSpacing.x1,
        TeiloSpacing.sectionHeaderBottom,
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title.toUpperCase(),
                key: titleKey,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TeiloTypography.labelMono,
              ),
            ),
          ),
          const SizedBox(width: TeiloSpacing.x4),
          Text(
            trailing.toUpperCase(),
            key: trailingKey,
            maxLines: 1,
            style: TeiloTypography.labelMonoSmall,
          ),
        ],
      ),
    );
  }
}

class _PermissionDeniedHint extends StatelessWidget {
  const new({required this.onOpenSettings});

  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      key: const Key('notifications-permission-denied'),
      padding: const EdgeInsets.all(TeiloSpacing.x6),
      decoration: BoxDecoration(
        color: TeiloColors.panel,
        borderRadius: TeiloBorders.all(TeiloRadii.key),
        border: Border.all(color: TeiloColors.signalBorder42),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Padding(
            padding: EdgeInsets.only(top: TeiloSpacing.x1),
            child: Icon(
              LucideIcons.bellOff,
              size: TeiloSizes.iconSmall,
              color: TeiloColors.signal,
            ),
          ),
          const SizedBox(width: TeiloSpacing.x4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  l10n.notificationsPermissionDenied,
                  style: TeiloTypography.bodySmall.copyWith(
                    color: TeiloColors.muted,
                  ),
                ),
                const SizedBox(height: TeiloSpacing.x1),
                TeiloTextButton(
                  l10n.notificationsOpenSettings,
                  key: const Key('notifications-open-settings'),
                  onTap: onOpenSettings,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
