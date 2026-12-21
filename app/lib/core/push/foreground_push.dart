import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:teilo/core/push/notification_router.dart';

/// One foreground push message surfaced as the in-app banner.
@immutable
class ForegroundPushEvent {
  /// Creates a foreground push event.
  const new({
    required this.type,
    required this.groupId,
    required this.title,
    required this.body,
    required this.receivedAt,
    this.actorId,
    this.expenseId,
    this.settlementId,
  });

  /// Notification type key (for example `expense_added`).
  final String type;

  /// Owning group identifier.
  final String groupId;

  /// Optional actor user id used to resolve the local avatar.
  final String? actorId;

  /// Localized banner title (actor · group).
  final String title;

  /// Localized banner body line.
  final String body;

  /// Optional expense target opened on tap.
  final String? expenseId;

  /// Optional settlement target opened on tap.
  final String? settlementId;

  /// When the app received the foreground message.
  final DateTime receivedAt;
}

/// Stream of foreground push events consumed by the in-app banner.
///
/// Auto-disposes with the signed-in shell so the notification router and its
/// push listeners are released on sign-out. Tests override this provider.
final Provider<Stream<ForegroundPushEvent>> foregroundPushStreamProvider =
    Provider.autoDispose<Stream<ForegroundPushEvent>>(
      (ref) => ref.watch(notificationRouterProvider).foregroundEvents,
    );
