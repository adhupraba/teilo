import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/friends/data/friends_repository.dart';
import 'package:teilo/features/groups/presentation/widgets/icon_colour_picker.dart'
    show groupMonogramFor;
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Resolves the avatar tone for a friend, using neutral dim when unknown.
TeiloTone friendAvatarTone(int? avatarColor) {
  if (avatarColor == null) {
    return TeiloTone.dim;
  }
  const tones = TeiloIcons.avatarTones;
  return tones[(avatarColor % tones.length + tones.length) % tones.length];
}

/// Resolves initials for a friend with the localized monogram fallback.
String friendInitials(String displayName, AppLocalizations l10n) {
  return groupMonogramFor(displayName, fallback: l10n.groupsMonogramFallback);
}

/// One friend row on the Friends tab with per-currency balance chips.
class FriendRow extends StatelessWidget {
  /// Creates a row for [friend] that invokes [onTap] when activated.
  const new({super.key, required this.friend, required this.onTap});

  /// Friend row read model.
  final FriendRowData friend;

  /// Called when the row is tapped.
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tone = friendAvatarTone(friend.avatarColor);
    final initials = friendInitials(friend.displayName, l10n);
    final openBalances = friend.openBalances;
    final String aria;
    if (openBalances.isEmpty) {
      aria = l10n.friendsRowAriaSettled(friend.displayName);
    } else {
      final parts = <String>[
        for (final balance in openBalances)
          if (balance.owedToYou)
            l10n.friendsBalanceOwesYouAria(
              balance.formattedAbsolute,
              balance.currencyCode,
            )
          else
            l10n.friendsBalanceYouOweAria(
              balance.formattedAbsolute,
              balance.currencyCode,
            ),
      ];
      aria = l10n.friendsRowAria(friend.displayName, parts.join('; '));
    }
    final metaLine = friend.sharedGroupNames.join(' · ').toUpperCase();

    final Widget chips;
    if (openBalances.isEmpty) {
      chips = TeiloBalanceChip(l10n.friendsSettled, TeiloTone.code);
    } else {
      chips = Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (var index = 0; index < openBalances.length; index++) ...<Widget>[
            if (index > 0) const SizedBox(height: TeiloSpacing.x2),
            TeiloBalanceChip(
              openBalances[index].formattedSigned,
              openBalances[index].owedToYou ? TeiloTone.acid : TeiloTone.rose,
            ),
          ],
        ],
      );
    }

    return TeiloInteractive(
      onTap: onTap,
      semanticLabel: aria,
      pressedScale: TeiloComponentMetrics.pressedScaleTile,
      borderRadius: TeiloBorders.all(TeiloRadii.xl),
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
                    friend.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TeiloTypography.bodyTileTitle,
                  ),
                  const SizedBox(height: TeiloSpacing.x1),
                  Text(
                    metaLine,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TeiloTypography.labelMonoSmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: TeiloSpacing.x6),
            chips,
          ],
        ),
      ),
    );
  }
}
