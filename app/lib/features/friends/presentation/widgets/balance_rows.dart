import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/friends/data/friends_repository.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Per-currency pairwise balance rows on Friend detail (`ui-spec.md` §5.19).
class FriendBalanceRows extends StatelessWidget {
  /// Creates a tile list of [balances], one row per currency.
  const new({super.key, required this.balances});

  /// Per-currency balances in first-encountered currency order.
  final List<FriendCurrencyBalance> balances;

  @override
  Widget build(BuildContext context) {
    return TeiloTile(
      borderRadius: TeiloRadii.xl,
      child: ClipRRect(
        borderRadius: TeiloBorders.all(TeiloRadii.xl),
        child: Column(
          children: <Widget>[
            for (var index = 0; index < balances.length; index++) ...<Widget>[
              if (index > 0)
                Container(
                  height: TeiloSizes.focusRing / TeiloSizes.focusRing,
                  color: TeiloColors.lineHairline,
                ),
              _FriendBalanceRow(
                key: ValueKey<String>(
                  'friend-balance-row-${balances[index].currencyCode}',
                ),
                balance: balances[index],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FriendBalanceRow extends StatelessWidget {
  const new({super.key, required this.balance});

  final FriendCurrencyBalance balance;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final String status;
    final Color amountColor;
    if (balance.owedToYou) {
      status = l10n.friendDetailOwesYou;
      amountColor = TeiloColors.acid;
    } else if (balance.youOwe) {
      status = l10n.friendDetailYouOwe;
      amountColor = TeiloColors.rose;
    } else {
      status = l10n.friendsSettled;
      amountColor = TeiloColors.faint;
    }
    final aria = l10n.friendsBalanceRowAria(
      balance.currencyCode,
      balance.currency.name,
      status,
      balance.formattedSigned,
    );

    return Semantics(
      container: true,
      label: aria,
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: TeiloSpacing.listRowHorizontal,
          vertical: TeiloSpacing.listRowVertical,
        ),
        child: Row(
          children: <Widget>[
            TeiloCategoryTile(balance.currencyCode, TeiloTone.acid),
            const SizedBox(width: TeiloSpacing.x6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    balance.currency.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TeiloTypography.bodyTileTitle,
                  ),
                  const SizedBox(height: TeiloSpacing.x1),
                  Text(
                    status.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TeiloTypography.labelMonoSmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: TeiloSpacing.x6),
            Text(
              balance.formattedSigned,
              maxLines: 1,
              style: TeiloTypography.rowAmount.copyWith(color: amountColor),
            ),
          ],
        ),
      ),
    );
  }
}
