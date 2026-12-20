import 'package:teilo/core/api/models/models.dart'
    show
        CreateExpenseRequest,
        ExpensePayerInput,
        ExpenseSplitInput,
        UpdateExpenseRequest;
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/ledger/split_allocator.dart';
import 'package:uuid/uuid.dart';

/// Fixed server category keys accepted by the expense contract.
const List<String> expenseCategories = <String>[
  'general',
  'food_drink',
  'groceries',
  'transport',
  'lodging',
  'entertainment',
  'shopping',
  'utilities',
  'health',
  'travel',
  'fees',
  'other',
];

/// Step used by exact split and multi-payer amount steppers in minor units.
const int expenseStepperMinorStep = 100;

const Uuid _uuid = Uuid();

/// Validation issue codes produced by [ExpenseDraft.validate].
enum ExpenseDraftError {
  /// Title is empty after trimming.
  titleRequired,

  /// Title exceeds 200 characters.
  titleTooLong,

  /// Amount is less than one minor unit.
  amountRequired,

  /// Amount exceeds the contract maximum.
  amountTooLarge,

  /// Notes exceed 2000 characters.
  notesTooLong,

  /// Date is not a valid `YYYY-MM-DD` local calendar date.
  dateInvalid,

  /// Category is not one of [expenseCategories].
  categoryInvalid,

  /// No split participant is selected.
  noParticipants,

  /// Percent basis points do not sum to 10000.
  percentSum,

  /// Share counts sum to zero.
  sharesZero,

  /// Exact split amounts do not sum to the total.
  exactMismatch,

  /// A split input is outside its allowed bounds.
  splitValueInvalid,

  /// Payer amounts do not sum to the total.
  payerSum,

  /// Payer input is malformed, such as a negative amount or multiple single
  /// payers.
  payerInvalid,
}

/// One active member's split inputs in an [ExpenseDraft].
class ExpenseParticipantInput {
  /// Creates participant inputs with defaults for each split mode.
  const new({
    this.selected = true,
    this.percentBps = 0,
    this.shares = 1,
    this.exactMinor = 0,
  });

  /// Whether this member participates in the split.
  final bool selected;

  /// Percent weight in basis points (0–10000).
  final int percentBps;

  /// Share count (0–1,000,000).
  final int shares;

  /// Exact declared amount in minor units.
  final int exactMinor;

  /// Returns a copy with the provided fields replaced.
  ExpenseParticipantInput copyWith({
    bool? selected,
    int? percentBps,
    int? shares,
    int? exactMinor,
  }) {
    return ExpenseParticipantInput(
      selected: selected ?? this.selected,
      percentBps: percentBps ?? this.percentBps,
      shares: shares ?? this.shares,
      exactMinor: exactMinor ?? this.exactMinor,
    );
  }
}

/// Per-field, split and payer validation result for an [ExpenseDraft].
class ExpenseDraftValidation {
  /// Creates a validation result.
  const new({
    this.titleError,
    this.amountError,
    this.notesError,
    this.dateError,
    this.categoryError,
    this.splitError,
    this.splitDelta = 0,
    this.payerError,
    this.payerDelta = 0,
    this.allocations = const <String, int>{},
    this.positivePayers = const <String, int>{},
  });

  /// Title validation error, if any.
  final ExpenseDraftError? titleError;

  /// Amount validation error, if any.
  final ExpenseDraftError? amountError;

  /// Notes validation error, if any.
  final ExpenseDraftError? notesError;

  /// Date validation error, if any.
  final ExpenseDraftError? dateError;

  /// Category validation error, if any.
  final ExpenseDraftError? categoryError;

  /// Split validation error, if any.
  final ExpenseDraftError? splitError;

  /// Signed split delta: percent basis points or exact minor units over target.
  final int splitDelta;

  /// Payer validation error, if any.
  final ExpenseDraftError? payerError;

  /// Signed minor-unit delta of payer sum versus the expense total.
  final int payerDelta;

  /// Best-effort canonical allocations for selected participants.
  final Map<String, int> allocations;

  /// Positive payer amounts keyed by user id.
  final Map<String, int> positivePayers;

  /// Whether every validated field is valid.
  bool get isValid =>
      titleError == null &&
      amountError == null &&
      notesError == null &&
      dateError == null &&
      categoryError == null &&
      splitError == null &&
      payerError == null;

  /// Whether amount, split and payer validation are all valid.
  bool get splitAndPayerValid =>
      amountError == null && splitError == null && payerError == null;

  /// Number of selected participants in the split.
  int get selectedCount => allocations.length;
}

/// Immutable Add/Edit expense draft with validation and canonical allocation.
class ExpenseDraft {
  /// Creates an expense draft with explicit state.
  const new({
    required this.id,
    required this.groupId,
    required this.title,
    required this.amountMinor,
    required this.category,
    required this.date,
    required this.notes,
    required this.payers,
    required this.splitMode,
    required this.participants,
    required this.multi,
    this.editId,
    this.baseVersion,
  });

  /// Creates a new empty draft with even percent/shares defaults.
  factory newExpense({
    required String groupId,
    required List<String> memberIds,
    required String currentUserId,
    required String date,
    String? id,
    String category = 'food_drink',
  }) {
    final count = memberIds.length;
    final base = count == 0 ? 0 : maxSplitPercent ~/ count;
    final remainder = count == 0 ? 0 : maxSplitPercent - base * count;
    final participants = <String, ExpenseParticipantInput>{
      for (var index = 0; index < memberIds.length; index++)
        memberIds[index]: ExpenseParticipantInput(
          percentBps: base + (index < remainder ? 1 : 0),
        ),
    };
    final payer = memberIds.contains(currentUserId) || memberIds.isEmpty
        ? currentUserId
        : memberIds.first;
    return ExpenseDraft(
      id: id ?? _uuid.v7(),
      groupId: groupId,
      title: '',
      amountMinor: 0,
      category: category,
      date: date,
      notes: null,
      payers: <String, int>{payer: 0},
      splitMode: SplitMode.equal,
      participants: participants,
      multi: false,
    );
  }

  /// Rebuilds an editable draft from persisted expense rows.
  factory fromExpense({
    required Expense expense,
    required Map<String, int> payers,
    required Map<String, int> splits,
    required List<String> memberIds,
    required String currentUserId,
    Map<String, int?> splitInputValues = const <String, int?>{},
  }) {
    final mode = _parseSplitMode(expense.splitMode);
    final positivePayers = <String, int>{
      for (final entry in payers.entries)
        if (entry.value > 0) entry.key: entry.value,
    };
    final multi = positivePayers.length > 1;
    final resolvedPayers = multi
        ? positivePayers
        : positivePayers.isNotEmpty
        ? positivePayers
        : <String, int>{currentUserId: expense.amountMinor};
    final participants = <String, ExpenseParticipantInput>{
      for (final userId in memberIds)
        userId: _participantFromExpense(
          userId: userId,
          mode: mode,
          splits: splits,
          splitInputValues: splitInputValues,
        ),
    };
    return ExpenseDraft(
      id: expense.id,
      groupId: expense.groupId,
      title: expense.description,
      amountMinor: expense.amountMinor,
      category: expense.category,
      date: expense.expenseDate,
      notes: expense.notes,
      payers: Map<String, int>.unmodifiable(resolvedPayers),
      splitMode: mode,
      participants: Map<String, ExpenseParticipantInput>.unmodifiable(
        participants,
      ),
      multi: multi,
      editId: expense.id,
      baseVersion: expense.serverVersion,
    );
  }

  /// Draft/expense identifier (UUIDv7 for new drafts).
  final String id;

  /// Owning group id.
  final String groupId;

  /// Expense description (1–200 characters after trimming).
  final String title;

  /// Total amount in minor units (1–999,999,999,999).
  final int amountMinor;

  /// Server category key from [expenseCategories].
  final String category;

  /// Plain calendar date formatted `YYYY-MM-DD`.
  final String date;

  /// Optional notes (at most 2000 characters).
  final String? notes;

  /// Paid amounts keyed by user id.
  final Map<String, int> payers;

  /// Split mode for this draft.
  final SplitMode splitMode;

  /// Participant inputs keyed by user id.
  final Map<String, ExpenseParticipantInput> participants;

  /// Whether more than one payer can contribute.
  final bool multi;

  /// Edited expense id, or null for a new expense.
  final String? editId;

  /// Server version used for version-gated updates.
  final int? baseVersion;

  /// Whether this draft edits an existing expense.
  bool get isEdit => editId != null;

  /// Single primary payer id when the draft is not multi-payer.
  String? get primaryPayerId {
    if (payers.isEmpty) {
      return null;
    }
    return payers.keys.first;
  }

  /// Returns the draft amount paid by [userId], defaulting to zero.
  int payerAmount(String userId) => payers[userId] ?? 0;

  /// Returns a copy with a new [title].
  ExpenseDraft withTitle(String title) {
    return ExpenseDraft(
      id: id,
      groupId: groupId,
      title: title,
      amountMinor: amountMinor,
      category: category,
      date: date,
      notes: notes,
      payers: payers,
      splitMode: splitMode,
      participants: participants,
      multi: multi,
      editId: editId,
      baseVersion: baseVersion,
    );
  }

  /// Returns a copy with a new total amount, keeping a single payer synced.
  ExpenseDraft withAmountMinor(int amountMinor) {
    final nextPayers = multi ? payers : <String, int>{};
    if (!multi) {
      final payer = primaryPayerId;
      if (payer != null) {
        nextPayers[payer] = amountMinor;
      }
    }
    return ExpenseDraft(
      id: id,
      groupId: groupId,
      title: title,
      amountMinor: amountMinor,
      category: category,
      date: date,
      notes: notes,
      payers: Map<String, int>.unmodifiable(nextPayers),
      splitMode: splitMode,
      participants: participants,
      multi: multi,
      editId: editId,
      baseVersion: baseVersion,
    );
  }

  /// Returns a copy with a new [category].
  ExpenseDraft withCategory(String category) {
    return ExpenseDraft(
      id: id,
      groupId: groupId,
      title: title,
      amountMinor: amountMinor,
      category: category,
      date: date,
      notes: notes,
      payers: payers,
      splitMode: splitMode,
      participants: participants,
      multi: multi,
      editId: editId,
      baseVersion: baseVersion,
    );
  }

  /// Returns a copy with a new [date].
  ExpenseDraft withDate(String date) {
    return ExpenseDraft(
      id: id,
      groupId: groupId,
      title: title,
      amountMinor: amountMinor,
      category: category,
      date: date,
      notes: notes,
      payers: payers,
      splitMode: splitMode,
      participants: participants,
      multi: multi,
      editId: editId,
      baseVersion: baseVersion,
    );
  }

  /// Returns a copy with new [notes].
  ExpenseDraft withNotes(String? notes) {
    return ExpenseDraft(
      id: id,
      groupId: groupId,
      title: title,
      amountMinor: amountMinor,
      category: category,
      date: date,
      notes: notes,
      payers: payers,
      splitMode: splitMode,
      participants: participants,
      multi: multi,
      editId: editId,
      baseVersion: baseVersion,
    );
  }

  /// Returns a copy with [userId] as the single payer.
  ExpenseDraft withPrimaryPayer(String userId) {
    if (multi || userId.isEmpty) {
      return this;
    }
    return ExpenseDraft(
      id: id,
      groupId: groupId,
      title: title,
      amountMinor: amountMinor,
      category: category,
      date: date,
      notes: notes,
      payers: Map<String, int>.unmodifiable(<String, int>{userId: amountMinor}),
      splitMode: splitMode,
      participants: participants,
      multi: false,
      editId: editId,
      baseVersion: baseVersion,
    );
  }

  /// Enables or disables multi-payer mode.
  ExpenseDraft withMulti(bool enabled, {required List<String> memberIds}) {
    if (enabled == multi) {
      return this;
    }
    if (enabled) {
      final primary = primaryPayerId;
      final nextPayers = <String, int>{};
      if (primary != null) {
        nextPayers[primary] = amountMinor;
      }
      for (final userId in memberIds) {
        nextPayers.putIfAbsent(userId, () => 0);
      }
      if (nextPayers.isEmpty && memberIds.isEmpty) {
        // Nothing to seed; validation reports the missing payer sum.
      }
      return ExpenseDraft(
        id: id,
        groupId: groupId,
        title: title,
        amountMinor: amountMinor,
        category: category,
        date: date,
        notes: notes,
        payers: Map<String, int>.unmodifiable(nextPayers),
        splitMode: splitMode,
        participants: participants,
        multi: true,
        editId: editId,
        baseVersion: baseVersion,
      );
    }
    final primary = primaryPayerId;
    var chosen = primary != null && (payers[primary] ?? 0) > 0 ? primary : null;
    if (chosen == null) {
      for (final entry in payers.entries) {
        if (entry.value > 0) {
          chosen = entry.key;
          break;
        }
      }
    }
    chosen ??= primary ?? (memberIds.isEmpty ? '' : memberIds.first);
    return ExpenseDraft(
      id: id,
      groupId: groupId,
      title: title,
      amountMinor: amountMinor,
      category: category,
      date: date,
      notes: notes,
      payers: Map<String, int>.unmodifiable(<String, int>{
        if (chosen.isNotEmpty) chosen: amountMinor,
      }),
      splitMode: splitMode,
      participants: participants,
      multi: false,
      editId: editId,
      baseVersion: baseVersion,
    );
  }

  /// Returns a copy with [userId]'s payer amount set to [amountMinor].
  ExpenseDraft withPayerAmount(String userId, int amountMinor) {
    if (!multi) {
      return this;
    }
    final nextPayers = Map<String, int>.of(payers)..[userId] = amountMinor;
    return ExpenseDraft(
      id: id,
      groupId: groupId,
      title: title,
      amountMinor: this.amountMinor,
      category: category,
      date: date,
      notes: notes,
      payers: Map<String, int>.unmodifiable(nextPayers),
      splitMode: splitMode,
      participants: participants,
      multi: true,
      editId: editId,
      baseVersion: baseVersion,
    );
  }

  /// Returns a copy with a new split mode, seeding exact values when needed.
  ExpenseDraft withSplitMode(SplitMode mode) {
    if (mode == splitMode) {
      return this;
    }
    var nextParticipants = participants;
    if (mode == SplitMode.exact) {
      final selectedIds = participants.entries
          .where((entry) => entry.value.selected)
          .map((entry) => entry.key)
          .toList();
      final needsSeed =
          selectedIds.isNotEmpty &&
          selectedIds.every((id) => participants[id]!.exactMinor == 0);
      if (needsSeed && amountMinor >= 0 && amountMinor <= maxSplitTotal) {
        try {
          final allocation = SplitAllocator.allocate(amountMinor, <Weight>[
            for (final id in selectedIds) Weight(userId: id, weight: 1),
          ]);
          nextParticipants = <String, ExpenseParticipantInput>{
            for (final entry in participants.entries)
              entry.key: entry.value.selected
                  ? entry.value.copyWith(exactMinor: allocation[entry.key] ?? 0)
                  : entry.value,
          };
        } on InvalidSplit {
          nextParticipants = participants;
        }
      }
    }
    return ExpenseDraft(
      id: id,
      groupId: groupId,
      title: title,
      amountMinor: amountMinor,
      category: category,
      date: date,
      notes: notes,
      payers: payers,
      splitMode: mode,
      participants: Map<String, ExpenseParticipantInput>.unmodifiable(
        nextParticipants,
      ),
      multi: multi,
      editId: editId,
      baseVersion: baseVersion,
    );
  }

  /// Returns a copy with [userId]'s participant inputs updated.
  ExpenseDraft withParticipant(
    String userId, {
    bool? selected,
    int? percentBps,
    int? shares,
    int? exactMinor,
  }) {
    final existing = participants[userId] ?? const ExpenseParticipantInput();
    final nextParticipants =
        Map<String, ExpenseParticipantInput>.of(participants)
          ..[userId] = existing.copyWith(
            selected: selected,
            percentBps: percentBps,
            shares: shares,
            exactMinor: exactMinor,
          );
    return ExpenseDraft(
      id: id,
      groupId: groupId,
      title: title,
      amountMinor: amountMinor,
      category: category,
      date: date,
      notes: notes,
      payers: payers,
      splitMode: splitMode,
      participants: Map<String, ExpenseParticipantInput>.unmodifiable(
        nextParticipants,
      ),
      multi: multi,
      editId: editId,
      baseVersion: baseVersion,
    );
  }

  /// Toggles whether [userId] participates in the split.
  ExpenseDraft toggleParticipant(String userId) {
    final existing = participants[userId];
    return withParticipant(userId, selected: !(existing?.selected ?? false));
  }

  /// Validates fields, split inputs and payer amounts.
  ExpenseDraftValidation validate() {
    final trimmedTitle = title.trim();
    ExpenseDraftError? titleError;
    if (trimmedTitle.isEmpty) {
      titleError = ExpenseDraftError.titleRequired;
    } else if (trimmedTitle.runes.length > 200) {
      titleError = ExpenseDraftError.titleTooLong;
    }

    ExpenseDraftError? amountError;
    if (amountMinor < 1) {
      amountError = ExpenseDraftError.amountRequired;
    } else if (amountMinor > maxSplitTotal) {
      amountError = ExpenseDraftError.amountTooLarge;
    }

    final notesError = notes != null && notes!.runes.length > 2000
        ? ExpenseDraftError.notesTooLong
        : null;
    final dateError = _isValidExpenseDate(date)
        ? null
        : ExpenseDraftError.dateInvalid;
    final categoryError = expenseCategories.contains(category)
        ? null
        : ExpenseDraftError.categoryInvalid;

    final selectedEntries = participants.entries
        .where((entry) => entry.value.selected)
        .toList();
    final selectedIds = selectedEntries.map((entry) => entry.key).toList();
    var splitError = selectedIds.isEmpty
        ? ExpenseDraftError.noParticipants
        : null;
    var splitDelta = 0;
    Map<String, int> allocations;

    switch (splitMode) {
      case SplitMode.equal:
        allocations = _allocatePreview(selectedEntries, (entry) => 1);
      case SplitMode.exact:
        allocations = <String, int>{
          for (final entry in selectedEntries)
            entry.key: entry.value.exactMinor,
        };
        var sum = 0;
        for (final entry in selectedEntries) {
          if (entry.value.exactMinor < 0) {
            splitError ??= ExpenseDraftError.splitValueInvalid;
          }
          sum += entry.value.exactMinor;
        }
        splitDelta = sum - amountMinor;
        if (splitError == null && splitDelta != 0) {
          splitError = ExpenseDraftError.exactMismatch;
        }
      case SplitMode.percent:
        var sum = 0;
        var invalid = false;
        for (final entry in selectedEntries) {
          final value = entry.value.percentBps;
          if (value < 0 || value > maxSplitPercent) {
            invalid = true;
          }
          sum += value;
        }
        splitDelta = sum - maxSplitPercent;
        allocations = _allocatePreview(
          selectedEntries,
          (entry) => entry.value.percentBps,
        );
        if (splitError == null) {
          if (invalid) {
            splitError = ExpenseDraftError.splitValueInvalid;
          } else if (sum != maxSplitPercent) {
            splitError = ExpenseDraftError.percentSum;
          }
        }
      case SplitMode.shares:
        var sum = 0;
        var invalid = false;
        for (final entry in selectedEntries) {
          final value = entry.value.shares;
          if (value < 0 || value > maxSplitWeight) {
            invalid = true;
          }
          sum += value;
        }
        allocations = _allocatePreview(
          selectedEntries,
          (entry) => entry.value.shares,
        );
        if (splitError == null) {
          if (invalid) {
            splitError = ExpenseDraftError.splitValueInvalid;
          } else if (sum <= 0) {
            splitError = ExpenseDraftError.sharesZero;
          }
        }
    }

    final positivePayers = <String, int>{
      for (final entry in payers.entries)
        if (entry.value > 0) entry.key: entry.value,
    };
    final payerSum = payers.values.fold<int>(0, (sum, value) => sum + value);
    final payerDelta = payerSum - amountMinor;
    ExpenseDraftError? payerError;
    if (payers.values.any((value) => value < 0)) {
      payerError = ExpenseDraftError.payerInvalid;
    } else if (!multi && positivePayers.length > 1) {
      payerError = ExpenseDraftError.payerInvalid;
    } else if (payerSum != amountMinor) {
      payerError = ExpenseDraftError.payerSum;
    }

    return ExpenseDraftValidation(
      titleError: titleError,
      amountError: amountError,
      notesError: notesError,
      dateError: dateError,
      categoryError: categoryError,
      splitError: splitError,
      splitDelta: splitDelta,
      payerError: payerError,
      payerDelta: payerDelta,
      allocations: Map<String, int>.unmodifiable(allocations),
      positivePayers: Map<String, int>.unmodifiable(positivePayers),
    );
  }

  /// Maps this draft to a create request for MutationWriter.
  CreateExpenseRequest toCreateRequest() {
    final validation = validate();
    if (!validation.isValid) {
      throw StateError('Invalid expense draft');
    }
    return CreateExpenseRequest(
      id: id,
      groupId: groupId,
      description: title.trim(),
      amountMinor: amountMinor,
      category: category,
      expenseDate: date,
      splitMode: splitMode.name,
      payers: _payerInputs(validation),
      splits: _splitInputs(validation),
      notes: _normalizedNotes(),
    );
  }

  /// Maps this draft to a version-gated update request for MutationWriter.
  UpdateExpenseRequest toUpdateRequest(int baseVersion) {
    final validation = validate();
    if (!validation.isValid) {
      throw StateError('Invalid expense draft');
    }
    return UpdateExpenseRequest(
      groupId: groupId,
      description: title.trim(),
      amountMinor: amountMinor,
      category: category,
      expenseDate: date,
      splitMode: splitMode.name,
      payers: _payerInputs(validation),
      splits: _splitInputs(validation),
      baseVersion: baseVersion,
      notes: _normalizedNotes(),
    );
  }

  List<ExpensePayerInput> _payerInputs(ExpenseDraftValidation validation) {
    final ids = validation.positivePayers.keys.toList()..sort();
    return <ExpensePayerInput>[
      for (final userId in ids)
        ExpensePayerInput(
          userId: userId,
          amountMinor: validation.positivePayers[userId]!,
        ),
    ];
  }

  List<ExpenseSplitInput> _splitInputs(ExpenseDraftValidation validation) {
    final selectedIds =
        participants.entries
            .where((entry) => entry.value.selected)
            .map((entry) => entry.key)
            .toList()
          ..sort();
    final inputs = <SplitInput>[
      for (final userId in selectedIds)
        SplitInput(
          userId: userId,
          amountMinor: validation.allocations[userId] ?? 0,
          inputValue: switch (splitMode) {
            SplitMode.percent => participants[userId]!.percentBps,
            SplitMode.shares => participants[userId]!.shares,
            SplitMode.equal || SplitMode.exact => null,
          },
        ),
    ];
    final canonical = SplitAllocator.canonicalSplit(
      splitMode,
      amountMinor,
      inputs,
    );
    return <ExpenseSplitInput>[
      for (final userId in selectedIds)
        ExpenseSplitInput(
          userId: userId,
          amountMinor: canonical[userId]!,
          inputValue: switch (splitMode) {
            SplitMode.percent => participants[userId]!.percentBps,
            SplitMode.shares => participants[userId]!.shares,
            SplitMode.equal || SplitMode.exact => null,
          },
        ),
    ];
  }

  String? _normalizedNotes() {
    final trimmed = notes?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return null;
    }
    return trimmed;
  }

  Map<String, int> _allocatePreview(
    List<MapEntry<String, ExpenseParticipantInput>> selected,
    int Function(MapEntry<String, ExpenseParticipantInput>) weightOf,
  ) {
    final weights = <Weight>[
      for (final entry in selected)
        Weight(userId: entry.key, weight: weightOf(entry)),
    ];
    if (weights.isEmpty ||
        amountMinor < 0 ||
        amountMinor > maxSplitTotal ||
        !weights.any((weight) => weight.weight > 0)) {
      return <String, int>{for (final entry in selected) entry.key: 0};
    }
    try {
      return SplitAllocator.allocate(amountMinor, weights);
    } on InvalidSplit {
      return <String, int>{for (final entry in selected) entry.key: 0};
    }
  }
}

ExpenseParticipantInput _participantFromExpense({
  required String userId,
  required SplitMode mode,
  required Map<String, int> splits,
  required Map<String, int?> splitInputValues,
}) {
  final hasSplit = splits.containsKey(userId);
  final input = splitInputValues[userId];
  switch (mode) {
    case SplitMode.equal:
      return ExpenseParticipantInput(selected: hasSplit);
    case SplitMode.percent:
      return ExpenseParticipantInput(
        selected: hasSplit,
        percentBps: hasSplit ? (input ?? 0) : 0,
      );
    case SplitMode.shares:
      return ExpenseParticipantInput(
        selected: hasSplit,
        shares: hasSplit ? (input ?? 1) : 1,
      );
    case SplitMode.exact:
      return ExpenseParticipantInput(
        selected: hasSplit,
        exactMinor: hasSplit ? (splits[userId] ?? 0) : 0,
      );
  }
}

SplitMode _parseSplitMode(String raw) {
  for (final mode in SplitMode.values) {
    if (mode.name == raw) {
      return mode;
    }
  }
  return SplitMode.equal;
}

/// Formats [value] as a local `YYYY-MM-DD` calendar date.
String formatExpenseDate(DateTime value) {
  final local = value.toLocal();
  final year = local.year.toString().padLeft(4, '0');
  final month = local.month.toString().padLeft(2, '0');
  final day = local.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}

bool _isValidExpenseDate(String raw) {
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(raw)) {
    return false;
  }
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) {
    return false;
  }
  return formatExpenseDate(parsed) == raw;
}
