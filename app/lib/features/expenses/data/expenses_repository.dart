import 'dart:async';
import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show StreamProviderFamily;
import 'package:intl/intl.dart';
import 'package:teilo/core/api/models/models.dart'
    show CreateCommentRequest, UpdateCommentRequest;
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/ledger/balance_calculator.dart';
import 'package:teilo/core/ledger/group_ledger.dart';
import 'package:teilo/core/sync/mutation_writer.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/time/clock.dart';
import 'package:teilo/features/expenses/domain/expense_draft.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';
import 'package:uuid/uuid.dart';

/// One expense row in a group, with payer/split maps and viewer effect.
@immutable
class GroupExpenseRowData {
  /// Creates an expense row read model.
  const new({
    required this.expense,
    required this.payers,
    required this.splits,
    required this.payerIds,
    required this.yourEffectMinor,
    required this.pending,
    this.splitInputValues = const <String, int?>{},
  });

  /// Underlying expense row.
  final Expense expense;

  /// Paid minor units keyed by payer user id.
  final Map<String, int> payers;

  /// Owed minor units keyed by participant user id.
  final Map<String, int> splits;

  /// Positive payer user ids with the signed-in viewer first, then sorted.
  final List<String> payerIds;

  /// Viewer effect: paid minus owed share in group minor units.
  final int yourEffectMinor;

  /// Whether an outbox row is pending for this expense.
  final bool pending;

  /// Raw split input values keyed by participant user id.
  final Map<String, int?> splitInputValues;
}

/// One comment row on an expense with its pending outbox state.
@immutable
class ExpenseCommentRowData {
  /// Creates a comment row read model.
  const new({required this.comment, required this.pending});

  /// Persisted comment row.
  final Comment comment;

  /// Whether an outbox entry is pending for this comment.
  final bool pending;
}

/// One or more expense rows sharing a local calendar date.
@immutable
class ExpenseDaySection {
  /// Creates a day section.
  const new({required this.date, required this.label, required this.rows});

  /// Local calendar date.
  final DateTime date;

  /// Localized day label such as `Today · 19 Dec`.
  final String label;

  /// Rows on this date, newest first.
  final List<GroupExpenseRowData> rows;
}

/// Provider for the expenses read/mutation repository.
final Provider<ExpensesRepository> expensesRepositoryProvider =
    Provider.autoDispose<ExpensesRepository>((ref) {
      return ExpensesRepository(
        db: ref.watch(appDatabaseProvider),
        userId: ref.watch(syncUserIdProvider),
        clock: ref.watch(syncClockProvider),
        writer: ref.watch(mutationWriterProvider),
      );
    });

/// Recently saved or edited expense ids awaiting a row flash.
final NotifierProvider<ExpenseFlashController, Set<String>>
expenseFlashProvider = NotifierProvider<ExpenseFlashController, Set<String>>(
  ExpenseFlashController.new,
);

/// Stores expense ids that Expenses should flash once on mount or update.
class ExpenseFlashController extends Notifier<Set<String>> {
  @override
  Set<String> build() => const <String>{};

  /// Replaces the pending flash ids with [ids].
  void flash(Iterable<String> ids) {
    state = Set<String>.unmodifiable(ids);
  }

  /// Clears pending flash ids after Expenses consumes them.
  void clear() {
    if (state.isNotEmpty) {
      state = const <String>{};
    }
  }
}

/// Watches expense rows for a group id, including payers, splits and pending.
final StreamProviderFamily<List<GroupExpenseRowData>, String>
groupExpensesProvider = StreamProvider.autoDispose
    .family<List<GroupExpenseRowData>, String>((ref, groupId) {
      return ref.watch(expensesRepositoryProvider).watchExpenseRows(groupId);
    });

/// Group id waiting to show the one-shot `Expense deleted.` notice toast.
///
/// Auto-disposes when no Group detail screen is listening so leaving a group
/// without dismissing the toast cannot leak it into a later group visit.
final NotifierProvider<ExpenseDeletedNoticeController, String?>
expenseDeletedNoticeProvider =
    NotifierProvider.autoDispose<ExpenseDeletedNoticeController, String?>(
      ExpenseDeletedNoticeController.new,
    );

/// Stores a one-shot expense-deleted notice scoped to a group id.
class ExpenseDeletedNoticeController extends Notifier<String?> {
  @override
  String? build() => null;

  /// Requests the notice toast on [groupId]'s Expenses tab.
  void show(String groupId) {
    if (state == groupId) {
      return;
    }
    state = groupId;
  }

  /// Dismisses the notice toast.
  void dismiss() {
    if (state != null) {
      state = null;
    }
  }
}

/// Watches comment rows for an expense id with pending outbox markers.
final StreamProviderFamily<List<ExpenseCommentRowData>, String>
expenseCommentsProvider = StreamProvider.autoDispose
    .family<List<ExpenseCommentRowData>, String>((ref, expenseId) {
      return ref
          .watch(expensesRepositoryProvider)
          .watchExpenseComments(expenseId);
    });

/// Group expense reads plus local-first create, update and delete mutations.
class ExpensesRepository {
  /// Creates a repository over the database, writer, user and clock.
  new({
    required this.db,
    required this.userId,
    required this.clock,
    required this.writer,
  });

  /// Underlying database.
  final AppDatabase db;

  /// Signed-in viewer user id.
  final String userId;

  /// Clock used for local-calendar grouping.
  final TeiloClock clock;

  /// Local-first mutation writer.
  final MutationWriter writer;

  /// Creates an expense locally with payers, splits and outbox create.
  Future<String> create(ExpenseDraft draft) async {
    final request = draft.toCreateRequest();
    await writer.createExpense(request);
    return request.id;
  }

  /// Updates [id] locally with a version-gated outbox update.
  Future<void> update(String id, ExpenseDraft draft, int baseVersion) {
    return writer.updateExpense(id, draft.toUpdateRequest(baseVersion));
  }

  /// Soft-deletes [id] locally and queues a version-gated delete.
  Future<void> delete(String id, int baseVersion) {
    return writer.deleteExpense(id, baseVersion);
  }

  /// Creates an own comment locally and queues a create.
  Future<String> createComment(String expenseId, String body) async {
    final normalized = _normalizeCommentBody(body);
    final id = const Uuid().v7();
    await writer.createComment(
      expenseId,
      CreateCommentRequest(id: id, body: normalized),
    );
    return id;
  }

  /// Updates an own comment body locally with a version-gated update.
  Future<void> updateComment(String id, String body, int baseVersion) async {
    final normalized = _normalizeCommentBody(body);
    await writer.updateComment(
      id,
      UpdateCommentRequest(body: normalized, baseVersion: baseVersion),
    );
  }

  /// Soft-deletes an own comment locally and queues a version-gated delete.
  Future<void> deleteComment(String id, int baseVersion) {
    return writer.deleteComment(id, baseVersion);
  }

  /// Watches comments of [expenseId] with pending outbox markers.
  Stream<List<ExpenseCommentRowData>> watchExpenseComments(String expenseId) {
    return _combineLatest<List<ExpenseCommentRowData>>(
      <Stream<Object?>>[
        db.commentsDao.watchExpenseComments(expenseId),
        db.outboxDao.watchAll(),
      ],
      (values) {
        final comments = values[0]! as List<Comment>;
        final outbox = values[1]! as List<OutboxData>;
        final pendingIds = <String>{
          for (final row in outbox)
            if (row.entityType == 'comment') row.entityId,
        };
        return List<ExpenseCommentRowData>.unmodifiable(<ExpenseCommentRowData>[
          for (final comment in comments)
            ExpenseCommentRowData(
              comment: comment,
              pending: pendingIds.contains(comment.id),
            ),
        ]);
      },
    );
  }

  /// Watches non-deleted expenses of [groupId].
  Stream<List<Expense>> watchExpenses(String groupId) {
    return db.expensesDao.watchExpenses(groupId);
  }

  /// Watches expense rows with payers, splits, viewer effect and pending flags.
  Stream<List<GroupExpenseRowData>> watchExpenseRows(String groupId) {
    final expensesStream = db.expensesDao.watchExpenses(groupId);
    final payersStream = db.select(db.expensePayers).watch();
    final splitsStream = db.select(db.expenseSplits).watch();
    final outboxStream = db.outboxDao.watchAll();
    return _combineLatest<List<GroupExpenseRowData>>(
      <Stream<Object?>>[
        expensesStream,
        payersStream,
        splitsStream,
        outboxStream,
      ],
      (values) {
        return _buildRows(
          expenses: values[0]! as List<Expense>,
          payers: values[1]! as List<ExpensePayer>,
          splits: values[2]! as List<ExpenseSplit>,
          outbox: values[3]! as List<OutboxData>,
        );
      },
    );
  }

  List<GroupExpenseRowData> _buildRows({
    required List<Expense> expenses,
    required List<ExpensePayer> payers,
    required List<ExpenseSplit> splits,
    required List<OutboxData> outbox,
  }) {
    final payersByExpense = <String, Map<String, int>>{};
    for (final payer in payers) {
      payersByExpense.putIfAbsent(
        payer.expenseId,
        () => <String, int>{},
      )[payer.userId] = payer.amountMinor;
    }
    final splitsByExpense = <String, Map<String, int>>{};
    final splitInputsByExpense = <String, Map<String, int?>>{};
    for (final split in splits) {
      splitsByExpense.putIfAbsent(
        split.expenseId,
        () => <String, int>{},
      )[split.userId] = split.amountMinor;
      splitInputsByExpense.putIfAbsent(
        split.expenseId,
        () => <String, int?>{},
      )[split.userId] = split.inputValue;
    }
    final pendingIds = <String>{
      for (final row in outbox)
        if (row.entityType == 'expense') row.entityId,
    };

    final rows = <GroupExpenseRowData>[];
    for (final expense in expenses) {
      if (expense.deleted) {
        continue;
      }
      final expensePayers =
          payersByExpense[expense.id] ?? const <String, int>{};
      final expenseSplits =
          splitsByExpense[expense.id] ?? const <String, int>{};
      final payerIds =
          expensePayers.entries
              .where((entry) => entry.value > 0)
              .map((entry) => entry.key)
              .toList()
            ..sort((first, second) {
              if (first == userId && second != userId) {
                return -1;
              }
              if (second == userId && first != userId) {
                return 1;
              }
              return first.compareTo(second);
            });
      final ledgerRow = ExpenseLedgerRow(
        payers: expensePayers,
        splits: expenseSplits,
      );
      final effect = GroupLedger(
        members: const <String>[],
        expenses: <ExpenseLedgerRow>[ledgerRow],
        currentUserId: userId,
      ).yourEffect(ledgerRow);
      rows.add(
        GroupExpenseRowData(
          expense: expense,
          payers: expensePayers,
          splits: expenseSplits,
          payerIds: List<String>.unmodifiable(payerIds),
          yourEffectMinor: effect,
          pending: pendingIds.contains(expense.id),
          splitInputValues: Map<String, int?>.unmodifiable(
            splitInputsByExpense[expense.id] ?? const <String, int?>{},
          ),
        ),
      );
    }
    rows.sort((first, second) {
      final byDate = second.expense.expenseDate.compareTo(
        first.expense.expenseDate,
      );
      if (byDate != 0) {
        return byDate;
      }
      final byUpdated = second.expense.updatedAt.compareTo(
        first.expense.updatedAt,
      );
      if (byUpdated != 0) {
        return byUpdated;
      }
      return second.expense.id.compareTo(first.expense.id);
    });
    return List<GroupExpenseRowData>.unmodifiable(rows);
  }
}

String _normalizeCommentBody(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty || trimmed.runes.length > 2000) {
    throw StateError('Invalid comment body');
  }
  return trimmed;
}

/// Filters [rows] by a case-insensitive description match.
List<GroupExpenseRowData> filterExpenseRows(
  List<GroupExpenseRowData> rows,
  String query,
) {
  final normalized = query.trim().toLowerCase();
  if (normalized.isEmpty) {
    return rows;
  }
  return rows
      .where(
        (row) => row.expense.description.toLowerCase().contains(normalized),
      )
      .toList();
}

/// Groups [rows] into local-calendar day sections, newest date first.
List<ExpenseDaySection> groupExpenseRowsByLocalDay(
  List<GroupExpenseRowData> rows,
  DateTime now,
) {
  final l10n = lookupAppLocalizations(const Locale('en'));
  final today = DateTime(now.year, now.month, now.day);
  final yesterday = DateTime(today.year, today.month, today.day - 1);
  final buckets = <DateTime, List<GroupExpenseRowData>>{};
  for (final row in rows) {
    final parsed = DateTime.tryParse(row.expense.expenseDate);
    final date = parsed == null
        ? DateTime.fromMillisecondsSinceEpoch(0)
        : DateTime(parsed.year, parsed.month, parsed.day);
    buckets.putIfAbsent(date, () => <GroupExpenseRowData>[]).add(row);
  }
  final dates = buckets.keys.toList()..sort((a, b) => b.compareTo(a));
  return <ExpenseDaySection>[
    for (final date in dates)
      ExpenseDaySection(
        date: date,
        label: _dayLabel(date, today: today, yesterday: yesterday, l10n: l10n),
        rows: List<GroupExpenseRowData>.unmodifiable(buckets[date]!),
      ),
  ];
}

String _dayLabel(
  DateTime date, {
  required DateTime today,
  required DateTime yesterday,
  required AppLocalizations l10n,
}) {
  final String prefix;
  if (date == today) {
    prefix = l10n.dateToday;
  } else if (date == yesterday) {
    prefix = l10n.dateYesterday;
  } else {
    prefix = DateFormat('EEEE', 'en_US').format(date);
  }
  final suffix = DateFormat('d MMM', 'en_US').format(date);
  return '$prefix · $suffix';
}

Stream<T> _combineLatest<T>(
  List<Stream<Object?>> streams,
  T Function(List<Object?> values) combine,
) {
  late StreamController<T> controller;
  final latest = List<Object?>.filled(streams.length, null);
  final hasValue = List<bool>.filled(streams.length, false);
  final subscriptions = <StreamSubscription<Object?>>[];
  var doneCount = 0;

  controller = StreamController<T>(
    onListen: () {
      for (var index = 0; index < streams.length; index++) {
        subscriptions.add(
          streams[index].listen(
            (value) {
              latest[index] = value;
              hasValue[index] = true;
              if (hasValue.every((ready) => ready)) {
                controller.add(combine(List<Object?>.of(latest)));
              }
            },
            onError: controller.addError,
            onDone: () {
              doneCount++;
              if (doneCount == streams.length) {
                unawaited(controller.close());
              }
            },
          ),
        );
      }
    },
    onCancel: () async {
      for (final subscription in subscriptions) {
        await subscription.cancel();
      }
    },
  );
  return controller.stream;
}
