/// Clock abstraction shared by production code and test fakes.
abstract interface class TeiloClock {
  /// Current time in UTC.
  DateTime now();
}
