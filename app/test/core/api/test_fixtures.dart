/// Shared synthetic JSON fixtures for API DTO and client tests.
library;

const Map<String, dynamic> notificationPrefsJson = {
  'expense_added': true,
  'expense_updated': true,
  'expense_deleted': false,
  'settlement_recorded': true,
  'comment_added': true,
  'member_joined': false,
};

const Map<String, dynamic> profileJson = {
  'id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f',
  'email': 'ava@example.com',
  'display_name': 'Ava',
  'avatar_color': 2,
  'locale': 'en',
  'notification_prefs': notificationPrefsJson,
  'version': 3,
  'created_at': '2026-01-02T03:04:05.000Z',
  'updated_at': '2026-01-03T03:04:05.000Z',
};

const Map<String, dynamic> publicProfileJson = {
  'id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e2f',
  'display_name': 'Ben',
  'avatar_color': 1,
  'locale': 'en',
  'version': 2,
  'created_at': '2026-01-02T03:04:05.000Z',
  'updated_at': '2026-01-03T03:04:05.000Z',
};

const Map<String, dynamic> groupJson = {
  'id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e3f',
  'name': 'Lisbon Trip',
  'currency': 'EUR',
  'icon': 'plane',
  'color': 2,
  'simplify_debts': true,
  'created_by': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f',
  'version': 4,
  'created_at': '2026-01-02T03:04:05.000Z',
  'updated_at': '2026-01-03T03:04:05.000Z',
};

const Map<String, dynamic> groupMemberJson = {
  'group_id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e3f',
  'user_id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f',
  'role': 'owner',
  'muted': false,
  'joined_at': '2026-01-02T03:04:05.000Z',
  'left_at': null,
  'version': 1,
  'updated_at': '2026-01-03T03:04:05.000Z',
};

const Map<String, dynamic> groupWithMembershipsJson = {
  ...groupJson,
  'memberships': [groupMemberJson],
};

const Map<String, dynamic> expensePayerJson = {
  'user_id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f',
  'amount_minor': 2500,
};

const Map<String, dynamic> expenseSplitJson = {
  'user_id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f',
  'amount_minor': 1250,
  'input_value': 500000,
};

const Map<String, dynamic> expenseJson = {
  'id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e4f',
  'group_id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e3f',
  'description': 'Dinner',
  'amount_minor': 2500,
  'currency': 'EUR',
  'category': 'food_drink',
  'expense_date': '2026-01-05',
  'notes': null,
  'split_mode': 'equal',
  'created_by': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f',
  'version': 1,
  'created_at': '2026-01-02T03:04:05.000Z',
  'updated_at': '2026-01-03T03:04:05.000Z',
  'payers': [expensePayerJson],
  'splits': [expenseSplitJson],
};

const Map<String, dynamic> settlementJson = {
  'id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e5f',
  'group_id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e3f',
  'from_user_id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f',
  'to_user_id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e2f',
  'amount_minor': 1250,
  'currency': 'EUR',
  'settlement_date': '2026-01-06',
  'note': null,
  'created_by': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f',
  'version': 1,
  'created_at': '2026-01-02T03:04:05.000Z',
  'updated_at': '2026-01-03T03:04:05.000Z',
};

const Map<String, dynamic> commentJson = {
  'id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e6f',
  'group_id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e3f',
  'expense_id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e4f',
  'author_id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f',
  'body': 'Split evenly?',
  'version': 1,
  'created_at': '2026-01-02T03:04:05.000Z',
  'updated_at': '2026-01-03T03:04:05.000Z',
};

const Map<String, dynamic> activityJson = {
  'id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e7f',
  'group_id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e3f',
  'type': 'expense_added',
  'actor_id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f',
  'expense_id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e4f',
  'settlement_id': null,
  'comment_id': null,
  'payload': {'split_mode': 'equal'},
  'created_at': '2026-01-02T03:04:05.000Z',
};

const Map<String, dynamic> deviceJson = {
  'id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e8f',
  'user_id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f',
  'platform': 'ios',
  'push_token': 'synthetic-push-token',
  'created_at': '2026-01-02T03:04:05.000Z',
  'updated_at': '2026-01-03T03:04:05.000Z',
};

const Map<String, dynamic> deletedEntityJson = {
  'id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e4f',
  'deleted': true,
  'version': 2,
};

const Map<String, dynamic> invitePreviewJson = {
  'group_id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e3f',
  'group_name': 'Lisbon Trip',
  'inviter': publicProfileJson,
  'members': [publicProfileJson],
  'member_count': 2,
  'currency': 'EUR',
};

const Map<String, dynamic> inviteListItemJson = {
  'id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e9f',
  'expires_at': '2026-01-09T03:04:05.000Z',
  'max_uses': 5,
  'uses': 1,
  'created_at': '2026-01-02T03:04:05.000Z',
};

const Map<String, dynamic> inviteListResponseJson = {
  'invites': [inviteListItemJson],
};

const Map<String, dynamic> inviteCreateResponseJson = {
  'id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e9f',
  'token': 'synthetic-invite-token',
  'url': 'https://teilo.example.com/join/synthetic-invite-token',
  'expires_at': '2026-01-09T03:04:05.000Z',
  'max_uses': 5,
  'uses': 0,
};

const Map<String, dynamic> inviteAcceptResponseJson = {
  'group_id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e3f',
  'membership': groupMemberJson,
};

const Map<String, dynamic> syncChangeJson = {
  'seq': 42,
  'type': 'expense',
  'id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e4f',
  'group_id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e3f',
  'op': 'upsert',
  'version': 1,
  'data': expenseJson,
};

const Map<String, dynamic> syncPullResponseJson = {
  'cursor': 42,
  'has_more': false,
  'changes': [syncChangeJson],
};

const Map<String, dynamic> bootstrapResponseJson = {
  'cursor': 42,
  'me': profileJson,
  'groups': [groupWithMembershipsJson],
  'profiles': [publicProfileJson],
  'expenses': [expenseJson],
  'settlements': [settlementJson],
  'comments': [commentJson],
  'activity': [activityJson],
};

const Map<String, dynamic> snapshotResponseJson = {
  'cursor': 42,
  'group': groupWithMembershipsJson,
  'profiles': [publicProfileJson],
  'expenses': [expenseJson],
  'settlements': [settlementJson],
  'comments': [commentJson],
  'activity': [activityJson],
};

const Map<String, dynamic> activityListResponseJson = {
  'items': [activityJson],
  'next_before': null,
};

const Map<String, dynamic> updateMeRequestJson = {
  'display_name': 'Ava',
  'avatar_color': 2,
  'locale': 'en',
  'notification_prefs': notificationPrefsJson,
  'base_version': 3,
};

const Map<String, dynamic> createGroupRequestJson = {
  'id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e3f',
  'name': 'Lisbon Trip',
  'currency': 'EUR',
  'icon': 'plane',
  'color': 2,
  'simplify_debts': true,
};

const Map<String, dynamic> updateGroupRequestJson = {
  'name': 'Lisbon Trip',
  'currency': 'EUR',
  'icon': 'plane',
  'color': 2,
  'simplify_debts': true,
  'base_version': 4,
};

const Map<String, dynamic> expensePayerInputJson = {
  'user_id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f',
  'amount_minor': 2500,
};

const Map<String, dynamic> expenseSplitInputJson = {
  'user_id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f',
  'amount_minor': 1250,
};

const Map<String, dynamic> createExpenseRequestJson = {
  'id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e4f',
  'group_id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e3f',
  'description': 'Dinner',
  'amount_minor': 2500,
  'category': 'food_drink',
  'expense_date': '2026-01-05',
  'notes': null,
  'split_mode': 'equal',
  'payers': [expensePayerInputJson],
  'splits': [expenseSplitInputJson],
};

const Map<String, dynamic> updateExpenseRequestJson = {
  'group_id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e3f',
  'description': 'Dinner',
  'amount_minor': 2600,
  'category': 'food_drink',
  'expense_date': '2026-01-05',
  'notes': null,
  'split_mode': 'equal',
  'payers': [expensePayerInputJson],
  'splits': [expenseSplitInputJson],
  'base_version': 1,
};

const Map<String, dynamic> createSettlementRequestJson = {
  'id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e5f',
  'group_id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e3f',
  'from_user_id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f',
  'to_user_id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e2f',
  'amount_minor': 1250,
  'settlement_date': '2026-01-06',
  'note': null,
};

const Map<String, dynamic> updateSettlementRequestJson = {
  'group_id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e3f',
  'from_user_id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f',
  'to_user_id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e2f',
  'amount_minor': 1300,
  'settlement_date': '2026-01-07',
  'note': null,
  'base_version': 1,
};

const Map<String, dynamic> createCommentRequestJson = {
  'id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e6f',
  'body': 'Split evenly?',
};

const Map<String, dynamic> updateCommentRequestJson = {
  'body': 'Split evenly?',
  'base_version': 1,
};

const Map<String, dynamic> addGroupMemberRequestJson = {
  'user_id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e2f',
};

const Map<String, dynamic> updateMyMembershipRequestJson = {'muted': true};

const Map<String, dynamic> registerDeviceRequestJson = {
  'platform': 'ios',
  'push_token': 'synthetic-push-token',
};

const Map<String, dynamic> inviteCreateRequestJson = {
  'expires_in_days': 7,
  'max_uses': 5,
};

const Map<String, dynamic> problemJson = {
  'type': 'https://teilo.app/problems/conflict_version',
  'title': 'Conflict',
  'status': 409,
  'code': 'conflict_version',
  'detail': 'The entity was changed by another request.',
  'errors': [
    {'field': 'base_version', 'message': 'Out of date'},
  ],
  'actor_id': '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e2f',
  'current_version': 3,
  'current_deleted': false,
};

const String fixtureToken = 'fixture-secret-token-123';
const String fixtureEmail = 'ava@example.com';
const String fixtureGroupName = 'Secret Group Name';
const String fixtureIdempotencyKey = '0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f';
