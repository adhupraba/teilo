import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/routes.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/motion/stagger.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/friends/data/friends_repository.dart';
import 'package:teilo/features/friends/presentation/widgets/balance_rows.dart';
import 'package:teilo/features/groups/presentation/widgets/group_row.dart';
import 'package:teilo/features/groups/presentation/widgets/icon_colour_picker.dart'
    show groupMonogramFor;
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Friend detail screen (`ui-spec.md` §5.19).
class FriendDetailScreen extends ConsumerWidget {
  /// Creates the Friend detail screen for [userId].
  const new({super.key, required this.userId});

  /// Friend user identifier from the route path.
  final String userId;

  void _goBack(BuildContext context) {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      if (router.canPop()) {
        router.pop();
      } else {
        router.go(TeiloRoutes.friends);
      }
      return;
    }
    Navigator.maybePop(context);
  }

  void _openGroup(BuildContext context, String groupId) {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.go(goGroup(groupId));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final data = ref.watch(friendDetailProvider(userId)).value;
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
      key: const Key('friend-detail-screen'),
      backgroundColor: TeiloColors.graphite,
      body: SingleChildScrollView(
        key: const Key('friend-detail-scroll'),
        padding: EdgeInsets.fromLTRB(left, top, right, bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            StaggeredEntrance(0, _FriendTopBar(onBack: () => _goBack(context))),
            if (data != null) ...<Widget>[
              const SizedBox(height: TeiloSpacing.x4),
              StaggeredEntrance(1, _FriendProfileTile(data: data)),
              StaggeredEntrance(
                2,
                _FriendSectionHeader(
                  key: const Key('friend-detail-balances-header'),
                  title: l10n.friendDetailPairwiseBalances,
                  trailing: l10n.friendsPerCurrency,
                ),
              ),
              if (data.hasOpenBalance)
                StaggeredEntrance(
                  3,
                  FriendBalanceRows(
                    key: const Key('friend-detail-balances'),
                    balances: data.balances,
                  ),
                )
              else
                StaggeredEntrance(
                  3,
                  TeiloEmptyCard(
                    l10n.friendDetailEmptyTitle,
                    l10n.friendDetailEmptyBody(data.displayName),
                    key: const Key('friend-detail-empty'),
                  ),
                ),
              StaggeredEntrance(
                4,
                Padding(
                  padding: const EdgeInsets.only(
                    top: TeiloSpacing.x8,
                    left: TeiloSpacing.x1,
                    right: TeiloSpacing.x1,
                  ),
                  child: Text(
                    l10n.friendDetailNote,
                    key: const Key('friend-detail-note'),
                    style: TeiloTypography.labelMono.copyWith(
                      color: TeiloColors.faint,
                    ),
                  ),
                ),
              ),
              StaggeredEntrance(
                5,
                _FriendSectionHeader(
                  key: const Key('friend-detail-shared-header'),
                  title: l10n.friendDetailSharedGroups,
                  trailing: l10n.friendDetailSharedGroupCount(
                    data.sharedGroupCount,
                  ),
                ),
              ),
              if (data.sharedGroups.isNotEmpty)
                StaggeredEntrance(
                  6,
                  TeiloTile(
                    key: const Key('friend-detail-shared-groups'),
                    borderRadius: TeiloRadii.xl,
                    child: ClipRRect(
                      borderRadius: TeiloBorders.all(TeiloRadii.xl),
                      child: Column(
                        children: <Widget>[
                          for (
                            var index = 0;
                            index < data.sharedGroups.length;
                            index++
                          ) ...<Widget>[
                            if (index > 0)
                              Container(
                                height:
                                    TeiloSizes.focusRing / TeiloSizes.focusRing,
                                color: TeiloColors.lineHairline,
                              ),
                            GroupRow(
                              key: ValueKey<String>(
                                'friend-group-row-'
                                '${data.sharedGroups[index].id}',
                              ),
                              group: data.sharedGroups[index],
                              onTap: () => _openGroup(
                                context,
                                data.sharedGroups[index].id,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FriendTopBar extends StatelessWidget {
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
          key: const Key('friend-detail-back'),
          icon: backIcon,
          semanticLabel: l10n.back,
          onTap: onBack,
        ),
        Expanded(
          child: Center(
            child: Text(
              l10n.friendDetailTitle.toUpperCase(),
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

class _FriendProfileTile extends StatelessWidget {
  const new({required this.data});

  final FriendDetailData data;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    const tones = TeiloIcons.avatarTones;
    final colorIndex = data.avatarColor ?? 0;
    final tone =
        tones[(colorIndex % tones.length + tones.length) % tones.length];
    final initials = groupMonogramFor(data.displayName, fallback: '?');
    return TeiloTile(
      key: const Key('friend-detail-profile'),
      padding: const EdgeInsets.fromLTRB(
        TeiloSpacing.x8,
        TeiloSpacing.x10,
        TeiloSpacing.x8,
        TeiloSpacing.x9,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          TeiloAvatar(initials, tone, size: TeiloSizes.avatarLarge),
          const SizedBox(height: TeiloSpacing.x4),
          Text(
            data.displayName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TeiloTypography.bodyGroupName,
          ),
          const SizedBox(height: TeiloSpacing.x1),
          Text(
            l10n
                .friendDetailSharedGroupCount(data.sharedGroupCount)
                .toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TeiloTypography.labelMono,
          ),
        ],
      ),
    );
  }
}

class _FriendSectionHeader extends StatelessWidget {
  const new({super.key, required this.title, required this.trailing});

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
            overflow: TextOverflow.ellipsis,
            style: TeiloTypography.labelMonoSmall,
          ),
        ],
      ),
    );
  }
}
