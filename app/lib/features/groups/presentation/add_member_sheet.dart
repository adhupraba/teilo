import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/groups/data/groups_repository.dart';
import 'package:teilo/features/groups/presentation/widgets/empty_group_state.dart';
import 'package:teilo/features/groups/presentation/widgets/icon_colour_picker.dart';
import 'package:teilo/features/groups/presentation/widgets/owner_rules.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Full-height Add known member sheet (`ui-spec.md` §5.34).
class AddKnownMemberSheet extends ConsumerStatefulWidget {
  /// Creates the Add known member sheet for [groupId] and [groupName].
  const new({
    super.key,
    required this.groupId,
    required this.groupName,
    this.onCancel,
    this.onAdded,
  });

  /// Target group id.
  final String groupId;

  /// Target group display name.
  final String groupName;

  /// Called when the sheet is cancelled or dismissed.
  final VoidCallback? onCancel;

  /// Called with the added member's display name after the local add.
  final ValueChanged<String>? onAdded;

  @override
  ConsumerState<AddKnownMemberSheet> createState() =>
      _AddKnownMemberSheetState();
}

class _AddKnownMemberSheetState extends ConsumerState<AddKnownMemberSheet> {
  String? _busyUserId;
  String? _notice;

  void _dismiss() {
    if (_busyUserId != null) {
      return;
    }
    if (widget.onCancel != null) {
      widget.onCancel!();
      return;
    }
    Navigator.maybePop(context);
  }

  Future<void> _add(AddMemberCandidate candidate) async {
    if (_busyUserId != null) {
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    final displayName =
        candidate.profile != null && candidate.profile!.displayName.isNotEmpty
        ? candidate.profile!.displayName
        : l10n.groupsUnknownMember;
    setState(() {
      _busyUserId = candidate.userId;
      _notice = null;
    });
    try {
      await ref
          .read(groupsRepositoryProvider)
          .addMember(widget.groupId, candidate.userId);
      if (!mounted) {
        return;
      }
      setState(() {
        _busyUserId = null;
      });
      if (widget.onAdded != null) {
        widget.onAdded!(displayName);
      } else {
        Navigator.maybePop(context, displayName);
      }
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busyUserId = null;
        _notice = failureNoticeMessage(l10n, error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final state = ref.watch(addMemberCandidatesProvider(widget.groupId));
    final candidates = state.value?.candidates ?? const <AddMemberCandidate>[];
    final padding = MediaQuery.paddingOf(context);
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        TeiloSheet(
          key: const Key('add-member-sheet'),
          title: l10n.addMemberTitle(widget.groupName),
          cancelLabel: l10n.cancel,
          onCancel: _dismiss,
          onDismiss: _dismiss,
          dismissSemanticLabel: l10n.dismiss,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const SizedBox(height: TeiloSpacing.x3),
              Text(l10n.addMemberLede, style: TeiloTypography.bodyLede),
              const SizedBox(height: TeiloSpacing.x6),
              if (candidates.isEmpty)
                EmptyGroupState(
                  key: const Key('add-member-empty'),
                  title: l10n.addMemberEmptyTitle,
                  body: l10n.addMemberEmptyBody(widget.groupName),
                )
              else
                TeiloTile(
                  borderRadius: TeiloRadii.xl,
                  child: ClipRRect(
                    borderRadius: TeiloBorders.all(TeiloRadii.xl),
                    child: Column(
                      children: <Widget>[
                        for (
                          var index = 0;
                          index < candidates.length;
                          index++
                        ) ...<Widget>[
                          if (index > 0)
                            Container(
                              height:
                                  TeiloSizes.focusRing / TeiloSizes.focusRing,
                              color: TeiloColors.lineHairline,
                            ),
                          _CandidateRow(
                            candidate: candidates[index],
                            fallbackIndex: index,
                            busy: _busyUserId == candidates[index].userId,
                            onTap: () => unawaited(_add(candidates[index])),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: TeiloSpacing.x6),
              Text(l10n.addMemberNote, style: TeiloTypography.hintText),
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
            }, key: const Key('add-member-error')),
          ),
      ],
    );
  }
}

class _CandidateRow extends StatelessWidget {
  const new({
    required this.candidate,
    required this.fallbackIndex,
    required this.busy,
    required this.onTap,
  });

  final AddMemberCandidate candidate;
  final int fallbackIndex;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final profile = candidate.profile;
    final name = profile != null && profile.displayName.isNotEmpty
        ? profile.displayName
        : l10n.groupsUnknownMember;
    final initials = groupMonogramFor(name, fallback: '?');
    const tones = TeiloIcons.avatarTones;
    final colorIndex = profile?.avatarColor ?? fallbackIndex;
    final tone =
        tones[(colorIndex % tones.length + tones.length) % tones.length];
    final meta = candidate.sharedGroupNames.isEmpty
        ? l10n.addMemberSharesGroupWithYou
        : candidate.sharedGroupNames.join(' · ');
    return TeiloInteractive(
      key: Key('add-member-candidate-${candidate.userId}'),
      onTap: busy ? null : onTap,
      enabled: !busy,
      semanticLabel: l10n.addMemberCandidateAria(name),
      borderRadius: TeiloBorders.all(TeiloRadii.xl),
      pressedScale: TeiloComponentMetrics.pressedScaleTile,
      minHeight: TeiloSizes.minTouchTarget,
      child: Padding(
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
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TeiloTypography.bodyTileTitle,
                  ),
                  const SizedBox(height: TeiloSpacing.x1),
                  Text(
                    meta.toUpperCase(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TeiloTypography.labelMonoSmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: TeiloSpacing.x6),
            ExcludeSemantics(
              child: IgnorePointer(
                child: TeiloKey(
                  l10n.membersAddKey,
                  size: TeiloKeySize.small,
                  onTap: _noop,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

void _noop() {}

/// Shows [AddKnownMemberSheet] in a full-screen modal and returns the added
/// member's display name, or `null` when dismissed.
Future<String?> showAddKnownMemberSheet(
  BuildContext context, {
  required String groupId,
  required String groupName,
}) {
  return showGeneralDialog<String>(
    context: context,
    barrierColor: TeiloColors.graphite.withValues(alpha: TeiloAlphas.none),
    transitionDuration: TeiloMotion.resolve(context).standard,
    pageBuilder: (dialogContext, animation, secondaryAnimation) {
      return Material(
        type: MaterialType.transparency,
        child: AddKnownMemberSheet(
          groupId: groupId,
          groupName: groupName,
          onCancel: () => Navigator.of(dialogContext).pop(),
          onAdded: (name) => Navigator.of(dialogContext).pop(name),
        ),
      );
    },
  );
}
