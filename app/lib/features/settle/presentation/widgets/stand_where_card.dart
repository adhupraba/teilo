import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/money/money.dart';
import 'package:teilo/core/money/money_formatter.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/settle/presentation/widgets/settlement_row.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// One payment line shown inside a Who stands where card.
@immutable
class StandWhereLine {
  /// Creates a line for [label] and [amountMinor].
  const new({
    required this.label,
    required this.amountMinor,
    required this.fromUserId,
    required this.toUserId,
  });

  /// Pre-localized line label (`from bob` / `to you`).
  final String label;

  /// Positive amount in group minor units.
  final int amountMinor;

  /// Sender user id for avatar/name context.
  final String fromUserId;

  /// Recipient user id.
  final String toUserId;
}

/// Who stands where member card on Settle up.
class StandWhereCard extends StatelessWidget {
  /// Creates a stand card for [userId].
  const new({
    super.key,
    required this.userId,
    required this.head,
    required this.netMinor,
    required this.currency,
    required this.profiles,
    required this.currentUserId,
    required this.lines,
  });

  /// Member user id.
  final String userId;

  /// Localized direction head (`You get back`, `Bob pays`, …).
  final String head;

  /// Signed net for the member in group minor units.
  final int netMinor;

  /// Group currency metadata.
  final Currency currency;

  /// Cached profiles for avatar tone.
  final Map<String, Profile> profiles;

  /// Signed-in viewer user id.
  final String currentUserId;

  /// Payment lines for this member's side of the plan.
  final List<StandWhereLine> lines;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final amount = MoneyFormatter.formatSigned(
      Money(minorUnits: netMinor, currency: currency),
      locale: 'en_US',
    );
    final color = netMinor > 0 ? TeiloColors.acid : TeiloColors.rose;
    return Semantics(
      container: true,
      label: l10n.settleStandAria(head, amount),
      child: TeiloTile(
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
                SettlementPartyAvatar(
                  userId: userId,
                  profiles: profiles,
                  currentUserId: currentUserId,
                ),
                const SizedBox(width: TeiloSpacing.x6),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        head.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TeiloTypography.labelMono,
                      ),
                      const SizedBox(height: TeiloSpacing.x1),
                      Text(
                        amount,
                        maxLines: 1,
                        style: TeiloTypography.bigNumber.copyWith(color: color),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            for (final line in lines) ...<Widget>[
              const SizedBox(height: TeiloSpacing.x3),
              Row(
                children: <Widget>[
                  Container(
                    width: TeiloComponentMetrics.dotSize,
                    height: TeiloComponentMetrics.dotSize,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: TeiloColors.lineStrong,
                        width: TeiloComponentMetrics.checkboxBorderWidth,
                      ),
                    ),
                  ),
                  const SizedBox(width: TeiloSpacing.x3),
                  Expanded(
                    child: Text(line.label, style: TeiloTypography.bodySmall),
                  ),
                  Text(
                    MoneyFormatter.format(
                      Money(
                        minorUnits: line.amountMinor.abs(),
                        currency: currency,
                      ),
                      locale: 'en_US',
                    ),
                    style: TeiloTypography.rowAmount,
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
