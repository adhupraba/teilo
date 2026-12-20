import 'package:freezed_annotation/freezed_annotation.dart';

part 'expenses.freezed.dart';
part 'expenses.g.dart';

/// Payer contribution on an expense.
@freezed
abstract class ExpensePayer with _$ExpensePayer {
  /// Creates an expense payer.
  const factory({
    @JsonKey(name: 'user_id') required String userId,
    @JsonKey(name: 'amount_minor') required int amountMinor,
  }) = _ExpensePayer;

  /// Parses an expense payer from JSON.
  factory fromJson(Map<String, dynamic> json) => _$ExpensePayerFromJson(json);
}

/// Payer input on a create or update expense request.
@freezed
abstract class ExpensePayerInput with _$ExpensePayerInput {
  /// Creates an expense payer input.
  const factory({
    @JsonKey(name: 'user_id') required String userId,
    @JsonKey(name: 'amount_minor') required int amountMinor,
  }) = _ExpensePayerInput;

  /// Parses an expense payer input from JSON.
  factory fromJson(Map<String, dynamic> json) =>
      _$ExpensePayerInputFromJson(json);
}

/// Allocated share on an expense.
@freezed
abstract class ExpenseSplit with _$ExpenseSplit {
  /// Creates an expense split.
  const factory({
    @JsonKey(name: 'user_id') required String userId,
    @JsonKey(name: 'amount_minor') required int amountMinor,
    @JsonKey(name: 'input_value') required int? inputValue,
  }) = _ExpenseSplit;

  /// Parses an expense split from JSON.
  factory fromJson(Map<String, dynamic> json) => _$ExpenseSplitFromJson(json);
}

/// Split input on a create or update expense request.
@freezed
abstract class ExpenseSplitInput with _$ExpenseSplitInput {
  /// Creates an expense split input.
  const factory({
    @JsonKey(name: 'user_id') required String userId,
    @JsonKey(name: 'amount_minor') required int amountMinor,
    @JsonKey(name: 'input_value', includeIfNull: false) int? inputValue,
  }) = _ExpenseSplitInput;

  /// Parses an expense split input from JSON.
  factory fromJson(Map<String, dynamic> json) =>
      _$ExpenseSplitInputFromJson(json);
}

/// Synced expense with its payers and allocated splits.
@freezed
abstract class Expense with _$Expense {
  /// Creates an expense.
  const factory({
    required String id,
    @JsonKey(name: 'group_id') required String groupId,
    required String description,
    @JsonKey(name: 'amount_minor') required int amountMinor,
    required String currency,
    required String category,
    @JsonKey(name: 'expense_date') required String expenseDate,
    required String? notes,
    @JsonKey(name: 'split_mode') required String splitMode,
    @JsonKey(name: 'created_by') required String createdBy,
    required int version,
    @JsonKey(name: 'created_at') required DateTime createdAt,
    @JsonKey(name: 'updated_at') required DateTime updatedAt,
    required List<ExpensePayer> payers,
    required List<ExpenseSplit> splits,
  }) = _Expense;

  /// Parses an expense from JSON.
  factory fromJson(Map<String, dynamic> json) => _$ExpenseFromJson(json);
}

/// Request body for creating an expense.
@freezed
abstract class CreateExpenseRequest with _$CreateExpenseRequest {
  /// Creates a create-expense request.
  const factory({
    required String id,
    @JsonKey(name: 'group_id') required String groupId,
    required String description,
    @JsonKey(name: 'amount_minor') required int amountMinor,
    required String category,
    @JsonKey(name: 'expense_date') required String expenseDate,
    @JsonKey(name: 'split_mode') required String splitMode,
    required List<ExpensePayerInput> payers,
    required List<ExpenseSplitInput> splits,
    String? notes,
  }) = _CreateExpenseRequest;

  /// Parses a create-expense request from JSON.
  factory fromJson(Map<String, dynamic> json) =>
      _$CreateExpenseRequestFromJson(json);
}

/// Request body for replacing an expense with a version check.
@freezed
abstract class UpdateExpenseRequest with _$UpdateExpenseRequest {
  /// Creates an update-expense request.
  const factory({
    @JsonKey(name: 'group_id') required String groupId,
    required String description,
    @JsonKey(name: 'amount_minor') required int amountMinor,
    required String category,
    @JsonKey(name: 'expense_date') required String expenseDate,
    @JsonKey(name: 'split_mode') required String splitMode,
    required List<ExpensePayerInput> payers,
    required List<ExpenseSplitInput> splits,
    @JsonKey(name: 'base_version') required int baseVersion,
    String? notes,
  }) = _UpdateExpenseRequest;

  /// Parses an update-expense request from JSON.
  factory fromJson(Map<String, dynamic> json) =>
      _$UpdateExpenseRequestFromJson(json);
}

/// Recorded payment between two active group members.
@freezed
abstract class Settlement with _$Settlement {
  /// Creates a settlement.
  const factory({
    required String id,
    @JsonKey(name: 'group_id') required String groupId,
    @JsonKey(name: 'from_user_id') required String fromUserId,
    @JsonKey(name: 'to_user_id') required String toUserId,
    @JsonKey(name: 'amount_minor') required int amountMinor,
    required String currency,
    @JsonKey(name: 'settlement_date') required String settlementDate,
    required String? note,
    @JsonKey(name: 'created_by') required String createdBy,
    required int version,
    @JsonKey(name: 'created_at') required DateTime createdAt,
    @JsonKey(name: 'updated_at') required DateTime updatedAt,
  }) = _Settlement;

  /// Parses a settlement from JSON.
  factory fromJson(Map<String, dynamic> json) => _$SettlementFromJson(json);
}

/// Request body for recording a settlement.
@freezed
abstract class CreateSettlementRequest with _$CreateSettlementRequest {
  /// Creates a create-settlement request.
  const factory({
    required String id,
    @JsonKey(name: 'group_id') required String groupId,
    @JsonKey(name: 'from_user_id') required String fromUserId,
    @JsonKey(name: 'to_user_id') required String toUserId,
    @JsonKey(name: 'amount_minor') required int amountMinor,
    @JsonKey(name: 'settlement_date') required String settlementDate,
    String? note,
  }) = _CreateSettlementRequest;

  /// Parses a create-settlement request from JSON.
  factory fromJson(Map<String, dynamic> json) =>
      _$CreateSettlementRequestFromJson(json);
}

/// Request body for replacing a settlement with a version check.
@freezed
abstract class UpdateSettlementRequest with _$UpdateSettlementRequest {
  /// Creates an update-settlement request.
  const factory({
    @JsonKey(name: 'group_id') required String groupId,
    @JsonKey(name: 'from_user_id') required String fromUserId,
    @JsonKey(name: 'to_user_id') required String toUserId,
    @JsonKey(name: 'amount_minor') required int amountMinor,
    @JsonKey(name: 'settlement_date') required String settlementDate,
    @JsonKey(name: 'base_version') required int baseVersion,
    String? note,
  }) = _UpdateSettlementRequest;

  /// Parses an update-settlement request from JSON.
  factory fromJson(Map<String, dynamic> json) =>
      _$UpdateSettlementRequestFromJson(json);
}

/// Plain-text comment on an expense.
@freezed
abstract class Comment with _$Comment {
  /// Creates a comment.
  const factory({
    required String id,
    @JsonKey(name: 'group_id') required String groupId,
    @JsonKey(name: 'expense_id') required String expenseId,
    @JsonKey(name: 'author_id') required String authorId,
    required String body,
    required int version,
    @JsonKey(name: 'created_at') required DateTime createdAt,
    @JsonKey(name: 'updated_at') required DateTime updatedAt,
  }) = _Comment;

  /// Parses a comment from JSON.
  factory fromJson(Map<String, dynamic> json) => _$CommentFromJson(json);
}

/// Request body for creating an expense comment.
@freezed
abstract class CreateCommentRequest with _$CreateCommentRequest {
  /// Creates a create-comment request.
  const factory({required String id, required String body}) =
      _CreateCommentRequest;

  /// Parses a create-comment request from JSON.
  factory fromJson(Map<String, dynamic> json) =>
      _$CreateCommentRequestFromJson(json);
}

/// Request body for editing an expense comment.
@freezed
abstract class UpdateCommentRequest with _$UpdateCommentRequest {
  /// Creates an update-comment request.
  const factory({
    required String body,
    @JsonKey(name: 'base_version') required int baseVersion,
  }) = _UpdateCommentRequest;

  /// Parses an update-comment request from JSON.
  factory fromJson(Map<String, dynamic> json) =>
      _$UpdateCommentRequestFromJson(json);
}
