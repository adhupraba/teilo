import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/placeholder_scaffold.dart';
import 'package:teilo/app/routes.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Expense detail route placeholder replaced by the real screen later.
class ExpenseDetailPlaceholderScreen extends StatelessWidget {
  /// Creates the expense detail placeholder for [groupId] and [expenseId].
  const new({super.key, required this.groupId, required this.expenseId});

  /// Group identifier from the route path.
  final String groupId;

  /// Expense identifier from the route path.
  final String expenseId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PlaceholderScaffold(
      key: const Key('expense-detail-placeholder'),
      title: l10n.expenseDetailTitle,
      details: <Widget>[
        PlaceholderDetail(
          value: groupId,
          valueKey: const Key('expense-detail-group-id'),
        ),
        PlaceholderDetail(
          value: expenseId,
          valueKey: const Key('expense-detail-expense-id'),
        ),
      ],
      actions: <Widget>[
        TeiloKey(
          l10n.expenseEditAction,
          key: const Key('expense-detail-edit'),
          variant: TeiloKeyVariant.signal,
          onTap: () {
            final router = GoRouter.maybeOf(context);
            if (router != null) {
              unawaited(
                router.push(TeiloRoutes.expenseEdit(groupId, expenseId)),
              );
            }
          },
        ),
      ],
    );
  }
}
