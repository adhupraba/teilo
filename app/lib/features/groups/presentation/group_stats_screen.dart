import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/routes.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/money/money.dart';
import 'package:teilo/core/money/money_formatter.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/motion/stagger.dart';
import 'package:teilo/design/motion/tween_number.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/groups/data/group_detail_repository.dart'
    show resolveMemberName;
import 'package:teilo/features/groups/data/stats_provider.dart';
import 'package:teilo/features/groups/presentation/widgets/expense_row.dart'
    show expenseCategoryFor, expenseCategoryLabel;
import 'package:teilo/features/groups/presentation/widgets/icon_colour_picker.dart'
    show groupMonogramFor;
import 'package:teilo/features/groups/presentation/widgets/stat_bars.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Group stats screen (`ui-spec.md` §5.12).
///
/// Computes totals, your share, category totals and out-of-pocket paid-by
/// totals locally from non-deleted expenses only. There is no currency switch
/// and no network read beyond an unknown group's local snapshot.
class GroupStatsScreen extends ConsumerStatefulWidget {
  /// Creates the Group stats screen for [groupId].
  const new({super.key, required this.groupId});

  /// Owning group id from the route path.
  final String groupId;

  @override
  ConsumerState<GroupStatsScreen> createState() => _GroupStatsScreenState();
}

class _GroupStatsScreenState extends ConsumerState<GroupStatsScreen> {
  void _goBack() {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      if (router.canPop()) {
        router.pop();
      } else {
        router.go(TeiloRoutes.group(widget.groupId));
      }
      return;
    }
    Navigator.maybePop(context);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final data = ref.watch(groupStatsProvider(widget.groupId)).value;
    final padding = MediaQuery.paddingOf(context);
    final isIos = Theme.of(context).platform == TargetPlatform.iOS;
    final desiredTop = isIos
        ? TeiloSizes.safeContentTopIos
        : TeiloSizes.safeContentTopAndroid;
    final top = math.max(0, desiredTop - padding.top) + padding.top;
    final left = math.max(TeiloSpacing.screenHorizontal, padding.left);
    final right = math.max(TeiloSpacing.screenHorizontal, padding.right);
    final bottom = padding.bottom + TeiloSpacing.x20;

    if (data == null) {
      return Scaffold(
        key: const Key('group-stats-screen'),
        backgroundColor: TeiloColors.graphite,
        body: SingleChildScrollView(
          key: const Key('group-stats-scroll'),
          padding: EdgeInsets.fromLTRB(left, top, right, bottom),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _StatsTopBar(
                title: l10n.groupStatsTitle.toUpperCase(),
                onBack: _goBack,
              ),
              const SizedBox(height: TeiloSpacing.x6),
              TeiloTile(
                key: const Key('group-stats-loading'),
                padding: const EdgeInsets.all(TeiloSpacing.x8),
                child: Text(
                  l10n.groupLoadLoading,
                  style: TeiloTypography.labelMono,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final currency = data.currency;
    String formatMoney(int minorUnits) {
      return MoneyFormatter.format(
        Money(minorUnits: minorUnits.abs(), currency: currency),
        locale: 'en_US',
      );
    }

    return Scaffold(
      key: const Key('group-stats-screen'),
      backgroundColor: TeiloColors.graphite,
      body: SingleChildScrollView(
        key: const Key('group-stats-scroll'),
        padding: EdgeInsets.fromLTRB(left, top, right, bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            StaggeredEntrance(
              0,
              _StatsTopBar(
                title: data.group.name.toUpperCase(),
                onBack: _goBack,
              ),
            ),
            const SizedBox(height: TeiloSpacing.x6),
            StaggeredEntrance(
              1,
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          l10n.groupStatsKicker.toUpperCase(),
                          key: const Key('group-stats-kicker'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TeiloTypography.labelMono,
                        ),
                        const SizedBox(height: TeiloSpacing.x3),
                        Semantics(
                          header: true,
                          child: Text(
                            l10n.groupStatsHeading,
                            key: const Key('group-stats-title'),
                            style: TeiloTypography.title,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: TeiloSpacing.x4),
                  Padding(
                    padding: const EdgeInsets.only(bottom: TeiloSpacing.x1),
                    child: Text(
                      l10n.groupStatsCurrencyOnly(currency.code).toUpperCase(),
                      key: const Key('group-stats-currency-only'),
                      maxLines: 1,
                      style: TeiloTypography.labelMono.copyWith(
                        color: TeiloColors.faint,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: TeiloSpacing.x6),
            if (!data.hasExpenses) ...<Widget>[
              StaggeredEntrance(
                2,
                TeiloTile(
                  key: const Key('group-stats-empty'),
                  padding: const EdgeInsets.all(TeiloSpacing.x9),
                  child: Text(
                    l10n.groupStatsEmpty,
                    key: const Key('group-stats-empty-copy'),
                    style: TeiloTypography.emptyBody,
                  ),
                ),
              ),
            ] else ...<Widget>[
              StaggeredEntrance(
                2,
                _TotalHero(data: data, formatMoney: formatMoney),
              ),
              const SizedBox(height: TeiloSpacing.x5),
              StaggeredEntrance(
                3,
                _CategoryCard(data: data, formatMoney: formatMoney),
              ),
              const SizedBox(height: TeiloSpacing.x5),
              StaggeredEntrance(
                4,
                _PaidByCard(data: data, formatMoney: formatMoney),
              ),
              const SizedBox(height: TeiloSpacing.x8),
              StaggeredEntrance(
                5,
                Text(
                  l10n.groupStatsCurrencyNote(currency.code),
                  key: const Key('group-stats-note'),
                  style: TeiloTypography.hintText,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatsTopBar extends StatelessWidget {
  const new({required this.title, required this.onBack});

  final String title;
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
          key: const Key('group-stats-back'),
          icon: backIcon,
          semanticLabel: l10n.back,
          onTap: onBack,
        ),
        Expanded(
          child: Center(
            child: Text(
              title,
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

class _TotalHero extends StatelessWidget {
  const new({required this.data, required this.formatMoney});

  final GroupStatsData data;
  final String Function(int minorUnits) formatMoney;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final currency = data.currency;
    final totalFormatted = formatMoney(data.totalMinor);
    final shareFormatted = formatMoney(data.yourShareMinor);
    final sharePercent = l10n.groupStatsPercent(data.yourSharePercent);
    return TeiloTile(
      key: const Key('group-stats-hero'),
      paper: true,
      padding: const EdgeInsets.all(TeiloSpacing.x8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            l10n.groupStatsTotalSpent.toUpperCase(),
            key: const Key('group-stats-total-label'),
            style: TeiloTypography.inkOnPaper,
          ),
          const SizedBox(height: TeiloSpacing.x5),
          Semantics(
            container: true,
            label: l10n.groupStatsTotalAria(totalFormatted, currency.code),
            excludeSemantics: true,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: TweenedNumber(
                data.totalMinor,
                formatMoney,
                key: const Key('group-stats-total'),
                style: TeiloTypography.statsAmount,
              ),
            ),
          ),
          const SizedBox(height: TeiloSpacing.x6),
          Semantics(
            container: true,
            label: l10n.groupStatsShareAria(
              sharePercent,
              shareFormatted,
              currency.code,
            ),
            excludeSemantics: true,
            child: Row(
              children: <Widget>[
                Container(
                  key: const Key('group-stats-share-badge'),
                  height: TeiloSizes.shareBadgeHeight,
                  padding: const EdgeInsets.symmetric(
                    horizontal: TeiloSpacing.x5,
                  ),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: TeiloColors.ink,
                    borderRadius: TeiloBorders.all(TeiloRadii.sm),
                  ),
                  child: TweenedNumber(
                    data.yourSharePercent,
                    l10n.groupStatsPercent,
                    key: const Key('group-stats-share-percent'),
                    style: TeiloTypography.shareBadge,
                  ),
                ),
                const SizedBox(width: TeiloSpacing.x4),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: TweenedNumber(
                      data.yourShareMinor,
                      (value) => l10n
                          .groupStatsShareLabel(formatMoney(value))
                          .toUpperCase(),
                      key: const Key('group-stats-share-label'),
                      style: TeiloTypography.inkOnPaper,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryCard extends StatelessWidget {
  const new({required this.data, required this.formatMoney});

  final GroupStatsData data;
  final String Function(int minorUnits) formatMoney;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final currency = data.currency;
    return TeiloTile(
      key: const Key('group-stats-categories'),
      padding: const EdgeInsets.fromLTRB(
        TeiloSpacing.x8,
        TeiloSpacing.x7,
        TeiloSpacing.x8,
        TeiloSpacing.x6,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    l10n.groupStatsByCategory.toUpperCase(),
                    style: TeiloTypography.labelMono,
                  ),
                ),
              ),
              const SizedBox(width: TeiloSpacing.x4),
              Text(
                l10n
                    .groupStatsCategoryCount(data.categories.length)
                    .toUpperCase(),
                key: const Key('group-stats-category-count'),
                maxLines: 1,
                style: TeiloTypography.labelMonoSmall.copyWith(
                  color: TeiloColors.faint,
                ),
              ),
            ],
          ),
          for (var index = 0; index < data.categories.length; index++)
            _categoryRow(
              context,
              l10n,
              data.categories[index],
              index,
              currency,
            ),
        ],
      ),
    );
  }

  Widget _categoryRow(
    BuildContext context,
    AppLocalizations l10n,
    GroupStatsCategoryTotal item,
    int index,
    Currency currency,
  ) {
    final category = expenseCategoryFor(item.category);
    final label = expenseCategoryLabel(l10n, item.category);
    final percent = l10n.groupStatsPercent(item.percent);
    final amount = formatMoney(item.amountMinor);
    return GroupStatsBarRow(
      key: ValueKey<String>('group-stats-category-${item.category}'),
      leading: TeiloCategoryTile(
        category.code,
        category.tone,
        size: TeiloSizes.categoryTileSmall,
      ),
      label: label,
      amountMinor: item.amountMinor,
      currency: currency,
      percent: item.percent,
      barFraction: item.barFraction,
      leadingFill: index == 0,
      semanticLabel: l10n.groupStatsCategoryRowAria(
        label,
        amount,
        currency.code,
        percent,
      ),
      amountKey: ValueKey<String>(
        'group-stats-category-amount-${item.category}',
      ),
      percentKey: ValueKey<String>(
        'group-stats-category-percent-${item.category}',
      ),
      barKey: ValueKey<String>('group-stats-category-bar-${item.category}'),
    );
  }
}

class _PaidByCard extends StatelessWidget {
  const new({required this.data, required this.formatMoney});

  final GroupStatsData data;
  final String Function(int minorUnits) formatMoney;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final currency = data.currency;
    return TeiloTile(
      key: const Key('group-stats-paid-by'),
      padding: const EdgeInsets.fromLTRB(
        TeiloSpacing.x8,
        TeiloSpacing.x7,
        TeiloSpacing.x8,
        TeiloSpacing.x6,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    l10n.groupStatsPaidBy.toUpperCase(),
                    style: TeiloTypography.labelMono,
                  ),
                ),
              ),
              const SizedBox(width: TeiloSpacing.x4),
              Text(
                l10n.groupStatsOutOfPocket.toUpperCase(),
                maxLines: 1,
                style: TeiloTypography.labelMonoSmall.copyWith(
                  color: TeiloColors.faint,
                ),
              ),
            ],
          ),
          for (var index = 0; index < data.paidBy.length; index++)
            _paidRow(l10n, data.paidBy[index], index, currency),
        ],
      ),
    );
  }

  Widget _paidRow(
    AppLocalizations l10n,
    GroupStatsPaidByTotal item,
    int index,
    Currency currency,
  ) {
    final profile = data.profiles[item.userId];
    final name = profile != null && profile.displayName.isNotEmpty
        ? profile.displayName
        : resolveMemberName(
            userId: item.userId,
            currentUserId: data.currentUserId,
            profiles: data.profiles,
            l10n: l10n,
          );
    const tones = TeiloIcons.avatarTones;
    final toneIndex =
        profile?.avatarColor ?? data.memberIds.indexOf(item.userId);
    final tone =
        tones[(toneIndex % tones.length + tones.length) % tones.length];
    final percent = l10n.groupStatsPercent(item.percent);
    final amount = formatMoney(item.amountMinor);
    return GroupStatsBarRow(
      key: ValueKey<String>('group-stats-paid-${item.userId}'),
      leading: TeiloAvatar(
        groupMonogramFor(name, fallback: '?'),
        tone,
        size: TeiloSizes.avatarSmall,
      ),
      label: name,
      amountMinor: item.amountMinor,
      currency: currency,
      percent: item.percent,
      barFraction: item.barFraction,
      leadingFill: index == 0,
      semanticLabel: l10n.groupStatsPaidRowAria(
        name,
        amount,
        currency.code,
        percent,
      ),
      amountKey: ValueKey<String>('group-stats-paid-amount-${item.userId}'),
      percentKey: ValueKey<String>('group-stats-paid-percent-${item.userId}'),
      barKey: ValueKey<String>('group-stats-paid-bar-${item.userId}'),
    );
  }
}
