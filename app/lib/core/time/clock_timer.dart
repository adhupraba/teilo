/// Handle to a timer scheduled through a [ClockTimers] implementation.
abstract interface class ClockTimer {
  /// Whether the timer is still scheduled to fire.
  bool get isActive;

  /// Cancels the timer; safe to call more than once.
  void cancel();
}

/// Minimal timer scheduling abstraction for one-shot and periodic timers.
abstract interface class ClockTimers {
  /// Schedules [callback] to run once after [delay].
  ClockTimer schedule(Duration delay, void Function() callback);

  /// Schedules [callback] to run every [interval] until cancelled.
  ClockTimer periodic(Duration interval, void Function() callback);
}
