/// Named operational timings for networking and reconnect backoff.
///
/// These are operational timeouts and retry delays, not design motion tokens.
/// Keeping them here lets UI code use motion tokens while the API client and
/// SSE connection reference named constants instead of raw durations.
abstract final class OperationalTimings {
  /// Connect timeout for regular API requests.
  static const Duration connectTimeout = Duration(seconds: 10);

  /// Send timeout for regular API requests.
  static const Duration sendTimeout = Duration(seconds: 30);

  /// Receive timeout for regular API requests and SSE heartbeats.
  static const Duration receiveTimeout = Duration(seconds: 60);

  /// Reconnect delays for the SSE cursor stream, capped at 30 seconds.
  static const List<Duration> sseReconnectBackoff = <Duration>[
    Duration(seconds: 1),
    Duration(seconds: 2),
    Duration(seconds: 5),
    Duration(seconds: 15),
    Duration(seconds: 30),
  ];

  /// Outbox retry backoff schedule for transient mutation failures.
  static const List<Duration> outboxRetryBackoff = <Duration>[
    Duration(seconds: 2),
    Duration(seconds: 5),
    Duration(seconds: 15),
    Duration(seconds: 30),
    Duration(seconds: 60),
  ];

  /// Foreground fallback poll interval while the SSE stream is disconnected.
  static const Duration syncFallbackInterval = Duration(seconds: 30);

  /// Bound for guarded Firebase push initialization.
  static const Duration pushInitializationTimeout = Duration(seconds: 5);

  /// Bound for reading a push token or the initial tapped message.
  static const Duration pushTokenTimeout = Duration(seconds: 10);

  /// Short timeout for best-effort device unregister during sign-out.
  static const Duration deviceUnregisterTimeout = Duration(seconds: 5);

  /// Bound for best-effort local auth cleanup during sign-out.
  static const Duration authCleanupTimeout = Duration(seconds: 5);

  /// Hold before closing the record-one payment success state.
  static const Duration settleRecordedSheetHold = Duration(milliseconds: 1250);

  /// Hold before recording all payments and returning to Payments.
  static const Duration settleRecordedOverlayHold = Duration(
    milliseconds: 1350,
  );

  /// Hold showing the expense sheet saved check before it closes.
  static const Duration expenseSavedSheetHold = Duration(milliseconds: 620);

  /// Hold before a foreground in-app banner auto-dismisses.
  static const Duration foregroundBannerHold = Duration(seconds: 4);

  /// Hold before a notice toast auto-dismisses.
  static const Duration noticeToastHold = Duration(seconds: 5);

  /// Converts a server-provided number of seconds into a [Duration].
  ///
  /// Used for `Retry-After` headers while keeping raw `Duration` constructors
  /// out of the API layer.
  static Duration durationFromSeconds(int seconds) =>
      Duration(seconds: seconds);
}
