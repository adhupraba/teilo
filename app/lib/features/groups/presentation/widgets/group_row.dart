import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/motion/flash.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/groups/data/groups_repository.dart';
import 'package:teilo/features/groups/presentation/widgets/icon_colour_picker.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Groups home list row with tile, latest activity, meta and balance.
class GroupRow extends StatelessWidget {
  /// Creates a row for [group] that invokes [onTap] when activated.
  const new({
    super.key,
    required this.group,
    required this.onTap,
    this.highlight = false,
    this.decoratePending = true,
  });

  /// Row read model.
  final GroupRowData group;

  /// Called when the row is tapped.
  final VoidCallback onTap;

  /// Whether the row should play the new/updated flash on mount.
  final bool highlight;

  /// Whether pending outbox markers and flash are shown (false on Friend
  /// detail where pending is not part of the state matrix).
  final bool decoratePending;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tone = groupToneForColor(group.color);
    final glyph = groupIconFor(group.icon);
    final monogram = groupMonogramFor(
      group.name,
      fallback: l10n.groupsMonogramFallback,
    );
    final isOwed = group.netMinor > 0;
    final owes = group.netMinor < 0;
    final Color amountColor;
    if (isOwed) {
      amountColor = TeiloColors.acid;
    } else if (owes) {
      amountColor = TeiloColors.rose;
    } else {
      amountColor = TeiloColors.faint;
    }
    final String amountText;
    final String subLabel;
    final String aria;
    if (isOwed) {
      amountText = group.balanceFormatted;
      subLabel = l10n.groupsOwedToYou;
      aria = l10n.groupsRowAriaOwed(group.name, group.balanceFormatted);
    } else if (owes) {
      amountText = group.balanceFormatted;
      subLabel = l10n.groupsYouOwe;
      aria = l10n.groupsRowAriaOwe(group.name, group.balanceFormatted);
    } else {
      amountText = group.hasRows
          ? l10n.groupsSettledText
          : l10n.groupsEmptyAmount;
      subLabel = group.hasRows ? l10n.groupsAllSquare : l10n.groupsEmpty;
      aria = l10n.groupsRowAriaSquare(group.name);
    }

    final showPending = decoratePending && group.pending;
    final latestLine = showPending
        ? Row(
            children: <Widget>[
              Container(
                width: TeiloComponentMetrics.dotSize,
                height: TeiloComponentMetrics.dotSize,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: TeiloColors.signal,
                ),
              ),
              const SizedBox(width: TeiloSpacing.x3),
              Text(
                l10n.syncingPrefix,
                style: TeiloTypography.rowSubtitle.copyWith(
                  color: TeiloColors.signal,
                ),
              ),
              Expanded(
                child: Text(
                  group.latestActivityLine,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TeiloTypography.rowSubtitle,
                ),
              ),
            ],
          )
        : Text(
            group.latestActivityLine,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TeiloTypography.rowSubtitle,
          );

    final row = TeiloInteractive(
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
            Opacity(
              opacity: group.settled
                  ? TeiloAlphas.settledTile
                  : TeiloAlphas.full,
              child: TeiloGroupTile(tone: tone, icon: glyph, code: monogram),
            ),
            const SizedBox(width: TeiloSpacing.x6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    group.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TeiloTypography.bodyGroupName,
                  ),
                  const SizedBox(height: TeiloSpacing.x1),
                  latestLine,
                  const SizedBox(height: TeiloSpacing.x1),
                  Text(
                    group.metaLine.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TeiloTypography.labelMonoSmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: TeiloSpacing.x6),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  amountText,
                  maxLines: 1,
                  style: TeiloTypography.rowAmount.copyWith(color: amountColor),
                ),
                const SizedBox(height: TeiloSpacing.x1),
                Text(
                  subLabel.toUpperCase(),
                  maxLines: 1,
                  style: TeiloTypography.labelMonoSmall.copyWith(
                    color: amountColor,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    if (!decoratePending) {
      return row;
    }
    return FlashOnChange(
      trigger: '${group.updatedAt.microsecondsSinceEpoch}:${group.pending}',
      highlight: highlight || group.pending,
      borderRadius: TeiloBorders.all(TeiloRadii.xl),
      child: row,
    );
  }
}
