import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/expenses/domain/expense_draft.dart';
import 'package:teilo/features/expenses/presentation/widgets/expense_party.dart';
import 'package:teilo/features/groups/presentation/widgets/expense_row.dart'
    show expenseCategoryFor, expenseCategoryLabel;
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Paid by, Category and Date meta tiles for the expense sheet.
class ExpenseMetaTiles extends StatelessWidget {
  /// Creates the meta tile row for [draft].
  const new({
    super.key,
    required this.draft,
    required this.profiles,
    required this.currentUserId,
    required this.dateLabel,
    required this.onCyclePayer,
    required this.onCycleCategory,
    required this.onPickDate,
  });

  /// Draft whose payer, category and date are shown.
  final ExpenseDraft draft;

  /// Cached profiles used for payer names and avatars.
  final Map<String, Profile> profiles;

  /// Signed-in viewer user id.
  final String currentUserId;

  /// Localized date label such as `Today` or `18 Dec`.
  final String dateLabel;

  /// Called when the Paid by tile is tapped.
  final VoidCallback onCyclePayer;

  /// Called when the Category tile is tapped.
  final VoidCallback onCycleCategory;

  /// Called when the Date tile is tapped.
  final VoidCallback onPickDate;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final category = expenseCategoryFor(draft.category);
    final categoryLabel = expenseCategoryLabel(l10n, draft.category);
    final primaryPayer = draft.primaryPayerId ?? currentUserId;
    final payerName = expenseMemberName(
      userId: primaryPayer,
      currentUserId: currentUserId,
      profiles: profiles,
      l10n: l10n,
    );
    final payerLabel = draft.multi ? l10n.expenseMultiplePayers : payerName;

    Widget tile({
      required Key key,
      required String label,
      required Widget value,
      required String semanticLabel,
      VoidCallback? onTap,
    }) {
      return Expanded(
        child: TeiloTile(
          key: key,
          onTap: onTap,
          semanticLabel: semanticLabel,
          borderRadius: TeiloRadii.lg,
          padding: const EdgeInsets.fromLTRB(
            TeiloSpacing.x5,
            TeiloSpacing.x5,
            TeiloSpacing.x5,
            TeiloSpacing.x6,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                label.toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TeiloTypography.labelMono,
              ),
              const SizedBox(height: TeiloSpacing.x2),
              SizedBox(
                height: TeiloSizes.avatarSmall,
                child: Align(alignment: Alignment.centerLeft, child: value),
              ),
            ],
          ),
        ),
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        tile(
          key: const Key('expense-meta-paid-by'),
          label: l10n.expensePaidByLabel,
          semanticLabel: '${l10n.expensePaidByLabel} $payerLabel',
          onTap: draft.multi ? null : onCyclePayer,
          value: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                ExpenseMemberAvatar(
                  userId: primaryPayer,
                  profiles: profiles,
                  currentUserId: currentUserId,
                ),
                const SizedBox(width: TeiloSpacing.x3),
                Text(
                  payerLabel,
                  key: const Key('expense-payer-value'),
                  maxLines: 1,
                  style: TeiloTypography.bodyTileTitle,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: TeiloSpacing.x4),
        tile(
          key: const Key('expense-meta-category'),
          label: l10n.expenseCategoryLabel,
          semanticLabel: '${l10n.expenseCategoryLabel} $categoryLabel',
          onTap: onCycleCategory,
          value: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                TeiloCategoryTile(
                  category.code,
                  category.tone,
                  size: TeiloSizes.categoryTileSmall,
                ),
                const SizedBox(width: TeiloSpacing.x3),
                Text(
                  categoryLabel,
                  key: const Key('expense-category-value'),
                  maxLines: 1,
                  style: TeiloTypography.bodyTileTitle,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: TeiloSpacing.x4),
        tile(
          key: const Key('expense-meta-date'),
          label: l10n.expenseDateLabel,
          semanticLabel: '${l10n.expenseDateLabel} $dateLabel',
          onTap: onPickDate,
          value: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              dateLabel,
              key: const Key('expense-date-value'),
              maxLines: 1,
              style: TeiloTypography.bodyTileTitle,
            ),
          ),
        ),
      ],
    );
  }
}
