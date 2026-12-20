import 'package:drift/native.dart';
import 'package:teilo/core/database/app_database.dart';

/// Opens an isolated in-memory database for database tests.
AppDatabase openTestDatabase() {
  return AppDatabase.forTesting(NativeDatabase.memory());
}
