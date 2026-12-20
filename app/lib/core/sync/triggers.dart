/// Sync trigger contracts and FCM data-message helpers.
library;

/// Listener for incoming application URI links.
///
/// Phase 4's `AppLinksService` implements this interface; Task 13 owns link
/// parsing. The listener only exposes [Uri] values.
abstract interface class AppLinkListener {
  /// Incoming links after the listener starts.
  Stream<Uri> get links;

  /// The link that launched the app, if any.
  Future<Uri?> initialLink();

  /// Stops listening and releases platform resources.
  Future<void> dispose();
}

/// FCM data message types that indicate server state may be stale.
const Set<String> syncFcmMessageTypes = <String>{
  'sync',
  'expense_added',
  'expense_updated',
  'expense_deleted',
  'settlement_recorded',
  'comment_added',
  'member_joined',
};

/// Whether an FCM data payload should wake the sync engine.
bool shouldSyncForFcmData(Map<String, Object?> data) {
  if (data.isEmpty) {
    return false;
  }
  final type = data['type'];
  if (type is String && syncFcmMessageTypes.contains(type)) {
    return true;
  }
  if (data['action'] == 'sync' || data.containsKey('sync')) {
    return true;
  }
  return false;
}
