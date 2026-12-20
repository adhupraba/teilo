import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/ledger/split_allocator.dart' show maxSplitTotal;
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/money/money.dart';
import 'package:teilo/core/money/money_formatter.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/expenses/domain/expense_draft.dart';
import 'package:teilo/features/expenses/presentation/widgets/expense_party.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Multi-payer amount list with per-member steppers.
class PayerList extends StatelessWidget {
  /// Creates the payer list for [draft].
  const new({
    super.key,
    required this.draft,
    required this.currency,
    required this.memberIds,
    required this.profiles,
    required this.currentUserId,
    required this.onChanged,
  });

  /// Current draft with multi-payer amounts.
  final ExpenseDraft draft;

  /// Group currency metadata.
  final Currency currency;

  /// Active member ids in display order.
  final List<String> memberIds;

  /// Cached profiles.
  final Map<String, Profile> profiles;

  /// Signed-in viewer user id.
  final String currentUserId;

  /// Called with the updated draft after a payer stepper change.
  final ValueChanged<ExpenseDraft> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return TeiloTile(
      key: const Key('payer-list'),
      borderRadius: TeiloRadii.xl,
      child: Column(
        children: <Widget>[
          for (var index = 0; index < memberIds.length; index++) ...<Widget>[
            if (index > 0)
              Container(
                height: TeiloSizes.focusRing / TeiloSizes.focusRing,
                color: TeiloColors.lineHairline,
              ),
            _PayerRow(
              key: ValueKey<String>('payer-row-${memberIds[index]}'),
              userId: memberIds[index],
              amountMinor: draft.payerAmount(memberIds[index]),
              currency: currency,
              profiles: profiles,
              currentUserId: currentUserId,
              fallbackIndex: index,
              l10n: l10n,
              onDec: () {
                final next = math.max(
                  0,
                  draft.payerAmount(memberIds[index]) - expenseStepperMinorStep,
                );
                onChanged(draft.withPayerAmount(memberIds[index], next));
              },
              onInc: () {
                final next = math.min(
                  maxSplitTotal,
                  draft.payerAmount(memberIds[index]) + expenseStepperMinorStep,
                );
                onChanged(draft.withPayerAmount(memberIds[index], next));
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _PayerRow extends StatelessWidget {
  const new({
    super.key,
    required this.userId,
    required this.amountMinor,
    required this.currency,
    required this.profiles,
    required this.currentUserId,
    required this.fallbackIndex,
    required this.l10n,
    required this.onDec,
    required this.onInc,
  });

  final String userId;
  final int amountMinor;
  final Currency currency;
  final Map<String, Profile> profiles;
  final String currentUserId;
  final int fallbackIndex;
  final AppLocalizations l10n;
  final VoidCallback onDec;
  final VoidCallback onInc;

  @override
  Widget build(BuildContext context) {
    final name = expenseMemberName(
      userId: userId,
      currentUserId: currentUserId,
      profiles: profiles,
      l10n: l10n,
    );
    final formatted = MoneyFormatter.format(
      Money(minorUnits: amountMinor, currency: currency),
      locale: 'en_US',
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(
        minHeight: TeiloSizes.expenseListRowMinHeight,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: TeiloSpacing.x6),
        child: Row(
          children: <Widget>[
            ExpenseMemberAvatar(
              userId: userId,
              profiles: profiles,
              currentUserId: currentUserId,
              fallbackIndex: fallbackIndex,
            ),
            const SizedBox(width: TeiloSpacing.x5),
            Expanded(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TeiloTypography.bodyTileTitle,
              ),
            ),
            const SizedBox(width: TeiloSpacing.x4),
            TeiloStepper(
              formatted,
              onDec,
              onInc,
              key: ValueKey<String>('payer-stepper-$userId'),
              canDec: amountMinor > 0,
              canInc: amountMinor < maxSplitTotal,
              decSemanticLabel: l10n.expensePayerDecAria(name),
              incSemanticLabel: l10n.expensePayerIncAria(name),
            ),
          ],
        ),
      ),
    );
  }
}
