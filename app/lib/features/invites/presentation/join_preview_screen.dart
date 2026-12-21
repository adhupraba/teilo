import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/routes.dart';
import 'package:teilo/core/api/models/models.dart'
    show InvitePreview, PublicProfile;
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/sync/notice_controller.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/motion/stagger.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/auth/presentation/widgets/auth_scaffold.dart';
import 'package:teilo/features/groups/presentation/widgets/icon_colour_picker.dart';
import 'package:teilo/features/invites/data/invite_flow_repository.dart';
import 'package:teilo/features/invites/presentation/invite_expired_screen.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Resolves the signed-in account email for the Join preview info tile.
///
/// Prefers the active session/user and falls back to the cached profile row;
/// returns an empty string when no email is available.
final FutureProvider<String> inviteSignedInEmailProvider =
    FutureProvider.autoDispose<String>((ref) async {
      ref
        ..watch(authControllerProvider)
        ..watch(bootControllerProvider);
      final controller = ref.read(authControllerProvider.notifier);
      final auth = ref.read(authControllerProvider);
      final boot = ref.read(bootControllerProvider);
      final candidates = <String?>[
        controller.currentUser()?.email,
        controller.session()?.email,
        if (boot is BootReadyAuthenticated) boot.user.email,
      ];
      for (final candidate in candidates) {
        final email = candidate?.trim() ?? '';
        if (email.isNotEmpty) {
          return email;
        }
      }
      final userId = switch (auth) {
        AuthSignedIn(:final userId) => userId,
        _ => boot is BootReadyAuthenticated ? boot.user.userId : null,
      };
      if (userId == null || userId.isEmpty) {
        return '';
      }
      try {
        final profile = await ref.read(profilesDaoProvider).getProfile(userId);
        return profile?.email.trim() ?? '';
      } on Object {
        return '';
      }
    });

enum _JoinPhase { loading, content, networkError, expired, invalid }

/// Join group preview screen (`ui-spec.md` §5.28).
class JoinPreviewScreen extends ConsumerStatefulWidget {
  /// Creates the join preview screen for [token].
  const new({super.key, required this.token});

  /// Invite token from the route path; never displayed or logged.
  final String token;

  @override
  ConsumerState<JoinPreviewScreen> createState() => _JoinPreviewScreenState();
}

class _JoinPreviewScreenState extends ConsumerState<JoinPreviewScreen> {
  static const int _maxAvatars = 5;

  _JoinPhase _phase = _JoinPhase.loading;
  InvitePreview? _preview;
  String? _joinError;
  bool _joining = false;
  int _loadGeneration = 0;
  int _joinGeneration = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(_loadPreview());
      }
    });
  }

  @override
  void didUpdateWidget(covariant JoinPreviewScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.token != widget.token) {
      unawaited(_loadPreview());
    }
  }

  bool _isCurrentLoad(int generation, String token) {
    return mounted && generation == _loadGeneration && token == widget.token;
  }

  bool _isCurrentJoin(int generation, String token) {
    return mounted && generation == _joinGeneration && token == widget.token;
  }

  Future<void> _loadPreview() async {
    if (!mounted) {
      return;
    }
    final generation = ++_loadGeneration;
    _joinGeneration++;
    final token = widget.token;
    setState(() {
      _phase = _JoinPhase.loading;
      _preview = null;
      _joinError = null;
      _joining = false;
    });
    try {
      final preview = await ref
          .read(inviteFlowRepositoryProvider)
          .preview(token);
      if (!_isCurrentLoad(generation, token)) {
        return;
      }
      setState(() {
        _phase = _JoinPhase.content;
        _preview = preview;
      });
    } on InviteExpiredException {
      if (!_isCurrentLoad(generation, token)) {
        return;
      }
      setState(() {
        _phase = _JoinPhase.expired;
        _preview = null;
        _joinError = null;
      });
    } on InviteInvalidException {
      if (!_isCurrentLoad(generation, token)) {
        return;
      }
      setState(() {
        _phase = _JoinPhase.invalid;
        _preview = null;
        _joinError = null;
      });
    } on Object {
      if (!_isCurrentLoad(generation, token)) {
        return;
      }
      setState(() {
        _phase = _JoinPhase.networkError;
        _preview = null;
        _joinError = null;
      });
    }
  }

  Future<void> _join() async {
    final preview = _preview;
    if (_joining || preview == null || _phase != _JoinPhase.content) {
      return;
    }
    final token = widget.token;
    final generation = ++_joinGeneration;
    setState(() {
      _joining = true;
      _joinError = null;
    });
    try {
      final accepted = await ref
          .read(inviteFlowRepositoryProvider)
          .accept(token);
      if (!mounted || !_isCurrentJoin(generation, token)) {
        return;
      }
      final db = ref.read(appDatabaseProvider);
      final existing = await db.groupsDao.getGroup(accepted.groupId);
      if (!mounted || !_isCurrentJoin(generation, token)) {
        return;
      }
      if (existing == null) {
        try {
          await ref
              .read(groupSnapshotRefresherProvider)
              .refresh(accepted.groupId);
        } on Object {
          // The Group detail route retries the unknown-group snapshot itself.
        }
      }
      if (!mounted || !_isCurrentJoin(generation, token)) {
        return;
      }
      final router = GoRouter.maybeOf(context);
      if (router != null) {
        router.go(TeiloRoutes.group(accepted.groupId));
        return;
      }
      setState(() {
        _joining = false;
      });
    } on InviteExpiredException {
      if (!mounted || !_isCurrentJoin(generation, token)) {
        return;
      }
      setState(() {
        _joining = false;
        _phase = _JoinPhase.expired;
        _preview = null;
        _joinError = null;
      });
    } on InviteInvalidException {
      if (!mounted || !_isCurrentJoin(generation, token)) {
        return;
      }
      setState(() {
        _joining = false;
        _phase = _JoinPhase.invalid;
        _preview = null;
        _joinError = null;
      });
    } on InviteMemberLimitException {
      if (!mounted || !_isCurrentJoin(generation, token)) {
        return;
      }
      setState(() {
        _joining = false;
      });
      ref
          .read(noticeControllerProvider.notifier)
          .enqueue(
            NoticeEvent.conflict(
              entityType: 'group_member',
              groupId: preview.groupId,
              problemCode: 'member_limit_reached',
            ),
          );
    } on Object {
      if (!mounted || !_isCurrentJoin(generation, token)) {
        return;
      }
      setState(() {
        _joining = false;
        _joinError = AppLocalizations.of(context)!.joinJoinError;
      });
    }
  }

  void _goGroups() {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.go(TeiloRoutes.groups);
      return;
    }
    Navigator.maybePop(context);
  }

  List<PublicProfile> _stackProfiles(InvitePreview preview) {
    final seen = <String>{};
    final profiles = <PublicProfile>[];
    for (final profile in <PublicProfile>[
      preview.inviter,
      ...preview.members,
    ]) {
      if (seen.add(profile.id) && profiles.length < _maxAvatars) {
        profiles.add(profile);
      }
    }
    return profiles;
  }

  TeiloTone _groupTone(String groupId, String groupName) {
    var seed = 0;
    for (final unit in '$groupId|$groupName'.codeUnits) {
      seed = (seed + unit) & 0x7fffffff;
    }
    return groupPaletteTones[seed % groupPaletteTones.length];
  }

  String? _currentUserId() {
    final auth = ref.read(authControllerProvider);
    if (auth is AuthSignedIn) {
      return auth.userId;
    }
    final boot = ref.read(bootControllerProvider);
    if (boot is BootReadyAuthenticated) {
      return boot.user.userId;
    }
    try {
      return ref.read(syncUserIdProvider);
    } on Object {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_phase == _JoinPhase.expired) {
      return const InviteExpiredScreen();
    }
    if (_phase == _JoinPhase.invalid) {
      return InviteExpiredScreen(
        kind: InviteErrorKind.invalid,
        onRetry: () => unawaited(_loadPreview()),
      );
    }

    final l10n = AppLocalizations.of(context)!;
    final preview = _preview;
    final email = ref.watch(inviteSignedInEmailProvider).value ?? '';

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && !_joining) {
          _goGroups();
        }
      },
      child: AuthScaffold(
        key: const Key('join-preview-screen'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            StaggeredEntrance(0, _JoinBrandRow(l10n: l10n)),
            if (_phase == _JoinPhase.loading) ...<Widget>[
              const SizedBox(height: TeiloSpacing.x6),
              _JoinLoading(l10n: l10n),
            ] else if (_phase == _JoinPhase.networkError) ...<Widget>[
              const SizedBox(height: TeiloSpacing.x8),
              AuthErrorCard(
                l10n.joinNetworkError,
                key: const Key('join-network-error'),
                action: TeiloCta(
                  l10n.retry,
                  key: const Key('join-retry'),
                  onTap: () => unawaited(_loadPreview()),
                ),
              ),
              const SizedBox(height: TeiloSpacing.x4),
              TeiloKey(
                l10n.joinNotNow,
                key: const Key('join-not-now'),
                size: TeiloKeySize.tall,
                fullWidth: true,
                onTap: _goGroups,
              ),
            ] else if (preview != null) ...<Widget>[
              const SizedBox(height: TeiloSpacing.x6),
              StaggeredEntrance(
                1,
                _JoinHeader(
                  preview: preview,
                  l10n: l10n,
                  tone: _groupTone(preview.groupId, preview.groupName),
                ),
              ),
              const SizedBox(height: TeiloSpacing.x8),
              StaggeredEntrance(
                2,
                _JoinInfoTile(
                  preview: preview,
                  l10n: l10n,
                  email: email,
                  profiles: _stackProfiles(preview),
                  alreadyMember: _isAlreadyMember(preview),
                ),
              ),
              const SizedBox(height: TeiloSpacing.x10),
              StaggeredEntrance(
                3,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (_joinError != null) ...<Widget>[
                      AuthErrorCard(
                        _joinError!,
                        key: const Key('join-error-card'),
                      ),
                      const SizedBox(height: TeiloSpacing.x4),
                    ],
                    TeiloCta(
                      l10n.joinCta(preview.groupName),
                      key: const Key('join-cta'),
                      state: _joining ? TeiloCtaState.busy : TeiloCtaState.idle,
                      onBusyLabel: l10n.joinJoining,
                      onTap: () => unawaited(_join()),
                    ),
                    const SizedBox(height: TeiloSpacing.x4),
                    TeiloKey(
                      l10n.joinNotNow,
                      key: const Key('join-not-now'),
                      size: TeiloKeySize.tall,
                      fullWidth: true,
                      enabled: !_joining,
                      onTap: _goGroups,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: TeiloSpacing.x6),
              StaggeredEntrance(
                4,
                AuthNote(l10n.joinNote(preview.currency), centered: true),
              ),
            ],
          ],
        ),
      ),
    );
  }

  bool _isAlreadyMember(InvitePreview preview) {
    final userId = _currentUserId();
    if (userId == null || userId.isEmpty) {
      return false;
    }
    return preview.inviter.id == userId ||
        preview.members.any((member) => member.id == userId);
  }
}

class _JoinBrandRow extends StatelessWidget {
  const new({required this.l10n});

  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        Container(
          width: TeiloSizes.authBrandMark,
          height: TeiloSizes.authBrandMark,
          decoration: BoxDecoration(
            color: TeiloColors.signal,
            borderRadius: TeiloBorders.all(TeiloRadii.sm),
          ),
          alignment: Alignment.center,
          child: Text(
            l10n.brandMarkLetter,
            style: TeiloTypography.groupTileMonogram.copyWith(
              color: TeiloColors.ink,
            ),
          ),
        ),
        const SizedBox(width: TeiloSpacing.x5),
        Flexible(
          child: Text(
            l10n.joinInvitedTitle.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TeiloTypography.labelMono,
          ),
        ),
      ],
    );
  }
}

class _JoinLoading extends StatelessWidget {
  const new({required this.l10n});

  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const Key('join-preview-loading'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const Center(
          child: TeiloSkeleton(
            width: TeiloSizes.groupTileXl,
            height: TeiloSizes.groupTileXl,
            borderRadius: TeiloRadii.groupTileXl,
          ),
        ),
        const SizedBox(height: TeiloSpacing.x5),
        const TeiloSkeleton(height: TeiloSizes.avatar),
        const SizedBox(height: TeiloSpacing.x4),
        const TeiloSkeleton(height: TeiloSizes.iconRow),
        const SizedBox(height: TeiloSpacing.x8),
        const TeiloSkeleton(height: TeiloSizes.authIconTile),
        const SizedBox(height: TeiloSpacing.x5),
        Text(
          l10n.joinLoading.toUpperCase(),
          textAlign: TextAlign.center,
          style: TeiloTypography.labelMono,
        ),
      ],
    );
  }
}

class _JoinHeader extends StatelessWidget {
  const new({required this.preview, required this.l10n, required this.tone});

  final InvitePreview preview;
  final AppLocalizations l10n;
  final TeiloTone tone;

  @override
  Widget build(BuildContext context) {
    final inviterName = preview.inviter.displayName.trim();
    final label = inviterName.isEmpty ? l10n.groupsUnknownMember : inviterName;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Center(
          child: TeiloGroupTile(
            key: const Key('join-group-tile'),
            code: groupMonogramFor(preview.groupName, fallback: '?'),
            tone: tone,
            size: TeiloSizes.groupTileXl,
          ),
        ),
        const SizedBox(height: TeiloSpacing.x5),
        Semantics(
          header: true,
          child: Text(
            preview.groupName,
            key: const Key('join-group-name'),
            textAlign: TextAlign.center,
            style: TeiloTypography.title,
          ),
        ),
        const SizedBox(height: TeiloSpacing.x2),
        Text(
          l10n.joinLede(label),
          key: const Key('join-lede'),
          textAlign: TextAlign.center,
          style: TeiloTypography.bodyLede,
        ),
      ],
    );
  }
}

class _JoinInfoTile extends StatelessWidget {
  const new({
    required this.preview,
    required this.l10n,
    required this.email,
    required this.profiles,
    required this.alreadyMember,
  });

  final InvitePreview preview;
  final AppLocalizations l10n;
  final String email;
  final List<PublicProfile> profiles;
  final bool alreadyMember;

  @override
  Widget build(BuildContext context) {
    final afterJoin = preview.memberCount + (alreadyMember ? 0 : 1);
    final displayEmail = email.trim().isEmpty
        ? l10n.joinSignedInFallback
        : email.trim();
    return TeiloTile(
      key: const Key('join-info-tile'),
      padding: const EdgeInsets.all(TeiloSpacing.x8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _JoinInfoRow(
            label: l10n.joinMembersLabel,
            child: Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: TeiloSpacing.x2,
              runSpacing: TeiloSpacing.x2,
              children: <Widget>[
                if (profiles.isNotEmpty) _MemberAvatarStack(profiles: profiles),
                Text(
                  l10n.joinMembersAfterJoin(afterJoin).toUpperCase(),
                  textAlign: TextAlign.end,
                  style: TeiloTypography.labelMono,
                ),
              ],
            ),
          ),
          const SizedBox(height: TeiloSpacing.x7),
          _JoinInfoRow(
            label: l10n.joinCurrencyLabel,
            child: Text(
              l10n.joinCurrencyValue(preview.currency).toUpperCase(),
              key: const Key('join-currency'),
              textAlign: TextAlign.end,
              style: TeiloTypography.labelMono.copyWith(
                color: TeiloColors.paper,
              ),
            ),
          ),
          const SizedBox(height: TeiloSpacing.x6),
          _JoinInfoRow(
            label: l10n.joinSignedInAs,
            child: Text(
              displayEmail.toUpperCase(),
              key: const Key('join-signed-in-email'),
              textAlign: TextAlign.end,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TeiloTypography.labelMono.copyWith(
                color: TeiloColors.paper,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _JoinInfoRow extends StatelessWidget {
  const new({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Text(label.toUpperCase(), style: TeiloTypography.labelMono),
        const SizedBox(width: TeiloSpacing.x4),
        Expanded(
          child: Align(alignment: Alignment.centerRight, child: child),
        ),
      ],
    );
  }
}

class _MemberAvatarStack extends StatelessWidget {
  const new({required this.profiles});

  final List<PublicProfile> profiles;

  @override
  Widget build(BuildContext context) {
    const outer = TeiloSizes.avatarSmall + TeiloSizes.avatarRing * 2;
    const step = outer - TeiloSizes.avatarStackOverlap;
    final width = step * (profiles.length - 1) + outer;
    const tones = TeiloIcons.avatarTones;
    return SizedBox(
      key: const Key('join-avatar-stack'),
      width: width,
      height: outer,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          for (var index = 0; index < profiles.length; index++)
            Positioned(
              left: index * step,
              top: 0,
              child: Container(
                key: ValueKey<String>('join-avatar-${profiles[index].id}'),
                padding: const EdgeInsets.all(TeiloSizes.avatarRing),
                decoration: BoxDecoration(
                  color: TeiloColors.panel,
                  borderRadius: TeiloBorders.all(
                    TeiloRadii.avatarSmall + TeiloSizes.avatarRing,
                  ),
                ),
                child: TeiloAvatar(
                  groupMonogramFor(profiles[index].displayName, fallback: '?'),
                  tones[(profiles[index].avatarColor % tones.length +
                          tones.length) %
                      tones.length],
                  size: TeiloSizes.avatarSmall,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
