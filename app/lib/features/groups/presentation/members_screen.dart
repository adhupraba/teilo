import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/routes.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/ledger/balance_calculator.dart';
import 'package:teilo/core/money/money.dart';
import 'package:teilo/core/money/money_formatter.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/motion/stagger.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/common/presentation/confirm_sheet.dart';
import 'package:teilo/features/groups/data/group_detail_repository.dart';
import 'package:teilo/features/groups/data/groups_repository.dart';
import 'package:teilo/features/groups/data/invites_repository.dart';
import 'package:teilo/features/groups/presentation/add_member_sheet.dart';
import 'package:teilo/features/groups/presentation/share_invite_sheet.dart';
import 'package:teilo/features/groups/presentation/widgets/empty_group_state.dart';
import 'package:teilo/features/groups/presentation/widgets/icon_colour_picker.dart';
import 'package:teilo/features/groups/presentation/widgets/owner_rules.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Members & invites screen (`ui-spec.md` §5.26).
class MembersScreen extends ConsumerStatefulWidget {
  /// Creates the Members & invites screen for [groupId].
  const new({super.key, required this.groupId});

  /// Group identifier from the route path.
  final String groupId;

  @override
  ConsumerState<MembersScreen> createState() => _MembersScreenState();
}

class _MembersScreenState extends ConsumerState<MembersScreen> {
  bool _refreshTriggered = false;
  String? _notice;
  final Set<String> _busyInviteIds = <String>{};
  final Set<String> _busyRemoveIds = <String>{};

  void _goBack() {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      if (router.canPop()) {
        router.pop();
      } else {
        router.go(TeiloRoutes.groupSettings(widget.groupId));
      }
      return;
    }
    Navigator.maybePop(context);
  }

  Future<void> _refreshInvites() async {
    if (!mounted) {
      return;
    }
    try {
      await ref.read(invitesRepositoryProvider).listActive(widget.groupId);
    } on Object {
      // Offline or failed refresh keeps the locally cached active links.
    }
  }

  Future<void> _openAdd(GroupSettingsData data) async {
    final name = await showAddKnownMemberSheet(
      context,
      groupId: widget.groupId,
      groupName: data.group.name,
    );
    if (name == null || !mounted) {
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    setState(() {
      _notice = l10n.membersMemberAddedNotice(name);
    });
  }

  Future<void> _openShare(
    GroupSettingsData data, {
    bool forceCreateNewLink = false,
  }) {
    return showShareInviteSheet(
      context,
      groupId: widget.groupId,
      groupName: data.group.name,
      icon: data.group.icon,
      color: data.group.color,
      forceCreateNewLink: forceCreateNewLink,
    );
  }

  Future<void> _revoke(InviteLink link) async {
    if (_busyInviteIds.contains(link.id)) {
      return;
    }
    setState(() {
      _busyInviteIds.add(link.id);
    });
    try {
      await ref
          .read(invitesRepositoryProvider)
          .revokeLink(widget.groupId, link.id);
      if (!mounted) {
        return;
      }
      final l10n = AppLocalizations.of(context)!;
      setState(() {
        _busyInviteIds.remove(link.id);
        _notice = l10n.membersInviteRevokedNotice;
      });
    } on Object {
      if (!mounted) {
        return;
      }
      final l10n = AppLocalizations.of(context)!;
      setState(() {
        _busyInviteIds.remove(link.id);
        _notice = l10n.inviteRevokeError;
      });
    }
  }

  Future<void> _requestRemove(String userId, String name) {
    return showConfirmSheet(
      context,
      kind: ConfirmKind.removeMember,
      memberName: name,
      onConfirm: () => unawaited(_remove(userId, name)),
    );
  }

  Future<void> _remove(String userId, String name) async {
    if (_busyRemoveIds.contains(userId)) {
      return;
    }
    setState(() {
      _busyRemoveIds.add(userId);
    });
    try {
      await ref
          .read(groupsRepositoryProvider)
          .removeMember(widget.groupId, userId);
      if (!mounted) {
        return;
      }
      final l10n = AppLocalizations.of(context)!;
      setState(() {
        _busyRemoveIds.remove(userId);
        _notice = l10n.membersMemberRemovedNotice(name);
      });
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      final l10n = AppLocalizations.of(context)!;
      setState(() {
        _busyRemoveIds.remove(userId);
        _notice = failureNoticeMessage(l10n, error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final state = ref.watch(groupSettingsProvider(widget.groupId));
    final data = state.value;
    if (data != null && !data.left && !_refreshTriggered) {
      _refreshTriggered = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(_refreshInvites());
        }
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
    final bottom = padding.bottom + TeiloSpacing.x20;

    if (data == null) {
      final detailState = ref.watch(groupDetailProvider(widget.groupId));
      return Scaffold(
        key: const Key('members-screen'),
        backgroundColor: TeiloColors.graphite,
        body: SingleChildScrollView(
          key: const Key('members-scroll'),
          padding: EdgeInsets.fromLTRB(left, top, right, bottom),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _MembersTopBar(
                title: l10n.membersInvitesTitle.toUpperCase(),
                onBack: _goBack,
              ),
              const SizedBox(height: TeiloSpacing.x6),
              if (detailState.isError)
                TeiloTile(
                  key: const Key('members-error'),
                  padding: const EdgeInsets.all(TeiloSpacing.x8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        l10n.groupLoadErrorKicker.toUpperCase(),
                        style: TeiloTypography.labelMono,
                      ),
                      const SizedBox(height: TeiloSpacing.x4),
                      Text(
                        l10n.groupLoadErrorBody,
                        style: TeiloTypography.emptyBody,
                      ),
                      const SizedBox(height: TeiloSpacing.x5),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: IntrinsicWidth(
                          child: TeiloKey(
                            l10n.retry,
                            key: const Key('members-retry'),
                            variant: TeiloKeyVariant.signal,
                            onTap: () {
                              unawaited(
                                ref
                                    .read(
                                      groupDetailProvider(widget.groupId)
                                          .notifier,
                                    )
                                    .retry(),
                              );
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              else
                const _MembersLoadingCard(),
            ],
          ),
        ),
      );
    }

    if (data.left) {
      return Scaffold(
        key: const Key('members-screen'),
        backgroundColor: TeiloColors.graphite,
        body: SingleChildScrollView(
          key: const Key('members-scroll'),
          padding: EdgeInsets.fromLTRB(left, top, right, bottom),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _MembersTopBar(
                title: data.group.name.toUpperCase(),
                onBack: _goBack,
              ),
              const SizedBox(height: TeiloSpacing.x6),
              TeiloTile(
                key: const Key('members-unavailable'),
                padding: const EdgeInsets.all(TeiloSpacing.x8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      l10n.groupReadOnlyKicker.toUpperCase(),
                      style: TeiloTypography.labelMono,
                    ),
                    const SizedBox(height: TeiloSpacing.x4),
                    Text(
                      l10n.groupReadOnlyBody,
                      style: TeiloTypography.emptyBody,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    final now = ref.watch(groupsClockProvider).now().toUtc();
    final ownerLine = ownerLineText(
      ownerUserId: data.ownerUserId,
      currentUserId: data.currentUserId,
      profiles: data.profiles,
      l10n: l10n,
    );
    final memberMeta = l10n
        .membersSectionMeta(data.activeMemberCount)
        .toUpperCase();

    return Scaffold(
      key: const Key('members-screen'),
      backgroundColor: TeiloColors.graphite,
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          SingleChildScrollView(
            key: const Key('members-scroll'),
            padding: EdgeInsets.fromLTRB(left, top, right, bottom),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                StaggeredEntrance(
                  0,
                  _MembersTopBar(
                    title: data.group.name.toUpperCase(),
                    onBack: _goBack,
                    onAdd: () => unawaited(_openAdd(data)),
                  ),
                ),
                const SizedBox(height: TeiloSpacing.x6),
                StaggeredEntrance(
                  1,
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        ownerLine.toUpperCase(),
                        key: const Key('members-owner-line'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TeiloTypography.labelMono,
                      ),
                      const SizedBox(height: TeiloSpacing.x3),
                      Semantics(
                        header: true,
                        child: Text(
                          l10n.membersInvitesTitle,
                          key: const Key('members-title'),
                          style: TeiloTypography.title,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: TeiloSpacing.x6),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        l10n.membersSectionTitle.toUpperCase(),
                        style: TeiloTypography.labelMono,
                      ),
                    ),
                    const SizedBox(width: TeiloSpacing.x4),
                    Text(
                      memberMeta,
                      key: const Key('members-section-meta'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TeiloTypography.labelMonoSmall.copyWith(
                        color: TeiloColors.faint,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: TeiloSpacing.x5),
                TeiloTile(
                  key: const Key('members-list'),
                  borderRadius: TeiloRadii.xl,
                  child: ClipRRect(
                    borderRadius: TeiloBorders.all(TeiloRadii.xl),
                    child: Column(
                      children: <Widget>[
                        for (
                          var index = 0;
                          index < data.members.length;
                          index++
                        ) ...<Widget>[
                          if (index > 0)
                            Container(
                              height:
                                  TeiloSizes.focusRing / TeiloSizes.focusRing,
                              color: TeiloColors.lineHairline,
                            ),
                          _MemberRow(
                            key: ValueKey<String>(
                              'member-row-${data.members[index].userId}',
                            ),
                            data: data,
                            member: data.members[index],
                            fallbackIndex: index,
                            busy: _busyRemoveIds.contains(
                              data.members[index].userId,
                            ),
                            onRemove: (name) => unawaited(
                              _requestRemove(data.members[index].userId, name),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: TeiloSpacing.x4),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: TeiloSpacing.x1,
                  ),
                  child: Text(
                    l10n.membersNote,
                    key: const Key('members-note'),
                    style: TeiloTypography.hintText,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(
                    top: TeiloSpacing.sectionHeaderTop,
                    bottom: TeiloSpacing.x5,
                    left: TeiloSpacing.x1,
                    right: TeiloSpacing.x1,
                  ),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          l10n.membersInviteLinksTitle.toUpperCase(),
                          style: TeiloTypography.labelMono,
                        ),
                      ),
                      const SizedBox(width: TeiloSpacing.x4),
                      Text(
                        l10n.membersRevocable.toUpperCase(),
                        style: TeiloTypography.labelMonoSmall.copyWith(
                          color: TeiloColors.faint,
                        ),
                      ),
                    ],
                  ),
                ),
                if (data.activeInvites.isEmpty)
                  EmptyGroupState(
                    key: const Key('members-invites-empty'),
                    title: l10n.membersNoInvitesTitle,
                    body: l10n.membersNoInvitesBody,
                    actionLabel: l10n.membersCreateInviteLink,
                    actionKey: const Key('members-create-invite'),
                    onAction: () => unawaited(_openShare(data)),
                  )
                else ...<Widget>[
                  TeiloTile(
                    key: const Key('members-invites-list'),
                    borderRadius: TeiloRadii.xl,
                    child: ClipRRect(
                      borderRadius: TeiloBorders.all(TeiloRadii.xl),
                      child: Column(
                        children: <Widget>[
                          for (
                            var index = 0;
                            index < data.activeInvites.length;
                            index++
                          ) ...<Widget>[
                            if (index > 0)
                              Container(
                                height:
                                    TeiloSizes.focusRing / TeiloSizes.focusRing,
                                color: TeiloColors.lineHairline,
                              ),
                            _InviteRow(
                              key: ValueKey<String>(
                                'invite-row-${data.activeInvites[index].id}',
                              ),
                              link: data.activeInvites[index],
                              now: now,
                              busy: _busyInviteIds.contains(
                                data.activeInvites[index].id,
                              ),
                              onRevoke: () =>
                                  unawaited(_revoke(data.activeInvites[index])),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: TeiloSpacing.x5),
                  TeiloKey(
                    l10n.membersCreateAnotherInvite,
                    key: const Key('members-create-another-invite'),
                    size: TeiloKeySize.tall,
                    fullWidth: true,
                    onTap: () =>
                        unawaited(_openShare(data, forceCreateNewLink: true)),
                  ),
                ],
                const SizedBox(height: TeiloSpacing.x6),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: TeiloSpacing.x1,
                  ),
                  child: Text(
                    l10n.membersInviteNote,
                    key: const Key('members-invite-note'),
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
              }, key: const Key('members-notice')),
            ),
        ],
      ),
    );
  }
}

class _MembersLoadingCard extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return TeiloTile(
      key: const Key('members-loading'),
      padding: const EdgeInsets.all(TeiloSpacing.x8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const TeiloSkeleton(height: TeiloSizes.avatarLarge),
          const SizedBox(height: TeiloSpacing.x4),
          Text(l10n.groupLoadLoading, style: TeiloTypography.labelMono),
        ],
      ),
    );
  }
}

class _MembersTopBar extends StatelessWidget {
  const new({required this.title, required this.onBack, this.onAdd});

  final String title;
  final VoidCallback onBack;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isIos = Theme.of(context).platform == TargetPlatform.iOS;
    final backIcon = isIos ? LucideIcons.chevronLeft : LucideIcons.arrowLeft;
    return Row(
      children: <Widget>[
        TeiloKey(
          '',
          key: const Key('members-back'),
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
        if (onAdd != null)
          TeiloKey(
            l10n.membersAddKey,
            key: const Key('members-add'),
            onTap: onAdd,
          )
        else
          const SizedBox(width: TeiloSizes.minTouchTarget),
      ],
    );
  }
}

class _MemberRow extends StatelessWidget {
  const new({
    super.key,
    required this.data,
    required this.member,
    required this.fallbackIndex,
    required this.busy,
    required this.onRemove,
  });

  final GroupSettingsData data;
  final GroupMember member;
  final int fallbackIndex;
  final bool busy;
  final ValueChanged<String> onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final userId = member.userId;
    final isSelf = userId == data.currentUserId;
    final isOwner = member.role == 'owner';
    final profile = data.profiles[userId];
    final name = memberDisplayName(
      userId: userId,
      currentUserId: data.currentUserId,
      profiles: data.profiles,
      l10n: l10n,
    );
    final initials = groupMonogramFor(name, fallback: '?');
    const tones = TeiloIcons.avatarTones;
    final colorIndex = profile?.avatarColor ?? fallbackIndex;
    final tone =
        tones[(colorIndex % tones.length + tones.length) % tones.length];
    final paid = MoneyFormatter.format(
      Money(
        minorUnits: data.paidMinorByMember[userId] ?? 0,
        currency: data.currency,
      ),
      locale: 'en_US',
    );
    final canRemove = canRemoveGroupMember(
      isOwner: data.isOwner,
      left: data.left,
      actorUserId: data.currentUserId,
      memberUserId: userId,
      memberIsActive: true,
      pairwiseZero: BalanceCalculator.pairwiseZeroFor(
        userId,
        data.ledger.pairwiseEdges,
      ),
      hasHistory: data.memberIdsWithHistory.contains(userId),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: TeiloSpacing.listRowHorizontal,
        vertical: TeiloSpacing.listRowVertical,
      ),
      child: Row(
        children: <Widget>[
          TeiloAvatar(initials, tone),
          const SizedBox(width: TeiloSpacing.x6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TeiloTypography.bodyTileTitle,
                      ),
                    ),
                    if (isSelf) ...<Widget>[
                      const SizedBox(width: TeiloSpacing.x3),
                      Container(
                        key: const Key('member-you-tag'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: TeiloSpacing.x3,
                          vertical: TeiloSpacing.x1,
                        ),
                        decoration: BoxDecoration(
                          color: TeiloColors.signalTint12,
                          borderRadius: TeiloBorders.all(TeiloRadii.xs),
                        ),
                        child: Text(
                          l10n.balancesYouTag.toUpperCase(),
                          style: TeiloTypography.labelMonoSmall.copyWith(
                            color: TeiloColors.signal,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: TeiloSpacing.x1),
                Semantics(
                  container: true,
                  label: l10n.membersPaidAria(name, paid, data.currency.code),
                  excludeSemantics: true,
                  child: Text(
                    l10n.balancesPaidMeta(paid).toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TeiloTypography.labelMonoSmall,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: TeiloSpacing.x6),
          Text(
            (isOwner ? l10n.membersRoleOwner : l10n.membersRoleMember)
                .toUpperCase(),
            key: ValueKey<String>('member-role-$userId'),
            maxLines: 1,
            style: TeiloTypography.labelMonoSmall.copyWith(
              color: isOwner ? TeiloColors.acid : TeiloColors.faint,
            ),
          ),
          if (canRemove) ...<Widget>[
            const SizedBox(width: TeiloSpacing.x4),
            TeiloKey(
              l10n.membersRemoveKey,
              key: ValueKey<String>('member-remove-$userId'),
              size: TeiloKeySize.small,
              variant: TeiloKeyVariant.danger,
              semanticLabel: l10n.membersRemoveAria(name),
              enabled: !busy,
              onTap: () => onRemove(name),
            ),
          ],
        ],
      ),
    );
  }
}

class _InviteRow extends StatelessWidget {
  const new({
    super.key,
    required this.link,
    required this.now,
    required this.busy,
    required this.onRevoke,
  });

  final InviteLink link;
  final DateTime now;
  final bool busy;
  final VoidCallback onRevoke;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final meta = inviteExpiryMetaText(l10n, link, now);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: TeiloSpacing.listRowHorizontal,
        vertical: TeiloSpacing.listRowVertical,
      ),
      child: Row(
        children: <Widget>[
          const TeiloCategoryTile('LINK', TeiloTone.acid),
          const SizedBox(width: TeiloSpacing.x6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (link.hasLocalUrl)
                  Text(
                    link.url!,
                    key: ValueKey<String>('invite-url-${link.id}'),
                    softWrap: true,
                    style: TeiloTypography.inviteUrl,
                  )
                else
                  Text(
                    l10n.inviteCreatedOnAnotherDevice,
                    key: ValueKey<String>('invite-other-device-${link.id}'),
                    style: TeiloTypography.inviteUrl,
                  ),
                const SizedBox(height: TeiloSpacing.x1),
                Text(
                  meta.toUpperCase(),
                  key: ValueKey<String>('invite-meta-${link.id}'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TeiloTypography.labelMonoSmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: TeiloSpacing.x6),
          TeiloKey(
            l10n.membersRevokeKey,
            key: ValueKey<String>('invite-revoke-${link.id}'),
            size: TeiloKeySize.small,
            semanticLabel: l10n.membersRevokeAria(meta),
            enabled: !busy,
            onTap: onRevoke,
          ),
        ],
      ),
    );
  }
}
