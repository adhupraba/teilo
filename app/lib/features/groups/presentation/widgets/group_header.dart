import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/groups/data/group_detail_repository.dart';
import 'package:teilo/features/groups/presentation/widgets/icon_colour_picker.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Group header with tile, name, avatar stack and member count.
class GroupHeader extends StatelessWidget {
  /// Creates a group header from [data].
  const new({super.key, required this.data});

  /// Group detail read model.
  final GroupDetailData data;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final group = data.group;
    final tone = groupToneForColor(group.color);
    final glyph = groupIconFor(group.icon);
    final monogram = groupMonogramFor(
      group.name,
      fallback: l10n.groupsMonogramFallback,
    );
    final memberLabel = data.memberCount == 1
        ? l10n.groupMemberJustYou
        : l10n.groupsMemberCount(data.memberCount);

    return Row(
      children: <Widget>[
        TeiloGroupTile(
          size: TeiloSizes.groupTileLarge,
          tone: tone,
          icon: glyph,
          code: monogram,
        ),
        const SizedBox(width: TeiloSpacing.x7),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                group.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TeiloTypography.groupTitle,
              ),
              const SizedBox(height: TeiloSpacing.x4),
              Row(
                children: <Widget>[
                  _AvatarStack(data: data),
                  const SizedBox(width: TeiloSpacing.x5),
                  Expanded(
                    child: Text(
                      memberLabel.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TeiloTypography.labelMono,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AvatarStack extends StatelessWidget {
  const new({required this.data});

  final GroupDetailData data;

  static const int _maxAvatars = 5;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final shown = data.members.take(_maxAvatars).toList();
    if (shown.isEmpty) {
      return const SizedBox.shrink();
    }
    const outer = TeiloSizes.avatarSmall + TeiloSizes.avatarRing * 2;
    const step = outer - TeiloSizes.avatarStackOverlap;
    final width = step * (shown.length - 1) + outer;
    return SizedBox(
      width: width,
      height: outer,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          for (var index = 0; index < shown.length; index++)
            Positioned(
              left: index * step,
              top: 0,
              child: Builder(
                builder: (context) {
                  final member = shown[index];
                  final profile = data.profiles[member.userId];
                  final name = profile?.displayName.isNotEmpty == true
                      ? profile!.displayName
                      : member.userId == data.ownMembership?.userId
                      ? l10n.groupsYouName
                      : l10n.groupsUnknownMember;
                  final initial = groupMonogramFor(name, fallback: '?');
                  final colorIndex = profile?.avatarColor ?? index;
                  const tones = TeiloIcons.avatarTones;
                  final tone =
                      tones[(colorIndex % tones.length + tones.length) %
                          tones.length];
                  return Container(
                    padding: const EdgeInsets.all(TeiloSizes.avatarRing),
                    decoration: BoxDecoration(
                      color: TeiloColors.panel,
                      borderRadius: TeiloBorders.all(
                        TeiloRadii.avatarSmall + TeiloSizes.avatarRing,
                      ),
                    ),
                    child: TeiloAvatar(
                      initial,
                      tone,
                      size: TeiloSizes.avatarSmall,
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
