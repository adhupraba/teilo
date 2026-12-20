import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/common/presentation/activity_pager.dart';
import 'package:teilo/features/expenses/data/expense_history_repository.dart';
import 'package:teilo/features/expenses/data/expenses_repository.dart'
    show GroupExpenseRowData;
import 'package:teilo/l10n/generated/app_localizations.dart';

/// History card on Expense detail (§5.14).
///
/// Renders the created line (creator, timestamp and pending edit syncing),
/// activity-derived timeline rows, the shared older-activity pager footer and
/// the rose Delete expense text action for active groups.
class HistorySection extends ConsumerWidget {
  /// Creates the history card for [expenseId] and its [row].
  const new({
    super.key,
    required this.expenseId,
    required this.row,
    required this.profiles,
    required this.currentUserId,
    required this.readOnly,
    required this.onDelete,
  });

  /// Owning expense id.
  final String expenseId;

  /// Expense row read model used for creator, pending state and fallback time.
  final GroupExpenseRowData row;

  /// Cached profiles used to resolve activity actor names.
  final Map<String, Profile> profiles;

  /// Signed-in viewer user id.
  final String currentUserId;

  /// Whether the group is read-only (left), hiding Delete expense.
  final bool readOnly;

  /// Opens the delete confirmation sheet.
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final activities =
        ref.watch(expenseActivitiesProvider(expenseId)).value ??
        const <Activity>[];
    final pager = readOnly
        ? null
        : ref.watch(expenseHistoryPagerProvider(expenseId));
    final createdActivityAt = _expenseAddedTime(activities);
    final createdAt = createdActivityAt ?? row.expense.updatedAt;
    final creatorName = _actorName(
      userId: row.expense.createdBy,
      profiles: profiles,
      currentUserId: currentUserId,
      l10n: l10n,
    );
    final createdDescription = row.pending
        ? l10n.expenseHistoryAddedBySyncing(creatorName)
        : l10n.expenseHistoryAddedBy(creatorName);
    final timeline = activities
        .where((activity) => activity.type != 'expense_added')
        .toList();
    return TeiloTile(
      key: const Key('expense-detail-history'),
      borderRadius: TeiloRadii.xl,
      padding: const EdgeInsets.fromLTRB(
        TeiloSpacing.x8,
        TeiloSpacing.x7,
        TeiloSpacing.x8,
        TeiloSpacing.x5,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            l10n.expenseHistoryTitle.toUpperCase(),
            style: TeiloTypography.labelMono.copyWith(color: TeiloColors.paper),
          ),
          const SizedBox(height: TeiloSpacing.x4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                _formatTimestamp(createdAt),
                key: const Key('expense-history-created-time'),
                style: TeiloTypography.labelMonoSmall.copyWith(
                  color: TeiloColors.faint,
                ),
              ),
              const SizedBox(width: TeiloSpacing.x5),
              Expanded(
                child: Text(
                  createdDescription,
                  key: const Key('expense-history-created'),
                  style: TeiloTypography.bodySmall.copyWith(
                    color: row.pending ? TeiloColors.signal : TeiloColors.muted,
                  ),
                ),
              ),
            ],
          ),
          for (final activity in timeline)
            Padding(
              key: ValueKey<String>('history-row-${activity.id}'),
              padding: const EdgeInsets.only(top: TeiloSpacing.x3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    _formatTimestamp(activity.createdAt),
                    style: TeiloTypography.labelMonoSmall.copyWith(
                      color: TeiloColors.faint,
                    ),
                  ),
                  const SizedBox(width: TeiloSpacing.x5),
                  Expanded(
                    child: Text(
                      _activityDescription(
                        activity,
                        profiles: profiles,
                        currentUserId: currentUserId,
                        l10n: l10n,
                      ),
                      style: TeiloTypography.bodySmall.copyWith(
                        color: TeiloColors.muted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (!readOnly && pager != null)
            ActivityPagerFooter(
              key: const Key('expense-history-pager'),
              pager: pager,
            ),
          if (!readOnly)
            Align(
              alignment: Alignment.centerLeft,
              child: TeiloTextButton(
                l10n.expenseHistoryDeleteAction,
                key: const Key('expense-detail-delete'),
                variant: TeiloTextButtonVariant.danger,
                onTap: onDelete,
              ),
            ),
        ],
      ),
    );
  }
}

DateTime? _expenseAddedTime(List<Activity> activities) {
  DateTime? earliest;
  for (final activity in activities) {
    if (activity.type != 'expense_added') {
      continue;
    }
    if (earliest == null || activity.createdAt.isBefore(earliest)) {
      earliest = activity.createdAt;
    }
  }
  return earliest;
}

String _formatTimestamp(DateTime value) {
  return DateFormat(
    'EEE d MMM · HH:mm',
    'en_US',
  ).format(value.toLocal()).toUpperCase();
}

String _actorName({
  required String userId,
  required Map<String, Profile> profiles,
  required String currentUserId,
  required AppLocalizations l10n,
}) {
  if (userId == currentUserId) {
    return l10n.groupsYouName;
  }
  final profile = profiles[userId];
  if (profile != null && profile.displayName.isNotEmpty) {
    return profile.displayName;
  }
  return l10n.groupsUnknownMember;
}

String _activityDescription(
  Activity activity, {
  required Map<String, Profile> profiles,
  required String currentUserId,
  required AppLocalizations l10n,
}) {
  final name = _actorName(
    userId: activity.actorId,
    profiles: profiles,
    currentUserId: currentUserId,
    l10n: l10n,
  );
  switch (activity.type) {
    case 'expense_updated':
      return l10n.expenseHistoryEditedBy(name);
    case 'expense_deleted':
      return l10n.expenseHistoryDeletedBy(name);
    case 'comment_added':
      final body = _payloadBody(activity.payload);
      return body == null || body.isEmpty
          ? l10n.expenseHistoryChangedBy(name)
          : l10n.expenseHistoryCommentedBy(name, body);
    default:
      return l10n.expenseHistoryChangedBy(name);
  }
}

String? _payloadBody(String rawPayload) {
  if (rawPayload.trim().isEmpty) {
    return null;
  }
  try {
    final decoded = jsonDecode(rawPayload);
    if (decoded is Map && decoded['body'] is String) {
      return decoded['body'] as String;
    }
  } on FormatException {
    return null;
  }
  return null;
}
