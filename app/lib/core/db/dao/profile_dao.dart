import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables.dart';

part 'profile_dao.g.dart';

/// Reads and writes the single profile of the signed in user.
@DriftAccessor(tables: [Profiles])
class ProfileDao extends DatabaseAccessor<AppDatabase> with _$ProfileDaoMixin {
  ProfileDao(super.db);

  /// Returns the profile of [userId], or `null` when there is none (or it was
  /// soft deleted).
  Future<Profile?> getProfile(String userId) {
    return (select(profiles)
          ..where((row) => row.id.equals(userId) & row.deletedAt.isNull()))
        .getSingleOrNull();
  }

  /// Inserts or replaces the profile row of `profile.id`.
  ///
  /// A row that is saved again is brought back to life: when the companion
  /// doesn't set `deletedAt`, the stored value is cleared.
  Future<Profile> upsertProfile(ProfilesCompanion profile) async {
    if (!profile.id.present) {
      throw ArgumentError.value(profile, 'profile', 'id is required');
    }
    final id = profile.id.value;

    final now = DateTime.now().toUtc();
    final row = profile.copyWith(
      updatedAt: profile.updatedAt.present ? profile.updatedAt : Value(now),
      deletedAt: profile.deletedAt.present
          ? profile.deletedAt
          : const Value(null),
    );

    await into(profiles).insertOnConflictUpdate(row);

    final query = select(profiles)..where((row) => row.id.equals(id));
    return query.getSingle();
  }
}
