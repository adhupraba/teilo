import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/routes.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/motion/stagger.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/activity/data/activity_repository.dart';
import 'package:teilo/features/activity/presentation/widgets/activity_row.dart';
import 'package:teilo/features/common/presentation/activity_pager.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Activity tab root (`ui-spec.md` §5.20).
class ActivityScreen extends ConsumerStatefulWidget {
  /// Creates the Activity tab root.
  const new({super.key});

  @override
  ConsumerState<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends ConsumerState<ActivityScreen> {
  String? _selectedGroupId;

  void _selectGroup(String? groupId) {
    if (_selectedGroupId == groupId) {
      return;
    }
    setState(() {
      _selectedGroupId = groupId;
    });
  }

  Future<void> _refresh() async {
    try {
      await ref.read(syncControllerProvider.notifier).syncNow();
    } on Object {
      // Local-first: a failed/offline refresh never blocks cached content.
    }
  }

  void _openRow(ActivityFeedRowData row) {
    final feed = ref.read(activityFeedProvider(_selectedGroupId)).value;
    if (feed != null && !feed.groups.any((group) => group.id == row.groupId)) {
      return;
    }
    final router = GoRouter.maybeOf(context);
    if (router == null) {
      return;
    }
    final String location;
    switch (row.target) {
      case ActivityRowTarget.expense:
        final expenseId = row.expenseId;
        location = expenseId == null
            ? TeiloRoutes.group(row.groupId)
            : TeiloRoutes.expense(row.groupId, expenseId);
      case ActivityRowTarget.payments:
        location = TeiloRoutes.groupPayments(row.groupId);
      case ActivityRowTarget.group:
        location = TeiloRoutes.group(row.groupId);
    }
    unawaited(router.push(location));
  }

  String _scopeName(ActivityFeedData? data, AppLocalizations l10n) {
    final selectedGroupId = _selectedGroupId;
    if (selectedGroupId == null) {
      return l10n.activityAllGroups;
    }
    for (final group in data?.groups ?? const <ActivityGroupFilterData>[]) {
      if (group.id == selectedGroupId) {
        return group.name;
      }
    }
    return l10n.activityAllGroups;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final data = ref.watch(activityFeedProvider(_selectedGroupId)).value;
    final pager = ref.watch(
      activityPagerProvider(activityScopeKey(_selectedGroupId)),
    );

    if (_selectedGroupId != null &&
        data != null &&
        !data.groups.any((group) => group.id == _selectedGroupId)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _selectedGroupId == null) {
          return;
        }
        setState(() {
          _selectedGroupId = null;
        });
      });
    }

    final padding = MediaQuery.paddingOf(context);
    final isIos = Theme.of(context).platform == TargetPlatform.iOS;
    final desiredTop = isIos
        ? TeiloSizes.safeContentTopIos
        : TeiloSizes.safeContentTopAndroid;
    final top = math.max(0, desiredTop - padding.top) + padding.top;
    final left = math.max(TeiloSpacing.screenHorizontal, padding.left);
    final right = math.max(TeiloSpacing.screenHorizontal, padding.right);
    final bottom = padding.bottom + TeiloSpacing.tabRootBottomPadding;
    final scopeLabel = _scopeName(data, l10n);
    final isBlank = data?.isBlank ?? false;
    final isEmptyFilter = data?.isEmptyForFilter ?? false;
    final sections = data?.sections ?? const <ActivityDaySectionData>[];
    final sectionWidgets = <Widget>[];
    var rowIndex = 0;
    for (final section in sections) {
      sectionWidgets.add(
        _ActivityDaySection(
          key: ValueKey<String>(
            'activity-day-${section.date.toIso8601String()}',
          ),
          section: section,
          firstRowIndex: rowIndex,
          onRowTap: _openRow,
        ),
      );
      rowIndex += section.rows.length;
    }

    return Scaffold(
      key: const Key('activity-screen'),
      backgroundColor: TeiloColors.graphite,
      body: RefreshIndicator(
        onRefresh: _refresh,
        color: TeiloColors.signal,
        backgroundColor: TeiloColors.panel,
        child: SingleChildScrollView(
          key: const Key('activity-scroll'),
          physics: const AlwaysScrollableScrollPhysics(),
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
                      scopeLabel.toUpperCase(),
                      key: const Key('activity-scope'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TeiloTypography.labelMono,
                    ),
                    const SizedBox(height: TeiloSpacing.x3),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        l10n.tabActivity,
                        key: const Key('activity-title'),
                        maxLines: 1,
                        style: TeiloTypography.greet,
                      ),
                    ),
                  ],
                ),
              ),
              if (isBlank)
                StaggeredEntrance(
                  1,
                  Padding(
                    padding: const EdgeInsets.only(top: TeiloSpacing.x8),
                    child: TeiloEmptyCard(
                      l10n.activityEmptyTitle,
                      l10n.activityEmptyBody,
                      key: const Key('activity-empty'),
                    ),
                  ),
                ),
              if (data != null)
                StaggeredEntrance(
                  isBlank ? 2 : 1,
                  _FilterChips(
                    groups: data.groups,
                    selectedGroupId: _selectedGroupId,
                    onSelected: _selectGroup,
                  ),
                ),
              if (isEmptyFilter)
                StaggeredEntrance(
                  2,
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: TeiloSpacing.x2,
                      vertical: TeiloSpacing.x11,
                    ),
                    child: Center(
                      child: Text(
                        l10n.activityNoEventsInGroup,
                        key: const Key('activity-no-events'),
                        textAlign: TextAlign.center,
                        style: TeiloTypography.bodySmall.copyWith(
                          color: TeiloColors.muted,
                        ),
                      ),
                    ),
                  ),
                )
              else
                ...sectionWidgets,
              if (sections.isNotEmpty)
                ActivityPagerFooter(
                  key: const Key('activity-pager'),
                  pager: pager,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilterChips extends StatelessWidget {
  const new({
    required this.groups,
    required this.selectedGroupId,
    required this.onSelected,
  });

  final List<ActivityGroupFilterData> groups;
  final String? selectedGroupId;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Semantics(
      container: true,
      label: l10n.activityFilterLabel,
      child: Padding(
        padding: const EdgeInsets.only(
          top: TeiloSpacing.x6,
          left: TeiloSpacing.x1,
          right: TeiloSpacing.x1,
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const ClampingScrollPhysics(),
          child: Row(
            children: <Widget>[
              _ActivityFilterChip(
                key: const Key('activity-filter-all'),
                label: l10n.activityFilterAll,
                selected: selectedGroupId == null,
                onTap: () => onSelected(null),
              ),
              for (final group in groups) ...<Widget>[
                const SizedBox(width: TeiloSpacing.x4),
                _ActivityFilterChip(
                  key: ValueKey<String>('activity-filter-${group.id}'),
                  label: group.name,
                  selected: selectedGroupId == group.id,
                  onTap: () => onSelected(group.id),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ActivityFilterChip extends StatelessWidget {
  const new({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final motion = TeiloMotion.resolve(context);
    return TeiloInteractive(
      onTap: onTap,
      selected: selected,
      semanticLabel: label,
      borderRadius: TeiloBorders.all(TeiloRadii.pill),
      minWidth: TeiloSizes.minTouchTarget,
      minHeight: TeiloSizes.minTouchTarget,
      child: AnimatedContainer(
        duration: motion.quick,
        curve: motion.easeStandard,
        height: TeiloSizes.keySmall,
        padding: const EdgeInsets.symmetric(horizontal: TeiloSpacing.x6),
        decoration: BoxDecoration(
          color: selected ? TeiloColors.signal : TeiloColors.panel,
          borderRadius: TeiloBorders.all(TeiloRadii.pill),
          border: Border.all(
            color: selected ? TeiloColors.signal : TeiloColors.lineHairline,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          label.toUpperCase(),
          maxLines: 1,
          softWrap: false,
          style: TeiloTypography.keySmallLabel.copyWith(
            color: selected ? TeiloColors.ink : TeiloColors.muted,
          ),
        ),
      ),
    );
  }
}

class _ActivityDaySection extends StatelessWidget {
  const new({
    super.key,
    required this.section,
    required this.firstRowIndex,
    required this.onRowTap,
  });

  final ActivityDaySectionData section;
  final int firstRowIndex;
  final ValueChanged<ActivityFeedRowData> onRowTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(
            TeiloSpacing.x1,
            TeiloSpacing.x11,
            TeiloSpacing.x1,
            TeiloSpacing.x5,
          ),
          child: Row(
            children: <Widget>[
              Semantics(
                header: true,
                child: Text(
                  section.label.toUpperCase(),
                  style: TeiloTypography.labelMono.copyWith(
                    color: TeiloColors.paper,
                  ),
                ),
              ),
              const SizedBox(width: TeiloSpacing.x5),
              Expanded(
                child: Container(
                  height: TeiloSizes.focusRing / TeiloSizes.focusRing,
                  color: TeiloColors.lineHairline,
                ),
              ),
            ],
          ),
        ),
        TeiloTile(
          borderRadius: TeiloRadii.xl,
          child: ClipRRect(
            borderRadius: TeiloBorders.all(TeiloRadii.xl),
            child: Column(
              children: <Widget>[
                for (
                  var index = 0;
                  index < section.rows.length;
                  index++
                ) ...<Widget>[
                  if (index > 0)
                    Container(
                      height: TeiloSizes.focusRing / TeiloSizes.focusRing,
                      color: TeiloColors.lineHairline,
                    ),
                  StaggeredEntrance(
                    firstRowIndex + index,
                    ActivityRow(
                      key: ValueKey<String>(
                        'activity-row-${section.rows[index].id}',
                      ),
                      row: section.rows[index],
                      onTap: () => onRowTap(section.rows[index]),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
