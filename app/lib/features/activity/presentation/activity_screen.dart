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

  static const int _animatedRowLimit = 8;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final selectedGroupId = _selectedGroupId;
    final data = ref.watch(activityFeedProvider(selectedGroupId)).value;
    final pager = ref.watch(
      activityPagerProvider(activityScopeKey(selectedGroupId)),
    );

    if (selectedGroupId != null &&
        data != null &&
        !data.groups.any((group) => group.id == selectedGroupId)) {
      final missingGroupId = selectedGroupId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _selectedGroupId != missingGroupId) {
          return;
        }
        final current = ref.read(activityFeedProvider(missingGroupId)).value;
        if (current != null &&
            current.groups.any((group) => group.id == missingGroupId)) {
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
    final sections = data?.sections ?? const <ActivityDaySectionData>[];

    return Scaffold(
      key: const Key('activity-screen'),
      backgroundColor: TeiloColors.graphite,
      body: RefreshIndicator(
        onRefresh: _refresh,
        color: TeiloColors.signal,
        backgroundColor: TeiloColors.panel,
        child: AnimatedBuilder(
          animation: pager,
          builder: (context, _) {
            final filterLoadedEmpty =
                selectedGroupId != null &&
                sections.isEmpty &&
                pager.pagesLoaded > 0 &&
                !pager.hasMore &&
                !pager.isLoading &&
                !pager.hasError;
            final showFilterEmpty = filterLoadedEmpty;
            final showPagerFooter =
                sections.isNotEmpty ||
                (selectedGroupId != null &&
                    sections.isEmpty &&
                    !showFilterEmpty);
            final horizontal = EdgeInsets.only(left: left, right: right);
            final slivers = <Widget>[
              SliverPadding(
                padding: EdgeInsets.fromLTRB(left, top, right, 0),
                sliver: SliverToBoxAdapter(
                  child: StaggeredEntrance(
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
                ),
              ),
              if (isBlank)
                SliverPadding(
                  padding: horizontal,
                  sliver: SliverToBoxAdapter(
                    child: StaggeredEntrance(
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
                  ),
                ),
              if (data != null)
                SliverPadding(
                  padding: horizontal,
                  sliver: SliverToBoxAdapter(
                    child: StaggeredEntrance(
                      isBlank ? 2 : 1,
                      _FilterChips(
                        groups: data.groups,
                        selectedGroupId: selectedGroupId,
                        onSelected: _selectGroup,
                      ),
                    ),
                  ),
                ),
              if (showFilterEmpty)
                SliverPadding(
                  padding: horizontal,
                  sliver: SliverToBoxAdapter(
                    child: StaggeredEntrance(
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
                    ),
                  ),
                )
              else
                ..._buildDaySlivers(sections, horizontal),
              if (showPagerFooter)
                SliverPadding(
                  padding: horizontal,
                  sliver: SliverToBoxAdapter(
                    child: KeyedSubtree(
                      key: ValueKey<String>(
                        'activity-pager-scope-'
                        '${activityScopeKey(selectedGroupId)}',
                      ),
                      child: ActivityPagerFooter(
                        key: const Key('activity-pager'),
                        pager: pager,
                      ),
                    ),
                  ),
                ),
              SliverToBoxAdapter(child: SizedBox(height: bottom)),
            ];

            return CustomScrollView(
              key: const Key('activity-scroll'),
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: slivers,
            );
          },
        ),
      ),
    );
  }

  List<Widget> _buildDaySlivers(
    List<ActivityDaySectionData> sections,
    EdgeInsets horizontal,
  ) {
    final slivers = <Widget>[];
    var rowIndex = 0;
    for (final section in sections) {
      final firstRowIndex = rowIndex;
      rowIndex += section.rows.length;
      final headingSliver = SliverPadding(
        padding: horizontal,
        sliver: SliverToBoxAdapter(
          child: KeyedSubtree(
            key: ValueKey<String>(
              'activity-day-${section.date.toIso8601String()}',
            ),
            child: _ActivityDayHeading(section: section),
          ),
        ),
      );
      final rowsSliver = SliverPadding(
        padding: horizontal,
        sliver: SliverList.builder(
          itemCount: section.rows.length,
          itemBuilder: (context, index) {
            final row = section.rows[index];
            final rowWidget = ActivityRow(
              key: ValueKey<String>('activity-row-${row.id}'),
              row: row,
              onTap: () => _openRow(row),
            );
            final globalIndex = firstRowIndex + index;
            final isFirst = index == 0;
            final isLast = index == section.rows.length - 1;
            final BorderRadius borderRadius;
            if (isFirst && isLast) {
              borderRadius = TeiloBorders.all(TeiloRadii.xl);
            } else if (isFirst) {
              borderRadius = TeiloBorders.top(TeiloRadii.xl);
            } else if (isLast) {
              borderRadius = TeiloBorders.bottom(TeiloRadii.xl);
            } else {
              borderRadius = BorderRadius.zero;
            }
            const side = BorderSide(color: TeiloColors.lineHairline);
            final border = Border(
              top: isFirst ? side : BorderSide.none,
              bottom: isLast ? side : BorderSide.none,
              left: side,
              right: side,
            );
            return DecoratedBox(
              decoration: BoxDecoration(
                color: TeiloColors.panel,
                borderRadius: borderRadius,
                border: border,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (!isFirst)
                    Container(
                      height: TeiloSizes.focusRing / TeiloSizes.focusRing,
                      color: TeiloColors.lineHairline,
                    ),
                  if (globalIndex < _animatedRowLimit)
                    StaggeredEntrance(globalIndex, rowWidget)
                  else
                    rowWidget,
                ],
              ),
            );
          },
        ),
      );
      slivers
        ..add(headingSliver)
        ..add(rowsSliver);
    }
    return slivers;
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

class _ActivityDayHeading extends StatelessWidget {
  const new({required this.section});

  final ActivityDaySectionData section;

  @override
  Widget build(BuildContext context) {
    return Padding(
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
    );
  }
}
