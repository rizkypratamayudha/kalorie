import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/db/enums.dart';

import 'test_database.dart';

const String _userId = '6b1c1a2e-0000-4000-8000-000000000001';

void main() {
  late AppDatabase db;

  setUp(() {
    db = openTestDatabase();
  });

  tearDown(() async {
    await db.close();
  });

  ProfilesCompanion profile({int targetKcal = 1800}) {
    return ProfilesCompanion.insert(
      id: _userId,
      sex: Sex.male,
      birthDate: '1990-05-17',
      heightCm: 175,
      activityLevel: ActivityLevel.very_active,
      goalType: GoalType.lose,
      targetKcal: targetKcal,
      proteinG: 120,
      carbG: 200,
      fatG: 50,
    );
  }

  test('getProfile returns null when the user has no profile yet', () async {
    expect(await db.profileDao.getProfile(_userId), isNull);
  });

  test('upsertProfile inserts, then updates the same row', () async {
    final inserted = await db.profileDao.upsertProfile(profile());
    expect(inserted.id, _userId);
    expect(inserted.targetKcal, 1800);
    expect(inserted.locale, 'id-ID', reason: 'default from the schema');
    expect(inserted.deletedAt, isNull);

    final updated = await db.profileDao.upsertProfile(
      profile(targetKcal: 2000),
    );
    expect(updated.targetKcal, 2000);

    final rows = await db.select(db.profiles).get();
    expect(rows, hasLength(1));
  });

  test('stores the enum values as Postgres text', () async {
    await db.profileDao.upsertProfile(profile());

    final row = await db
        .customSelect(
          'select sex, activity_level, goal_type from profiles where id = ?',
          variables: [Variable.withString(_userId)],
        )
        .getSingle();

    expect(row.read<String>('sex'), 'male');
    expect(row.read<String>('activity_level'), 'very_active');
    expect(row.read<String>('goal_type'), 'lose');
  });

  test('a soft deleted profile is hidden and comes back on upsert', () async {
    await db.profileDao.upsertProfile(profile());
    await (db.update(db.profiles)..where((row) => row.id.equals(_userId)))
        .write(ProfilesCompanion(deletedAt: Value(DateTime.now().toUtc())));

    expect(await db.profileDao.getProfile(_userId), isNull);

    final restored = await db.profileDao.upsertProfile(profile());
    expect(restored.deletedAt, isNull);
    expect(await db.profileDao.getProfile(_userId), isNotNull);
  });

  test('upsertProfile rejects a companion without id', () async {
    await expectLater(
      db.profileDao.upsertProfile(const ProfilesCompanion()),
      throwsArgumentError,
    );
  });
}
