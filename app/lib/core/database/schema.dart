/// Schema-level constants and naming helpers for the local Drift database.
library;

/// Current local database schema version.
const int appDatabaseSchemaVersion = 2;

/// File name used for the production SQLite database.
const String appDatabaseName = 'teilo';

/// Keys persisted in the `local_meta` table.
abstract final class LocalMetaKeys {
  /// Last applied server sync cursor.
  static const String cursor = 'cursor';

  /// Selected self-hosted or default server URL.
  static const String serverUrl = 'server_url';

  /// Stable per-install identifier.
  static const String installationId = 'installation_id';

  /// Signed-in user id.
  static const String userId = 'user_id';

  /// Last successful sync timestamp.
  static const String lastSyncAt = 'last_sync_at';

  /// Whether the push notification prompt was already requested.
  static const String pushPromptRequested = 'push_prompt_requested';

  /// Whether initial bootstrap completed for the current user.
  static const String bootstrapDone = 'bootstrap_done';

  /// Global monotonic counter for outbox `localSeq` values.
  static const String outboxLocalSeq = 'outbox_local_seq';

  /// JSON array of group ids awaiting snapshot resync.
  static const String resyncGroupIds = 'resync_group_ids';

  /// Normalized server URL that owns the cached `/v1/config` row.
  static const String cachedConfigServerUrl = 'cached_config_server_url';

  /// Last currency selected when creating a group on this device.
  static const String lastGroupCurrency = 'last_group_currency';
}

/// Allowed outbox operation values.
abstract final class OutboxOps {
  /// Insert a new server entity.
  static const String create = 'create';

  /// Replace an existing server entity.
  static const String update = 'update';

  /// Delete an existing server entity.
  static const String delete = 'delete';

  /// Every valid outbox operation.
  static const Set<String> all = {create, update, delete};
}

/// Builders for the normative command-specific outbox scope keys.
abstract final class OutboxScopeKeys {
  /// Scope key for a profile update.
  static String profile(String userId) => 'profile:$userId';

  /// Scope key for a group create, update or delete.
  static String group(String groupId) => 'group:$groupId';

  /// Scope key for an expense mutation.
  static String expense(String groupId, String expenseId) =>
      'expense:$groupId:$expenseId';

  /// Scope key for a settlement mutation.
  static String settlement(String groupId, String settlementId) =>
      'settlement:$groupId:$settlementId';

  /// Scope key for a comment mutation.
  static String comment(String groupId, String commentId) =>
      'comment:$groupId:$commentId';

  /// Scope key for adding a group member.
  static String groupMemberAdd(String groupId, String userId) =>
      'group_member_add:$groupId:$userId';

  /// Scope key for muting a group member.
  static String groupMemberMute(String groupId, String userId) =>
      'group_member_mute:$groupId:$userId';

  /// Scope key for leaving or removing a group member.
  static String groupMemberRemove(String groupId, String userId) =>
      'group_member_remove:$groupId:$userId';
}
