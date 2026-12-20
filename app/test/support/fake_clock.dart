import 'fake_timers.dart';

/// Clock abstraction consumed by production code and faked in tests.
abstract interface class TeiloClock {
  /// Current time in UTC.
  DateTime now();
}

/// Deterministic clock whose time advances only through [advance].
///
/// The clock owns a [timers] scheduler; advancing the clock fires every timer
/// that becomes due in chronological order. All times are normalised to UTC.
class FakeClock implements TeiloClock {
  /// Creates a fake clock starting at [initialTime], or a fixed deterministic
  /// instant when omitted.
  new({DateTime? initialTime})
    : _now = (initialTime ?? defaultInitialTime).toUtc() {
    timers = FakeClockTimers(() => _now, (time) => _now = time);
  }

  /// Fixed starting instant used when no initial time is provided.
  static final DateTime defaultInitialTime = DateTime.utc(2026, 1, 1, 12);

  DateTime _now;

  /// Timer scheduler driven by [advance].
  late final FakeClockTimers timers;

  @override
  DateTime now() => _now;

  /// Advances the clock by [duration], firing due timers deterministically.
  ///
  /// Negative durations throw [ArgumentError]. Timer callbacks observe `now()`
  /// at their individual due instants; afterwards the clock reads the target
  /// instant even if the final due timer fired earlier.
  void advance(Duration duration) {
    if (duration.isNegative) {
      throw ArgumentError.value(duration, 'duration', 'must not be negative');
    }
    final target = _now.add(duration);
    timers.advanceTo(target);
    _now = target;
  }
}
