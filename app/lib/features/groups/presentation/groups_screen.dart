import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/routes.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/sync/sync_state.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/motion/stagger.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/groups/data/groups_repository.dart';
import 'package:teilo/features/groups/presentation/new_group_sheet.dart';
import 'package:teilo/features/groups/presentation/widgets/group_row.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Groups home tab (`ui-spec.md` §5.9).
class GroupsScreen extends ConsumerWidget {
  /// Creates the Groups home screen.
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final groupsAsync = ref.watch(groupsListProvider);
    final sync = ref.watch(syncControllerProvider);
    final clock = ref.watch(groupsClockProvider);
    final data = groupsAsync.value;

    final padding = MediaQuery.paddingOf(context);
    final isIos = Theme.of(context).platform == TargetPlatform.iOS;
    final desiredTop = isIos
        ? TeiloSizes.safeContentTopIos
        : TeiloSizes.safeContentTopAndroid;
    final top = math.max(0, desiredTop - padding.top) + padding.top;
    final left = math.max(TeiloSpacing.screenHorizontal, padding.left);
    final right = math.max(TeiloSpacing.screenHorizontal, padding.right);
    final dateKicker =
        data?.dateKicker ??
        DateFormat('EEE · d MMM', 'en_US').format(clock.now().toLocal());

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
    final stripText = status is SyncOffline
        ? l10n.syncOfflineStrip
        : status is SyncRetrying
        ? l10n.syncRetryStrip
        : null;

    void openGroup(String groupId) {
      final router = GoRouter.maybeOf(context);
      if (router != null) {
        router.go(goGroup(groupId));
      }
    }

    void openNewGroup() {
      unawaited(showNewGroupSheet(context));
    }

    return Scaffold(
      backgroundColor: TeiloColors.graphite,
      body: SingleChildScrollView(
        key: const Key('groups-scroll'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          left,
          top,
          right,
          padding.bottom + TeiloSpacing.tabRootBottomPadding,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            StaggeredEntrance(
              0,
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          dateKicker.toUpperCase(),
                          key: const Key('groups-date-kicker'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TeiloTypography.labelMono,
                        ),
                        const SizedBox(height: TeiloSpacing.x3),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            l10n.tabGroups,
                            maxLines: 1,
                            style: TeiloTypography.greet,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: TeiloSpacing.x4),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      TeiloInteractive(
                        key: const Key('groups-sync-pill'),
                        onTap: () {
                          unawaited(
                            ref.read(syncControllerProvider.notifier).syncNow(),
                          );
                        },
                        semanticLabel: l10n.syncPillSemantic(
                          pillLabel,
                          l10n.syncActionSemantic,
                        ),
                        borderRadius: TeiloBorders.all(TeiloRadii.pill),
                        minWidth: TeiloSizes.minTouchTarget,
                        minHeight: TeiloSizes.minTouchTarget,
                        child: TeiloSyncPill(pillStatus, pillLabel),
                      ),
                      const SizedBox(width: TeiloSpacing.x4),
                      TeiloKey(
                        '',
                        key: const Key('groups-new-group'),
                        icon: LucideIcons.plus,
                        semanticLabel: l10n.groupsNewGroup,
                        onTap: openNewGroup,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (stripText != null) ...<Widget>[
              const SizedBox(height: TeiloSpacing.x4),
              StaggeredEntrance(
                1,
                TeiloOfflineStrip(
                  stripText,
                  key: const Key('groups-sync-strip'),
                  error: status is SyncRetrying,
                ),
              ),
            ],
            if (data != null && data.isEmpty)
              StaggeredEntrance(
                2,
                Padding(
                  padding: const EdgeInsets.only(top: TeiloSpacing.x8),
                  child: TeiloEmptyCard(
                    l10n.groupsEmptyTitle,
                    l10n.groupsEmptyBody,
                    action: Align(
                      alignment: Alignment.centerLeft,
                      child: IntrinsicWidth(
                        child: TeiloKey(
                          l10n.groupsNewGroup,
                          key: const Key('groups-empty-cta'),
                          variant: TeiloKeyVariant.signal,
                          onTap: openNewGroup,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (data != null && !data.isEmpty) ...<Widget>[
              StaggeredEntrance(
                2,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    const SizedBox(height: TeiloSpacing.x8),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: _CountTile(
                            key: const Key('groups-count-owed'),
                            label: l10n.groupsOwedToYou,
                            count: data.owedToYouCount,
                            valueColor: TeiloColors.acid,
                          ),
                        ),
                        const SizedBox(width: TeiloSpacing.x4),
                        Expanded(
                          child: _CountTile(
                            key: const Key('groups-count-owe'),
                            label: l10n.groupsYouOwe,
                            count: data.youOweCount,
                            valueColor: TeiloColors.rose,
                          ),
                        ),
                        const SizedBox(width: TeiloSpacing.x4),
                        Expanded(
                          child: _CountTile(
                            key: const Key('groups-count-square'),
                            label: l10n.groupsAllSquare,
                            count: data.allSquareCount,
                            valueColor: TeiloColors.paper,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: TeiloSpacing.x5),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: TeiloSpacing.x1,
                      ),
                      child: Text(
                        l10n.groupsHint,
                        style: TeiloTypography.hintText,
                      ),
                    ),
                  ],
                ),
              ),
              _SectionHeader(
                title: l10n.groupsOpenHeader(
                  data.openGroups.length.toString().padLeft(2, '0'),
                ),
                trailing: l10n.groupsLatestFirst,
              ),
              StaggeredEntrance(
                3,
                _GroupRowsTile(rows: data.openGroups, onOpen: openGroup),
              ),
              if (data.settledGroups.isNotEmpty) ...<Widget>[
                _SectionHeader(
                  title: l10n.groupsSettledHeader(
                    data.settledGroups.length.toString().padLeft(2, '0'),
                  ),
                  trailing: l10n.groupsHistoryKept,
                ),
                StaggeredEntrance(
                  4,
                  _GroupRowsTile(rows: data.settledGroups, onOpen: openGroup),
                ),
              ],
            ],
            StaggeredEntrance(
              6,
              Padding(
                padding: const EdgeInsets.only(top: TeiloSpacing.x10),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        l10n.groupsFooterLeft.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TeiloTypography.labelMonoSmall,
                      ),
                    ),
                    const SizedBox(width: TeiloSpacing.x4),
                    Text(
                      l10n.groupsFooterRight.toUpperCase(),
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
    );
  }
}

class _CountTile extends StatelessWidget {
  const new({
    super.key,
    required this.label,
    required this.count,
    required this.valueColor,
  });

  final String label;
  final int count;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final padded = count.toString().padLeft(2, '0');
    final unit = l10n.groupsGroupCount(count);
    return Semantics(
      container: true,
      label: '${label.toUpperCase()} $padded ${unit.toUpperCase()}',
      excludeSemantics: true,
      child: TeiloTile(
        padding: const EdgeInsets.all(TeiloSpacing.x6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              label.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TeiloTypography.labelMono,
            ),
            const SizedBox(height: TeiloSpacing.x3),
            Text(
              padded,
              maxLines: 1,
              style: TeiloTypography.countValue.copyWith(color: valueColor),
            ),
            const SizedBox(height: TeiloSpacing.x3),
            Text(
              unit.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TeiloTypography.labelMonoSmall.copyWith(
                color: TeiloColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const new({required this.title, required this.trailing});

  final String title;
  final String trailing;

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
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TeiloTypography.labelMono,
              ),
            ),
          ),
          const SizedBox(width: TeiloSpacing.x4),
          Text(
            trailing.toUpperCase(),
            maxLines: 1,
            style: TeiloTypography.labelMonoSmall,
          ),
        ],
      ),
    );
  }
}

class _GroupRowsTile extends StatefulWidget {
  const new({required this.rows, required this.onOpen});

  final List<GroupRowData> rows;
  final ValueChanged<String> onOpen;

  @override
  State<_GroupRowsTile> createState() => _GroupRowsTileState();
}

class _GroupRowsTileState extends State<_GroupRowsTile> {
  final Set<String> _seenIds = <String>{};
  final Set<String> _newIds = <String>{};

  @override
  void initState() {
    super.initState();
    _seenIds.addAll(widget.rows.map((row) => row.id));
  }

  @override
  void didUpdateWidget(covariant _GroupRowsTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    for (final row in widget.rows) {
      if (_seenIds.add(row.id)) {
        _newIds.add(row.id);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = widget.rows;
    if (rows.isEmpty) {
      return const SizedBox.shrink();
    }
    return StaggeredEntrance(
      0,
      TeiloTile(
        borderRadius: TeiloRadii.xl,
        child: ClipRRect(
          borderRadius: TeiloBorders.all(TeiloRadii.xl),
          child: Column(
            children: <Widget>[
              for (var index = 0; index < rows.length; index++) ...<Widget>[
                if (index > 0)
                  Container(height: 1, color: TeiloColors.lineHairline),
                GroupRow(
                  key: ValueKey<String>('group-row-${rows[index].id}'),
                  group: rows[index],
                  highlight: _newIds.contains(rows[index].id),
                  onTap: () => widget.onOpen(rows[index].id),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
