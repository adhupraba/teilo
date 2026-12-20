import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/money/money.dart';
import 'package:teilo/core/money/money_formatter.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/expenses/data/expenses_repository.dart'
    show GroupExpenseRowData;
import 'package:teilo/features/expenses/presentation/widgets/expense_party.dart';
import 'package:teilo/features/expenses/presentation/widgets/split_preview_bar.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Split breakdown card on Expense detail (§5.14).
///
/// Shows the split mode header, participant count, tone split bar, each
/// participant's allocation with paid/weight extras, and a dashed total row.
class SplitBreakdown extends StatelessWidget {
  /// Creates the split breakdown card for [row].
  const new({
    super.key,
    required this.row,
    required this.currency,
    required this.profiles,
    required this.currentUserId,
    required this.memberIds,
  });

  /// Expense row read model with payers, splits and raw split inputs.
  final GroupExpenseRowData row;

  /// Group currency metadata.
  final Currency currency;

  /// Cached profiles used for names and avatar tones.
  final Map<String, Profile> profiles;

  /// Signed-in viewer user id.
  final String currentUserId;

  /// Active member ids in display order.
  final List<String> memberIds;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final mode = _splitModeOf(row.expense.splitMode);
    final participantIds = _participantIds();
    final total = MoneyFormatter.format(
      Money(minorUnits: row.expense.amountMinor, currency: currency),
      locale: 'en_US',
    );
    return TeiloTile(
      key: const Key('expense-detail-split'),
      borderRadius: TeiloRadii.xl,
      padding: const EdgeInsets.fromLTRB(
        TeiloSpacing.x8,
        TeiloSpacing.x7,
        TeiloSpacing.x8,
        TeiloSpacing.x4,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  _modeTitle(l10n, mode).toUpperCase(),
                  key: const Key('split-title'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TeiloTypography.labelMono.copyWith(
                    color: TeiloColors.paper,
                  ),
                ),
              ),
              const SizedBox(width: TeiloSpacing.x4),
              Text(
                l10n
                    .expenseSplitParticipants(participantIds.length)
                    .toUpperCase(),
                key: const Key('split-count'),
                maxLines: 1,
                style: TeiloTypography.labelMonoSmall.copyWith(
                  color: TeiloColors.faint,
                ),
              ),
            ],
          ),
          const SizedBox(height: TeiloSpacing.x5),
          Padding(
            padding: const EdgeInsets.only(bottom: TeiloSpacing.x3),
            child: SplitPreviewBar(
              key: const Key('expense-detail-split-bar'),
              memberIds: participantIds,
              allocations: row.splits,
              currency: currency,
              profiles: profiles,
              currentUserId: currentUserId,
            ),
          ),
          for (
            var index = 0;
            index < participantIds.length;
            index++
          ) ...<Widget>[
            const _HairlineDivider(),
            _ParticipantRow(
              key: ValueKey<String>(
                'split-participant-${participantIds[index]}',
              ),
              userId: participantIds[index],
              row: row,
              mode: mode,
              currency: currency,
              profiles: profiles,
              currentUserId: currentUserId,
              fallbackIndex: index,
              l10n: l10n,
            ),
          ],
          const _DashedDivider(),
          Padding(
            key: const Key('expense-detail-total'),
            padding: const EdgeInsets.symmetric(vertical: TeiloSpacing.x5),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    l10n.expenseDetailTotal.toUpperCase(),
                    style: TeiloTypography.labelMono.copyWith(
                      color: TeiloColors.paper,
                    ),
                  ),
                ),
                Semantics(
                  label: total,
                  excludeSemantics: true,
                  child: Text(
                    total,
                    key: const Key('split-total-amount'),
                    maxLines: 1,
                    style: TeiloTypography.rowAmount.copyWith(
                      color: TeiloColors.signal,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<String> _participantIds() {
    final ids = <String>[];
    for (final id in memberIds) {
      if (row.splits.containsKey(id)) {
        ids.add(id);
      }
    }
    final remaining = row.splits.keys.where((id) => !ids.contains(id)).toList()
      ..sort();
    ids.addAll(remaining);
    if (ids.isEmpty) {
      ids.addAll(row.payerIds);
    }
    return ids;
  }
}

enum _SplitDisplayMode { equal, percent, shares, exact }

_SplitDisplayMode _splitModeOf(String raw) {
  return switch (raw.trim().toLowerCase()) {
    'percent' => _SplitDisplayMode.percent,
    'shares' => _SplitDisplayMode.shares,
    'exact' => _SplitDisplayMode.exact,
    _ => _SplitDisplayMode.equal,
  };
}

String _modeTitle(AppLocalizations l10n, _SplitDisplayMode mode) {
  return switch (mode) {
    _SplitDisplayMode.equal => l10n.expenseSplitTitleEqual,
    _SplitDisplayMode.percent => l10n.expenseSplitTitlePercent,
    _SplitDisplayMode.shares => l10n.expenseSplitTitleShares,
    _SplitDisplayMode.exact => l10n.expenseSplitTitleExact,
  };
}

class _ParticipantRow extends StatelessWidget {
  const new({
    super.key,
    required this.userId,
    required this.row,
    required this.mode,
    required this.currency,
    required this.profiles,
    required this.currentUserId,
    required this.fallbackIndex,
    required this.l10n,
  });

  final String userId;
  final GroupExpenseRowData row;
  final _SplitDisplayMode mode;
  final Currency currency;
  final Map<String, Profile> profiles;
  final String currentUserId;
  final int fallbackIndex;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final name = expenseMemberName(
      userId: userId,
      currentUserId: currentUserId,
      profiles: profiles,
      l10n: l10n,
    );
    final amountMinor = row.splits[userId] ?? 0;
    final amount = MoneyFormatter.format(
      Money(minorUnits: amountMinor, currency: currency),
      locale: 'en_US',
    );
    final extras = <String>[];
    final paidMinor = row.payers[userId] ?? 0;
    if (paidMinor > 0) {
      final paid = MoneyFormatter.format(
        Money(minorUnits: paidMinor, currency: currency),
        locale: 'en_US',
      );
      extras.add(l10n.expenseSplitPaidExtra(paid));
    }
    switch (mode) {
      case _SplitDisplayMode.percent:
        final bps = row.splitInputValues[userId] ?? 0;
        extras.add(
          l10n.expenseSplitPercentExtra((bps / 100).toStringAsFixed(2)),
        );
      case _SplitDisplayMode.shares:
        final shares = row.splitInputValues[userId] ?? 1;
        extras.add(l10n.expenseSplitSharesExtra(shares));
      case _SplitDisplayMode.equal:
        extras.add(l10n.expenseSplitEqualExtra);
      case _SplitDisplayMode.exact:
        break;
    }
    final extraText = extras.join(' ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: TeiloSpacing.x5),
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
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: TeiloSpacing.x2,
              runSpacing: TeiloSpacing.x1,
              children: <Widget>[
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TeiloTypography.bodyTileTitle,
                ),
                if (extraText.isNotEmpty)
                  Text(
                    extraText.toUpperCase(),
                    key: ValueKey<String>('split-participant-extra-$userId'),
                    style: TeiloTypography.labelMonoSmall,
                  ),
              ],
            ),
          ),
          const SizedBox(width: TeiloSpacing.x4),
          Semantics(
            label: amount,
            excludeSemantics: true,
            child: Text(
              amount,
              key: ValueKey<String>('split-participant-amount-$userId'),
              maxLines: 1,
              style: TeiloTypography.rowAmount,
            ),
          ),
        ],
      ),
    );
  }
}

class _HairlineDivider extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: TeiloSizes.focusRing / TeiloSizes.focusRing,
      color: TeiloColors.lineHairline,
    );
  }
}

class _DashedDivider extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: TeiloSizes.splitBarGap,
      child: CustomPaint(
        painter: _DashedDividerPainter(color: TeiloColors.lineStrong),
        child: SizedBox.expand(),
      ),
    );
  }
}

class _DashedDividerPainter extends CustomPainter {
  const new({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = TeiloSpacing.x1 / TeiloSizes.focusRing;
    final y = size.height / TeiloSpacing.x1;
    var x = 0.0;
    while (x < size.width) {
      final end = (x + TeiloSpacing.x2).clamp(0.0, size.width);
      canvas.drawLine(Offset(x, y), Offset(end, y), paint);
      x += TeiloSpacing.x2 + TeiloSpacing.x2;
    }
  }

  @override
  bool shouldRepaint(covariant _DashedDividerPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}
