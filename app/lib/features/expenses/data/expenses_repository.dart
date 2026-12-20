import 'dart:async';
import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show StreamProviderFamily;
import 'package:intl/intl.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/ledger/balance_calculator.dart';
import 'package:teilo/core/ledger/group_ledger.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/time/clock.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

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

/// Provider for the read-only expenses repository.
final Provider<ExpensesRepository> expensesRepositoryProvider =
    Provider.autoDispose<ExpensesRepository>((ref) {
      return ExpensesRepository(
        db: ref.watch(appDatabaseProvider),
        userId: ref.watch(syncUserIdProvider),
        clock: ref.watch(syncClockProvider),
      );
    });

/// Watches expense rows for a group id, including payers, splits and pending.
final StreamProviderFamily<List<GroupExpenseRowData>, String>
groupExpensesProvider = StreamProvider.autoDispose
    .family<List<GroupExpenseRowData>, String>((ref, groupId) {
      return ref.watch(expensesRepositoryProvider).watchExpenseRows(groupId);
    });

/// Read-only access to group expense rows, filtering and day grouping.
///
/// Task 5 extends this repository with create, update and delete mutations.
class ExpensesRepository {
  /// Creates a repository over the database for a user and clock.
  new({required this._db, required this._userId, required this._clock});

  final AppDatabase _db;
  final String _userId;
  final TeiloClock _clock;

  /// Current clock used for local-calendar grouping.
  TeiloClock get clock => _clock;

  /// Watches non-deleted expenses of [groupId].
  Stream<List<Expense>> watchExpenses(String groupId) {
    return _db.expensesDao.watchExpenses(groupId);
  }

  /// Watches expense rows with payers, splits, viewer effect and pending flags.
  Stream<List<GroupExpenseRowData>> watchExpenseRows(String groupId) {
    final expensesStream = _db.expensesDao.watchExpenses(groupId);
    final payersStream = _db.select(_db.expensePayers).watch();
    final splitsStream = _db.select(_db.expenseSplits).watch();
    final outboxStream = _db.outboxDao.watchAll();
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
    for (final split in splits) {
      splitsByExpense.putIfAbsent(
        split.expenseId,
        () => <String, int>{},
      )[split.userId] = split.amountMinor;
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
              if (first == _userId && second != _userId) {
                return -1;
              }
              if (second == _userId && first != _userId) {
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
        currentUserId: _userId,
      ).yourEffect(ledgerRow);
      rows.add(
        GroupExpenseRowData(
          expense: expense,
          payers: expensePayers,
          splits: expenseSplits,
          payerIds: List<String>.unmodifiable(payerIds),
          yourEffectMinor: effect,
          pending: pendingIds.contains(expense.id),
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
