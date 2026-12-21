import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/sync/notice_controller.dart';
import 'package:teilo/core/sync/outbox.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/sync/sync_state.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// One pending outbox row rendered in the Sync status sheet.
@immutable
class PendingOutboxItem {
  /// Creates a pending outbox display item.
  const new({
    required this.localSeq,
    required this.entityType,
    required this.entityId,
    required this.label,
    required this.groupName,
    required this.meta,
    required this.isPayment,
    this.groupId,
  });

  /// Monotonic outbox ordering sequence.
  final int localSeq;

  /// Synced entity type (`expense`, `settlement`, ...).
  final String entityType;

  /// Synced entity id.
  final String entityId;

  /// Owning group id, when present.
  final String? groupId;

  /// Item label: expense title / `Alice → Bob`.
  final String label;

  /// Resolved group display name, or empty when unknown.
  final String groupName;

  /// Meta line: `{group} · Edit` or `{group} · Payment`.
  final String meta;

  /// Whether this pending item is a settlement payment.
  final bool isPayment;
}

String? _outboxRowGroupId(OutboxData row) {
  final explicit = row.groupId;
  if (explicit != null && explicit.isNotEmpty) {
    return explicit;
  }
  final parts = row.scopeKey.split(':');
  if (parts.length >= 2 && parts[1].isNotEmpty) {
    final kind = parts.first;
    if (kind == 'group' ||
        kind == 'expense' ||
        kind == 'settlement' ||
        kind == 'comment' ||
        kind.startsWith('group_member_')) {
      return parts[1];
    }
  }
  return null;
}

/// Resolves raw outbox rows and local entity tables into sheet rows.
List<PendingOutboxItem> resolvePendingOutboxItems({
  required AppLocalizations l10n,
  required List<OutboxData> outbox,
  required List<Expense> expenses,
  required List<Settlement> settlements,
  required List<Group> groups,
  required List<Profile> profiles,
  required List<Comment> comments,
}) {
  final expenseById = <String, Expense>{
    for (final expense in expenses) expense.id: expense,
  };
  final settlementById = <String, Settlement>{
    for (final settlement in settlements) settlement.id: settlement,
  };
  final groupById = <String, Group>{
    for (final group in groups) group.id: group,
  };
  final profileById = <String, Profile>{
    for (final profile in profiles) profile.id: profile,
  };
  final commentById = <String, Comment>{
    for (final comment in comments) comment.id: comment,
  };

  String groupNameFor(String? groupId) {
    if (groupId == null || groupId.isEmpty) {
      return '';
    }
    return groupById[groupId]?.name.trim() ?? '';
  }

  String memberName(String? userId) {
    if (userId == null || userId.isEmpty) {
      return l10n.groupsUnknownMember;
    }
    final name = profileById[userId]?.displayName.trim() ?? '';
    return name.isEmpty ? l10n.groupsUnknownMember : name;
  }

  final items = <PendingOutboxItem>[];
  for (final row in outbox) {
    final groupId = _outboxRowGroupId(row);
    final groupName = groupNameFor(groupId);
    final isPayment = row.entityType == OutboxEntityTypes.settlement;
    final kind = isPayment ? l10n.paymentsLabelPayment : l10n.expenseEditAction;
    String label;
    switch (row.entityType) {
      case OutboxEntityTypes.expense:
        final description = expenseById[row.entityId]?.description.trim() ?? '';
        label = description.isEmpty ? l10n.noticeFallbackItem : description;
      case OutboxEntityTypes.settlement:
        final settlement = settlementById[row.entityId];
        if (settlement == null) {
          label = l10n.paymentsLabelPayment;
        } else {
          final from = memberName(settlement.fromUserId);
          final to = memberName(settlement.toUserId);
          label = l10n.syncOutboxSettlementItem(from, to);
        }
      case OutboxEntityTypes.comment:
        final comment = commentById[row.entityId];
        final expenseId = comment?.expenseId;
        final description = expenseId == null
            ? ''
            : (expenseById[expenseId]?.description.trim() ?? '');
        final body = comment?.body.trim() ?? '';
        label = description.isNotEmpty
            ? description
            : (body.isNotEmpty ? body : l10n.expenseCommentsTitle);
      case OutboxEntityTypes.group:
        label = groupName.isNotEmpty ? groupName : l10n.groupDetailTitle;
      case OutboxEntityTypes.groupMember:
        label = memberName(row.entityId);
      case OutboxEntityTypes.profile:
        final name = memberName(row.entityId);
        label = name == l10n.groupsUnknownMember ? l10n.profileTitle : name;
      default:
        label = l10n.noticeFallbackItem;
    }
    final meta = groupName.isEmpty ? kind : '$groupName · $kind';
    items.add(
      PendingOutboxItem(
        localSeq: row.localSeq,
        entityType: row.entityType,
        entityId: row.entityId,
        groupId: groupId,
        label: label,
        groupName: groupName,
        meta: meta,
        isPayment: isPayment,
      ),
    );
  }
  return items;
}

/// Loads pending outbox rows enriched with local labels for the sheet.
///
/// The sheet invalidates this provider when the sync controller's pending
/// count changes, so it only queries local tables while the sheet is open and
/// does not hold a persistent database watch. English is the only supported
/// locale (`ui-spec.md` §3.8), so ARB formatting uses the English catalogue.
final FutureProvider<List<PendingOutboxItem>> pendingOutboxItemsProvider =
    FutureProvider.autoDispose<List<PendingOutboxItem>>((ref) async {
      final db = ref.watch(appDatabaseProvider);
      final l10n = lookupAppLocalizations(const Locale('en'));
      final outbox = await db.outboxDao.getAll();
      if (outbox.isEmpty || !ref.mounted) {
        return const <PendingOutboxItem>[];
      }
      final expenses = await db.select(db.expenses).get();
      final settlements = await db.select(db.settlements).get();
      final groups = await db.select(db.groups).get();
      final profiles = await db.select(db.profiles).get();
      final comments = await db.select(db.comments).get();
      if (!ref.mounted) {
        return const <PendingOutboxItem>[];
      }
      return resolvePendingOutboxItems(
        l10n: l10n,
        outbox: outbox,
        expenses: expenses,
        settlements: settlements,
        groups: groups,
        profiles: profiles,
        comments: comments,
      );
    });

/// Formats the last-synced row value, for example `Sat 19 Dec · just now`.
String formatLastSyncedLabel(
  AppLocalizations l10n, {
  required DateTime? lastSyncedAt,
  required DateTime now,
}) {
  if (lastSyncedAt == null) {
    return l10n.syncSheetNeverSynced;
  }
  final local = lastSyncedAt.toLocal();
  final nowLocal = now.toLocal();
  final date = DateFormat('EEE d MMM', 'en_US').format(local);
  final difference = nowLocal.difference(local);
  if (difference.isNegative || difference.inMinutes < 1) {
    return '$date · ${l10n.syncRelativeJustNow}';
  }
  if (difference.inHours < 1) {
    return '$date · ${l10n.syncRelativeMinutes(difference.inMinutes)}';
  }
  if (difference.inHours < 24) {
    return '$date · ${l10n.syncRelativeHours(difference.inHours)}';
  }
  return date;
}

/// Compact Sync status sheet (`ui-spec.md` §5.31).
class SyncStatusSheet extends ConsumerStatefulWidget {
  /// Creates the Sync status sheet.
  const new({super.key, this.onDone});

  /// Called when Done or the scrim dismisses the sheet.
  final VoidCallback? onDone;

  @override
  ConsumerState<SyncStatusSheet> createState() => _SyncStatusSheetState();
}

class _SyncStatusSheetState extends ConsumerState<SyncStatusSheet> {
  bool _syncing = false;

  void _close() {
    final done = widget.onDone;
    if (done != null) {
      done();
      return;
    }
    final navigator = Navigator.maybeOf(context);
    if (navigator != null && navigator.canPop()) {
      navigator.pop();
    }
  }

  void _notifySyncFailed() {
    ref
        .read(noticeControllerProvider.notifier)
        .enqueue(const NoticeEvent.syncFailed());
  }

  Future<void> _syncNow() async {
    if (_syncing) {
      return;
    }
    setState(() {
      _syncing = true;
    });
    var failed = false;
    try {
      await ref.read(syncControllerProvider.notifier).syncNow();
      final status = ref.read(syncControllerProvider).status;
      if (status is SyncRetrying || status is SyncOffline) {
        failed = true;
      }
    } on Object {
      failed = true;
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _syncing = false;
    });
    if (failed) {
      _notifySyncFailed();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    ref.listen<int>(
      syncControllerProvider.select((state) => state.pendingCount),
      (previous, next) {
        if (previous != next) {
          ref.invalidate(pendingOutboxItemsProvider);
        }
      },
    );
    final sync = ref.watch(syncControllerProvider);
    final clock = ref.watch(syncClockProvider);
    final pending =
        ref.watch(pendingOutboxItemsProvider).value ??
        const <PendingOutboxItem>[];
    final status = sync.status;
    final TeiloSyncStatus pillStatus;
    final String pillLabel;
    if (status is SyncSyncing) {
      pillStatus = TeiloSyncStatus.syncing;
      pillLabel = l10n.syncSyncing;
    } else if (status is SyncOffline) {
      pillStatus = TeiloSyncStatus.offline;
      pillLabel = l10n.syncOffline;
    } else if (status is SyncRetrying) {
      pillStatus = TeiloSyncStatus.retrying;
      pillLabel = l10n.syncRetrying;
    } else if (sync.pendingCount > 0) {
      pillStatus = TeiloSyncStatus.pending;
      pillLabel = l10n.syncPending(sync.pendingCount);
    } else {
      pillStatus = TeiloSyncStatus.idle;
      pillLabel = l10n.syncSynced;
    }
    final String sentence;
    if (status is SyncSyncing) {
      sentence = l10n.syncSheetSyncingBody;
    } else if (status is SyncOffline) {
      sentence = l10n.syncOfflineStrip;
    } else if (status is SyncRetrying) {
      sentence = l10n.syncSheetRetryingBody;
    } else if (sync.pendingCount > 0) {
      sentence = l10n.accountSyncPending(sync.pendingCount);
    } else {
      sentence = l10n.syncSheetIdleBody;
    }
    final lastSyncedLabel = formatLastSyncedLabel(
      l10n,
      lastSyncedAt: sync.lastSyncedAt,
      now: clock.now(),
    );
    final maxHeight =
        MediaQuery.sizeOf(context).height *
        TeiloComponentMetrics.compactSheetMaxHeightFraction;

    return TeiloHSheet(
      key: const Key('sync-status-sheet'),
      onDismiss: _close,
      dismissSemanticLabel: l10n.syncStatusTitle,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: SingleChildScrollView(
          key: const Key('sync-sheet-scroll'),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(top: TeiloSpacing.x3),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        l10n.syncStatusTitle,
                        key: const Key('sync-sheet-title'),
                        style: TeiloTypography.titleSheet,
                      ),
                    ),
                    TeiloTextButton(
                      l10n.done,
                      key: const Key('sync-sheet-done'),
                      onTap: _close,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: TeiloSpacing.x4),
              TeiloTile(
                key: const Key('sync-sheet-status'),
                padding: const EdgeInsets.all(TeiloSpacing.x7),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            l10n.syncSheetStatusLabel.toUpperCase(),
                            style: TeiloTypography.labelMono,
                          ),
                        ),
                        TeiloSyncPill(pillStatus, pillLabel),
                      ],
                    ),
                    const SizedBox(height: TeiloSpacing.x5),
                    Text(
                      sentence,
                      key: const Key('sync-sheet-status-body'),
                      style: TeiloTypography.bodySmall.copyWith(
                        color: TeiloColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: TeiloSpacing.x4),
              TeiloTile(
                borderRadius: TeiloRadii.xl,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: TeiloSpacing.listRowHorizontal,
                        vertical: TeiloSpacing.listRowVertical,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            l10n.syncSheetLastSynced,
                            key: const Key('sync-sheet-last-synced'),
                            style: TeiloTypography.bodyTileTitle,
                          ),
                          const SizedBox(height: TeiloSpacing.x1),
                          Text(
                            lastSyncedLabel.toUpperCase(),
                            style: TeiloTypography.labelMonoSmall,
                          ),
                        ],
                      ),
                    ),
                    Container(
                      height: TeiloSpacing.x1 / TeiloSpacing.x2,
                      color: TeiloColors.lineHairline,
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: TeiloSpacing.listRowHorizontal,
                        vertical: TeiloSpacing.listRowVertical,
                      ),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Text(
                                  l10n.syncSheetPending,
                                  key: const Key('sync-sheet-pending'),
                                  style: TeiloTypography.bodyTileTitle,
                                ),
                                const SizedBox(height: TeiloSpacing.x1),
                                Text(
                                  l10n
                                      .syncSheetPendingSummary(
                                        sync.pendingCount,
                                      )
                                      .toUpperCase(),
                                  style: TeiloTypography.labelMonoSmall,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: TeiloSpacing.x4),
                          Text(
                            '${sync.pendingCount}',
                            key: const Key('sync-sheet-pending-count'),
                            style: TeiloTypography.rowAmount.copyWith(
                              color: TeiloColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (pending.isNotEmpty) ...<Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    TeiloSpacing.x1,
                    TeiloSpacing.sheetSectionHeaderTop,
                    TeiloSpacing.x1,
                    TeiloSpacing.sheetSectionHeaderBottom,
                  ),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          l10n.syncSheetWaitingToSync.toUpperCase(),
                          key: const Key('sync-sheet-pending-header'),
                          style: TeiloTypography.labelMono,
                        ),
                      ),
                      Text(
                        l10n.syncSheetOutbox.toUpperCase(),
                        style: TeiloTypography.labelMonoSmall,
                      ),
                    ],
                  ),
                ),
                TeiloTile(
                  borderRadius: TeiloRadii.xl,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      for (
                        var index = 0;
                        index < pending.length;
                        index++
                      ) ...<Widget>[
                        if (index > 0)
                          Container(
                            height: TeiloSpacing.x1 / TeiloSpacing.x2,
                            color: TeiloColors.lineHairline,
                          ),
                        _PendingRow(item: pending[index]),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: TeiloSpacing.x8),
              TeiloCta(
                l10n.syncNow,
                key: const Key('sync-sheet-sync-now'),
                state: _syncing ? TeiloCtaState.busy : TeiloCtaState.idle,
                onBusyLabel: l10n.syncSyncing,
                onTap: () => unawaited(_syncNow()),
              ),
              const SizedBox(height: TeiloSpacing.x5),
              Text(
                l10n.syncSheetNote,
                key: const Key('sync-sheet-note'),
                style: TeiloTypography.labelMonoSmall.copyWith(
                  color: TeiloColors.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PendingRow extends StatelessWidget {
  const new({required this.item});

  final PendingOutboxItem item;

  @override
  Widget build(BuildContext context) {
    return Padding(
      key: ValueKey<String>('sync-sheet-row-${item.localSeq}'),
      padding: const EdgeInsets.symmetric(
        horizontal: TeiloSpacing.listRowHorizontal,
        vertical: TeiloSpacing.listRowVertical,
      ),
      child: Row(
        children: <Widget>[
          const TeiloCategoryTile('UP', TeiloTone.acid),
          const SizedBox(width: TeiloSpacing.x5),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TeiloTypography.bodyTileTitle,
                ),
                const SizedBox(height: TeiloSpacing.x1),
                Text(
                  item.meta.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TeiloTypography.labelMonoSmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Shows [SyncStatusSheet] as a compact modal overlay.
Future<void> showSyncStatusSheet(BuildContext context) {
  return showGeneralDialog<void>(
    context: context,
    barrierColor: TeiloColors.graphite.withValues(alpha: TeiloAlphas.none),
    transitionDuration: TeiloMotion.resolve(context).standard,
    pageBuilder: (dialogContext, animation, secondaryAnimation) {
      return Material(
        type: MaterialType.transparency,
        child: SyncStatusSheet(onDone: () => Navigator.of(dialogContext).pop()),
      );
    },
  );
}
