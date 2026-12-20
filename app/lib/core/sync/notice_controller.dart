import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:teilo/core/sync/conflict.dart';

export 'conflict.dart';

/// Riverpod controller for the typed notice queue.
class NoticeController extends Notifier<NoticeState> {
  @override
  NoticeState build() => const NoticeState();

  /// Enqueues [event], showing it immediately when nothing is current.
  void enqueue(NoticeEvent event) {
    state = state.enqueue(event);
  }

  /// Dismisses the current notice and promotes the next queued one.
  void dismiss() {
    state = state.dismiss();
  }

  /// Clears the current notice and every queued notice.
  void clear() {
    state = const NoticeState();
  }
}

/// Provides the typed notice queue consumed by the UI overlay.
final noticeControllerProvider =
    NotifierProvider<NoticeController, NoticeState>(NoticeController.new);
