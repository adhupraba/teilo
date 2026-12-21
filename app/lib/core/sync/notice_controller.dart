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

  /// Removes the current and queued notices matching [predicate], promoting
  /// the next surviving queued notice when the current one is removed.
  void removeWhere(bool Function(NoticeEvent event) predicate) {
    final current = state.current;
    final queue = state.queue.where((event) => !predicate(event)).toList();
    if (current != null && predicate(current)) {
      state = queue.isEmpty
          ? const NoticeState()
          : NoticeState(current: queue.first, queue: queue.sublist(1));
      return;
    }
    state = NoticeState(current: current, queue: queue);
  }
}

/// Provides the typed notice queue consumed by the UI overlay.
final noticeControllerProvider =
    NotifierProvider<NoticeController, NoticeState>(NoticeController.new);

/// Whether an app-level notice overlay is mounted at the app root and already
/// consumes [noticeControllerProvider]. Screens may omit transitional inline
/// rendering when this is true to avoid duplicate toasts.
///
/// The Teilo app root always hosts the notice overlay; focused screen tests
/// that pump a single screen without the root overlay override this to false.
final Provider<bool> noticeOverlayHostedProvider = Provider<bool>(
  (ref) => true,
);
