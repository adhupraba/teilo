import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/routes.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/motion/stagger.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/friends/data/friends_repository.dart';
import 'package:teilo/features/friends/presentation/widgets/friend_row.dart';
import 'package:teilo/features/groups/presentation/new_group_sheet.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Friends tab root (`ui-spec.md` §5.18).
class FriendsScreen extends ConsumerStatefulWidget {
  /// Creates the Friends tab root.
  const new({super.key});

  @override
  ConsumerState<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends ConsumerState<FriendsScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openNewGroup() {
    unawaited(showNewGroupSheet(context));
  }

  void _openFriend(String userId) {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      unawaited(router.push(TeiloRoutes.friend(userId)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final data = ref.watch(friendsProvider).value;
    final padding = MediaQuery.paddingOf(context);
    final isIos = Theme.of(context).platform == TargetPlatform.iOS;
    final desiredTop = isIos
        ? TeiloSizes.safeContentTopIos
        : TeiloSizes.safeContentTopAndroid;
    final top = math.max(0, desiredTop - padding.top) + padding.top;
    final left = math.max(TeiloSpacing.screenHorizontal, padding.left);
    final right = math.max(TeiloSpacing.screenHorizontal, padding.right);
    final allFriends = data?.friends ?? const <FriendRowData>[];
    final trimmedQuery = _query.trim();
    final normalizedQuery = trimmedQuery.toLowerCase();
    final filtered = normalizedQuery.isEmpty
        ? allFriends
        : allFriends
              .where(
                (friend) =>
                    friend.displayName.toLowerCase().contains(normalizedQuery),
              )
              .toList();
    final countLabel = allFriends.length.toString().padLeft(2, '0');

    return Scaffold(
      key: const Key('friends-screen'),
      backgroundColor: TeiloColors.graphite,
      body: SingleChildScrollView(
        key: const Key('friends-scroll'),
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
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    l10n.friendsKicker.toUpperCase(),
                    key: const Key('friends-kicker'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TeiloTypography.labelMono,
                  ),
                  const SizedBox(height: TeiloSpacing.x3),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      l10n.tabFriends,
                      key: const Key('friends-title'),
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
              TeiloSearch(
                _searchController,
                key: const Key('friends-search'),
                placeholder: l10n.friendsSearchPlaceholder,
                clearSemanticLabel: l10n.clearSearch,
                onChanged: (value) {
                  setState(() {
                    _query = value;
                  });
                },
              ),
            ),
            if (data != null) ...<Widget>[
              if (allFriends.isEmpty)
                StaggeredEntrance(
                  2,
                  Padding(
                    padding: const EdgeInsets.only(top: TeiloSpacing.x4),
                    child: TeiloEmptyCard(
                      l10n.friendsEmptyTitle,
                      l10n.friendsEmptyBody,
                      key: const Key('friends-empty'),
                      action: Align(
                        alignment: Alignment.centerLeft,
                        child: IntrinsicWidth(
                          child: TeiloKey(
                            l10n.groupsNewGroup,
                            key: const Key('friends-empty-cta'),
                            variant: TeiloKeyVariant.signal,
                            onTap: _openNewGroup,
                          ),
                        ),
                      ),
                    ),
                  ),
                )
              else if (filtered.isEmpty)
                StaggeredEntrance(
                  2,
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: TeiloSpacing.x2,
                      vertical: TeiloSpacing.x11,
                    ),
                    child: Center(
                      child: Text(
                        l10n.friendsNoMatches(trimmedQuery),
                        key: const Key('friends-no-matches'),
                        textAlign: TextAlign.center,
                        style: TeiloTypography.bodySmall.copyWith(
                          color: TeiloColors.muted,
                        ),
                      ),
                    ),
                  ),
                )
              else ...<Widget>[
                StaggeredEntrance(
                  2,
                  _FriendsSectionHeader(
                    title: l10n.friendsSectionHeader(countLabel),
                    trailing: l10n.friendsPerCurrency,
                  ),
                ),
                StaggeredEntrance(
                  3,
                  TeiloTile(
                    borderRadius: TeiloRadii.xl,
                    child: ClipRRect(
                      borderRadius: TeiloBorders.all(TeiloRadii.xl),
                      child: Column(
                        children: <Widget>[
                          for (
                            var index = 0;
                            index < filtered.length;
                            index++
                          ) ...<Widget>[
                            if (index > 0)
                              Container(
                                height:
                                    TeiloSizes.focusRing / TeiloSizes.focusRing,
                                color: TeiloColors.lineHairline,
                              ),
                            FriendRow(
                              key: ValueKey<String>(
                                'friend-row-${filtered[index].userId}',
                              ),
                              friend: filtered[index],
                              fallbackAvatarIndex: index,
                              onTap: () => _openFriend(filtered[index].userId),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ],
              StaggeredEntrance(
                4,
                Padding(
                  padding: const EdgeInsets.only(
                    top: TeiloSpacing.x8,
                    left: TeiloSpacing.x1,
                    right: TeiloSpacing.x1,
                  ),
                  child: Text(
                    l10n.friendsNote,
                    key: const Key('friends-note'),
                    style: TeiloTypography.labelMono.copyWith(
                      color: TeiloColors.faint,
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

class _FriendsSectionHeader extends StatelessWidget {
  const new({required this.title, required this.trailing});

  final String title;
  final String trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      key: const Key('friends-section-header'),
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
