import 'package:drift/drift.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/tables/profiles.dart';

part 'profiles_dao.g.dart';

/// Reads and writes locally cached profile rows.
@DriftAccessor(tables: [Profiles])
class ProfilesDao extends DatabaseAccessor<AppDatabase>
    with _$ProfilesDaoMixin {
  /// Creates a DAO bound to [attachedDatabase].
  new(super.attachedDatabase);

  /// Watches non-deleted profiles ordered by id.
  Stream<List<Profile>> watchProfiles() {
    final query = select(profiles)
      ..where((row) => row.deleted.equals(false))
      ..orderBy([(row) => OrderingTerm.asc(row.id)]);
    return query.watch();
  }

  /// Watches a single non-deleted profile, emitting `null` when absent.
  Stream<Profile?> watchProfile(String id) {
    final query = select(profiles)
      ..where((row) => row.id.equals(id) & row.deleted.equals(false));
    return query.watchSingleOrNull();
  }

  /// Reads a single non-deleted profile by [id].
  Future<Profile?> getProfile(String id) {
    final query = select(profiles)
      ..where((row) => row.id.equals(id) & row.deleted.equals(false));
    return query.getSingleOrNull();
  }

  /// Inserts or replaces [profile].
  Future<void> upsertProfile(ProfilesCompanion profile) {
    return into(profiles).insertOnConflictUpdate(profile);
  }
}
