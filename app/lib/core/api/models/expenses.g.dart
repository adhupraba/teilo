// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'expenses.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_ExpensePayer _$ExpensePayerFromJson(Map<String, dynamic> json) =>
    _ExpensePayer(
      userId: json['user_id'] as String,
      amountMinor: (json['amount_minor'] as num).toInt(),
    );

Map<String, dynamic> _$ExpensePayerToJson(_ExpensePayer instance) =>
    <String, dynamic>{
      'user_id': instance.userId,
      'amount_minor': instance.amountMinor,
    };

_ExpensePayerInput _$ExpensePayerInputFromJson(Map<String, dynamic> json) =>
    _ExpensePayerInput(
      userId: json['user_id'] as String,
      amountMinor: (json['amount_minor'] as num).toInt(),
    );

Map<String, dynamic> _$ExpensePayerInputToJson(_ExpensePayerInput instance) =>
    <String, dynamic>{
      'user_id': instance.userId,
      'amount_minor': instance.amountMinor,
    };

_ExpenseSplit _$ExpenseSplitFromJson(Map<String, dynamic> json) =>
    _ExpenseSplit(
      userId: json['user_id'] as String,
      amountMinor: (json['amount_minor'] as num).toInt(),
      inputValue: (json['input_value'] as num?)?.toInt(),
    );

Map<String, dynamic> _$ExpenseSplitToJson(_ExpenseSplit instance) =>
    <String, dynamic>{
      'user_id': instance.userId,
      'amount_minor': instance.amountMinor,
      'input_value': instance.inputValue,
    };

_ExpenseSplitInput _$ExpenseSplitInputFromJson(Map<String, dynamic> json) =>
    _ExpenseSplitInput(
      userId: json['user_id'] as String,
      amountMinor: (json['amount_minor'] as num).toInt(),
      inputValue: (json['input_value'] as num?)?.toInt(),
    );

Map<String, dynamic> _$ExpenseSplitInputToJson(_ExpenseSplitInput instance) =>
    <String, dynamic>{
      'user_id': instance.userId,
      'amount_minor': instance.amountMinor,
      'input_value': ?instance.inputValue,
    };

_Expense _$ExpenseFromJson(Map<String, dynamic> json) => _Expense(
  id: json['id'] as String,
  groupId: json['group_id'] as String,
  description: json['description'] as String,
  amountMinor: (json['amount_minor'] as num).toInt(),
  currency: json['currency'] as String,
  category: json['category'] as String,
  expenseDate: json['expense_date'] as String,
  notes: json['notes'] as String?,
  splitMode: json['split_mode'] as String,
  createdBy: json['created_by'] as String,
  version: (json['version'] as num).toInt(),
  createdAt: DateTime.parse(json['created_at'] as String),
  updatedAt: DateTime.parse(json['updated_at'] as String),
  payers: (json['payers'] as List<dynamic>)
      .map((e) => ExpensePayer.fromJson(e as Map<String, dynamic>))
      .toList(),
  splits: (json['splits'] as List<dynamic>)
      .map((e) => ExpenseSplit.fromJson(e as Map<String, dynamic>))
      .toList(),
);

Map<String, dynamic> _$ExpenseToJson(_Expense instance) => <String, dynamic>{
  'id': instance.id,
  'group_id': instance.groupId,
  'description': instance.description,
  'amount_minor': instance.amountMinor,
  'currency': instance.currency,
  'category': instance.category,
  'expense_date': instance.expenseDate,
  'notes': instance.notes,
  'split_mode': instance.splitMode,
  'created_by': instance.createdBy,
  'version': instance.version,
  'created_at': instance.createdAt.toIso8601String(),
  'updated_at': instance.updatedAt.toIso8601String(),
  'payers': instance.payers.map((e) => e.toJson()).toList(),
  'splits': instance.splits.map((e) => e.toJson()).toList(),
};

_CreateExpenseRequest _$CreateExpenseRequestFromJson(
  Map<String, dynamic> json,
) => _CreateExpenseRequest(
  id: json['id'] as String,
  groupId: json['group_id'] as String,
  description: json['description'] as String,
  amountMinor: (json['amount_minor'] as num).toInt(),
  category: json['category'] as String,
  expenseDate: json['expense_date'] as String,
  splitMode: json['split_mode'] as String,
  payers: (json['payers'] as List<dynamic>)
      .map((e) => ExpensePayerInput.fromJson(e as Map<String, dynamic>))
      .toList(),
  splits: (json['splits'] as List<dynamic>)
      .map((e) => ExpenseSplitInput.fromJson(e as Map<String, dynamic>))
      .toList(),
  notes: json['notes'] as String?,
);

Map<String, dynamic> _$CreateExpenseRequestToJson(
  _CreateExpenseRequest instance,
) => <String, dynamic>{
  'id': instance.id,
  'group_id': instance.groupId,
  'description': instance.description,
  'amount_minor': instance.amountMinor,
  'category': instance.category,
  'expense_date': instance.expenseDate,
  'split_mode': instance.splitMode,
  'payers': instance.payers.map((e) => e.toJson()).toList(),
  'splits': instance.splits.map((e) => e.toJson()).toList(),
  'notes': instance.notes,
};

_UpdateExpenseRequest _$UpdateExpenseRequestFromJson(
  Map<String, dynamic> json,
) => _UpdateExpenseRequest(
  groupId: json['group_id'] as String,
  description: json['description'] as String,
  amountMinor: (json['amount_minor'] as num).toInt(),
  category: json['category'] as String,
  expenseDate: json['expense_date'] as String,
  splitMode: json['split_mode'] as String,
  payers: (json['payers'] as List<dynamic>)
      .map((e) => ExpensePayerInput.fromJson(e as Map<String, dynamic>))
      .toList(),
  splits: (json['splits'] as List<dynamic>)
      .map((e) => ExpenseSplitInput.fromJson(e as Map<String, dynamic>))
      .toList(),
  baseVersion: (json['base_version'] as num).toInt(),
  notes: json['notes'] as String?,
);

Map<String, dynamic> _$UpdateExpenseRequestToJson(
  _UpdateExpenseRequest instance,
) => <String, dynamic>{
  'group_id': instance.groupId,
  'description': instance.description,
  'amount_minor': instance.amountMinor,
  'category': instance.category,
  'expense_date': instance.expenseDate,
  'split_mode': instance.splitMode,
  'payers': instance.payers.map((e) => e.toJson()).toList(),
  'splits': instance.splits.map((e) => e.toJson()).toList(),
  'base_version': instance.baseVersion,
  'notes': instance.notes,
};

_Settlement _$SettlementFromJson(Map<String, dynamic> json) => _Settlement(
  id: json['id'] as String,
  groupId: json['group_id'] as String,
  fromUserId: json['from_user_id'] as String,
  toUserId: json['to_user_id'] as String,
  amountMinor: (json['amount_minor'] as num).toInt(),
  currency: json['currency'] as String,
  settlementDate: json['settlement_date'] as String,
  note: json['note'] as String?,
  createdBy: json['created_by'] as String,
  version: (json['version'] as num).toInt(),
  createdAt: DateTime.parse(json['created_at'] as String),
  updatedAt: DateTime.parse(json['updated_at'] as String),
);

Map<String, dynamic> _$SettlementToJson(_Settlement instance) =>
    <String, dynamic>{
      'id': instance.id,
      'group_id': instance.groupId,
      'from_user_id': instance.fromUserId,
      'to_user_id': instance.toUserId,
      'amount_minor': instance.amountMinor,
      'currency': instance.currency,
      'settlement_date': instance.settlementDate,
      'note': instance.note,
      'created_by': instance.createdBy,
      'version': instance.version,
      'created_at': instance.createdAt.toIso8601String(),
      'updated_at': instance.updatedAt.toIso8601String(),
    };

_CreateSettlementRequest _$CreateSettlementRequestFromJson(
  Map<String, dynamic> json,
) => _CreateSettlementRequest(
  id: json['id'] as String,
  groupId: json['group_id'] as String,
  fromUserId: json['from_user_id'] as String,
  toUserId: json['to_user_id'] as String,
  amountMinor: (json['amount_minor'] as num).toInt(),
  settlementDate: json['settlement_date'] as String,
  note: json['note'] as String?,
);

Map<String, dynamic> _$CreateSettlementRequestToJson(
  _CreateSettlementRequest instance,
) => <String, dynamic>{
  'id': instance.id,
  'group_id': instance.groupId,
  'from_user_id': instance.fromUserId,
  'to_user_id': instance.toUserId,
  'amount_minor': instance.amountMinor,
  'settlement_date': instance.settlementDate,
  'note': instance.note,
};

_UpdateSettlementRequest _$UpdateSettlementRequestFromJson(
  Map<String, dynamic> json,
) => _UpdateSettlementRequest(
  groupId: json['group_id'] as String,
  fromUserId: json['from_user_id'] as String,
  toUserId: json['to_user_id'] as String,
  amountMinor: (json['amount_minor'] as num).toInt(),
  settlementDate: json['settlement_date'] as String,
  baseVersion: (json['base_version'] as num).toInt(),
  note: json['note'] as String?,
);

Map<String, dynamic> _$UpdateSettlementRequestToJson(
  _UpdateSettlementRequest instance,
) => <String, dynamic>{
  'group_id': instance.groupId,
  'from_user_id': instance.fromUserId,
  'to_user_id': instance.toUserId,
  'amount_minor': instance.amountMinor,
  'settlement_date': instance.settlementDate,
  'base_version': instance.baseVersion,
  'note': instance.note,
};

_Comment _$CommentFromJson(Map<String, dynamic> json) => _Comment(
  id: json['id'] as String,
  groupId: json['group_id'] as String,
  expenseId: json['expense_id'] as String,
  authorId: json['author_id'] as String,
  body: json['body'] as String,
  version: (json['version'] as num).toInt(),
  createdAt: DateTime.parse(json['created_at'] as String),
  updatedAt: DateTime.parse(json['updated_at'] as String),
);

Map<String, dynamic> _$CommentToJson(_Comment instance) => <String, dynamic>{
  'id': instance.id,
  'group_id': instance.groupId,
  'expense_id': instance.expenseId,
  'author_id': instance.authorId,
  'body': instance.body,
  'version': instance.version,
  'created_at': instance.createdAt.toIso8601String(),
  'updated_at': instance.updatedAt.toIso8601String(),
};

_CreateCommentRequest _$CreateCommentRequestFromJson(
  Map<String, dynamic> json,
) => _CreateCommentRequest(
  id: json['id'] as String,
  body: json['body'] as String,
);

Map<String, dynamic> _$CreateCommentRequestToJson(
  _CreateCommentRequest instance,
) => <String, dynamic>{'id': instance.id, 'body': instance.body};

_UpdateCommentRequest _$UpdateCommentRequestFromJson(
  Map<String, dynamic> json,
) => _UpdateCommentRequest(
  body: json['body'] as String,
  baseVersion: (json['base_version'] as num).toInt(),
);

Map<String, dynamic> _$UpdateCommentRequestToJson(
  _UpdateCommentRequest instance,
) => <String, dynamic>{
  'body': instance.body,
  'base_version': instance.baseVersion,
};
