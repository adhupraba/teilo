import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/money/money.dart';
import 'package:teilo/core/money/money_formatter.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/motion/flash.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/groups/data/group_detail_repository.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Two-letter category code for a server category key.
String expenseCategoryCode(String category) {
  return switch (category.trim().toLowerCase()) {
    'food_drink' || 'food' => 'FD',
    'groceries' => 'GR',
    'transport' => 'TR',
    'lodging' => 'LD',
    'entertainment' => 'EN',
    'shopping' => 'SH',
    'utilities' => 'UT',
    'health' => 'HE',
    'travel' => 'TV',
    'fees' => 'FE',
    'general' => 'GN',
    _ => 'OT',
  };
}

/// Fixed catalog entry (code, tone, icon) for a server category key.
TeiloCategory expenseCategoryFor(String category) {
  final code = expenseCategoryCode(category);
  for (final entry in TeiloIcons.categories) {
    if (entry.code == code) {
      return entry;
    }
  }
  return TeiloIcons.categories.last;
}

/// Localized category label for a server category key.
String expenseCategoryLabel(AppLocalizations l10n, String category) {
  return switch (category.trim().toLowerCase()) {
    'food_drink' || 'food' => l10n.categoryFoodDrink,
    'groceries' => l10n.categoryGroceries,
    'transport' => l10n.categoryTransport,
    'lodging' => l10n.categoryLodging,
    'entertainment' => l10n.categoryEntertainment,
    'shopping' => l10n.categoryShopping,
    'utilities' => l10n.categoryUtilities,
    'health' => l10n.categoryHealth,
    'travel' => l10n.categoryTravel,
    'fees' => l10n.categoryFees,
    'general' => l10n.categoryGeneral,
    _ => l10n.categoryOther,
  };
}

/// Shared Hero tag for the amount flying between an expense row and detail.
String expenseAmountHeroTag(String expenseId) => 'expense-amount-$expenseId';

/// Shared amount Hero shuttle keeping tabular digits and scaling down cleanly.
Widget expenseAmountFlightShuttleBuilder(
  BuildContext flightContext,
  Animation<double> animation,
  HeroFlightDirection flightDirection,
  BuildContext fromHeroContext,
  BuildContext toHeroContext,
) {
  final hero = flightDirection == HeroFlightDirection.push
      ? toHeroContext.widget as Hero
      : fromHeroContext.widget as Hero;
  return Material(
    type: MaterialType.transparency,
    child: FittedBox(fit: BoxFit.scaleDown, child: hero.child),
  );
}

/// One expense row in the Group detail Expenses tab.
class ExpenseRow extends StatelessWidget {
  /// Creates an expense row for [row].
  const new({
    super.key,
    required this.row,
    required this.currency,
    required this.profiles,
    required this.currentUserId,
    required this.onTap,
    this.highlight = false,
  });

  /// Expense row read model.
  final GroupExpenseRowData row;

  /// Group currency metadata.
  final Currency currency;

  /// Cached profiles used to resolve payer names.
  final Map<String, Profile> profiles;

  /// Signed-in user id.
  final String currentUserId;

  /// Called when the row is tapped.
  final VoidCallback onTap;

  /// Whether the row should play the new/updated flash on mount.
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final category = expenseCategoryFor(row.expense.category);
    final categoryLabel = expenseCategoryLabel(l10n, row.expense.category);
    final names = row.payerIds.isEmpty
        ? l10n.groupsUnknownMember
        : row.payerIds
              .map(
                (id) => resolveMemberName(
                  userId: id,
                  currentUserId: currentUserId,
                  profiles: profiles,
                  l10n: l10n,
                  lower: true,
                ),
              )
              .join(' & ');
    final meta = l10n.expensePaidByMeta(names, categoryLabel);
    final amount = MoneyFormatter.format(
      Money(minorUnits: row.expense.amountMinor.abs(), currency: currency),
      locale: 'en_US',
    );

    final effect = row.yourEffectMinor;
    final Color effectColor;
    final String effectText;
    if (effect > 0) {
      effectColor = TeiloColors.acid;
      effectText = MoneyFormatter.formatSigned(
        Money(minorUnits: effect, currency: currency),
        locale: 'en_US',
      );
    } else if (effect < 0) {
      effectColor = TeiloColors.rose;
      effectText = MoneyFormatter.formatSigned(
        Money(minorUnits: effect, currency: currency),
        locale: 'en_US',
      );
    } else {
      effectColor = TeiloColors.faint;
      final paid = row.payers[currentUserId] ?? 0;
      final owed = row.splits[currentUserId] ?? 0;
      if (paid == 0 && owed == 0) {
        effectText = l10n.expenseEffectNotInvolved.toUpperCase();
      } else if (_onlyViewerInvolved()) {
        effectText = l10n.expenseEffectJustYou.toUpperCase();
      } else {
        effectText = l10n.expenseEffectSquare.toUpperCase();
      }
    }

    final pending = row.pending;
    final metaRow = Row(
      children: <Widget>[
        if (pending) ...<Widget>[
          const _PendingDot(),
          const SizedBox(width: TeiloSpacing.x2),
          Text(
            l10n.syncingPrefix,
            style: TeiloTypography.labelMonoSmall.copyWith(
              color: TeiloColors.signal,
            ),
          ),
        ],
        Expanded(
          child: Text(
            meta.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TeiloTypography.labelMonoSmall,
          ),
        ),
      ],
    );

    return FlashOnChange(
      trigger: '${row.expense.updatedAt.microsecondsSinceEpoch}:${row.pending}',
      highlight: highlight || row.pending,
      borderRadius: TeiloBorders.all(TeiloRadii.xl),
      child: TeiloInteractive(
        onTap: onTap,
        semanticLabel: l10n.expenseRowAria(
          row.expense.description,
          pending ? '${l10n.syncingPrefix}$meta' : meta,
          amount,
          effectText,
        ),
        pressedScale: TeiloComponentMetrics.pressedScaleTile,
        borderRadius: TeiloBorders.all(TeiloRadii.xl),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: TeiloSpacing.listRowHorizontal,
            vertical: TeiloSpacing.listRowVertical,
          ),
          child: Row(
            children: <Widget>[
              TeiloCategoryTile(category.code, category.tone),
              const SizedBox(width: TeiloSpacing.x6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      row.expense.description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TeiloTypography.bodyTileTitle,
                    ),
                    const SizedBox(height: TeiloSpacing.x1),
                    metaRow,
                  ],
                ),
              ),
              const SizedBox(width: TeiloSpacing.x6),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Hero(
                    tag: expenseAmountHeroTag(row.expense.id),
                    flightShuttleBuilder: expenseAmountFlightShuttleBuilder,
                    child: Material(
                      type: MaterialType.transparency,
                      child: Text(
                        amount,
                        maxLines: 1,
                        style: TeiloTypography.rowAmount,
                      ),
                    ),
                  ),
                  const SizedBox(height: TeiloSpacing.x1),
                  Text(
                    effectText,
                    maxLines: 1,
                    style: TeiloTypography.labelMonoSmall.copyWith(
                      color: effectColor,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  bool _onlyViewerInvolved() {
    for (final entry in row.payers.entries) {
      if (entry.value > 0 && entry.key != currentUserId) {
        return false;
      }
    }
    for (final entry in row.splits.entries) {
      if (entry.value > 0 && entry.key != currentUserId) {
        return false;
      }
    }
    return (row.payers[currentUserId] ?? 0) > 0 ||
        (row.splits[currentUserId] ?? 0) > 0;
  }
}

class _PendingDot extends StatefulWidget {
  const new();

  @override
  State<_PendingDot> createState() => _PendingDotState();
}

class _PendingDotState extends State<_PendingDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _configured = false;
  bool _reduced = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final motion = TeiloMotion.resolve(context);
    _reduced = motion.reducedMotion;
    if (_reduced) {
      _controller
        ..stop()
        ..value = 0;
      return;
    }
    if (!_configured) {
      _configured = true;
      _controller
        ..duration = motion.pulse
        ..repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dot = Container(
      width: TeiloComponentMetrics.dotSize,
      height: TeiloComponentMetrics.dotSize,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: TeiloColors.signal,
      ),
    );
    if (_reduced) {
      return dot;
    }
    return FadeTransition(
      opacity: _controller.drive(
        Tween<double>(begin: 1, end: TeiloAlphas.pulseOpacity),
      ),
      child: dot,
    );
  }
}
