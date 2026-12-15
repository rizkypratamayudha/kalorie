import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/core/sync/sync_writer.dart';

import '../db/test_database.dart';

const String _userId = 'user-1';

void main() {
  late AppDatabase db;
  late SyncWriter writer;

  setUp(() {
    db = openTestDatabase();
    writer = SyncWriter(db);
  });

  tearDown(() async {
    await db.close();
  });

  ProfilesCompanion profileCompanion({int targetKcal = 2000}) {
    return ProfilesCompanion.insert(
      id: _userId,
      sex: Sex.male,
      birthDate: '1990-01-02',
      heightCm: 175,
      activityLevel: ActivityLevel.moderate,
      goalType: GoalType.lose,
      goalRateKgWeek: const Value(0.5),
      targetKcal: targetKcal,
      proteinG: 120,
      carbG: 220,
      fatG: 60,
    );
  }

  Future<List<OutboxItem>> outbox() {
    return (db.select(
      db.outbox,
    )..orderBy([(row) => OrderingTerm.asc(row.createdAt)])).get();
  }

  Map<String, dynamic> decodePayload(OutboxItem item) =>
      jsonDecode(item.payload) as Map<String, dynamic>;

  group('profile', () {
    test('saveProfile writes locally and queues the full remote row', () async {
      final saved = await writer.saveProfile(profileCompanion());

      expect(saved.targetKcal, 2000);
      final local = await db.profileDao.getProfile(_userId);
      expect(local, isNotNull);

      final rows = await outbox();
      expect(rows, hasLength(1));
      final item = rows.single;
      expect(item.table_name, 'profiles');
      expect(item.rowId, _userId);
      expect(item.op, OutboxOp.insert);
      expect(item.attempts, 0);

      final payload = decodePayload(item);
      expect(payload.keys, {
        'id',
        'sex',
        'birth_date',
        'height_cm',
        'activity_level',
        'goal_type',
        'goal_rate_kg_week',
        'target_kcal',
        'protein_g',
        'carb_g',
        'fat_g',
        'locale',
        'created_at',
        'deleted_at',
      });
      expect(payload['id'], _userId);
      expect(payload['sex'], 'male');
      expect(payload['birth_date'], '1990-01-02');
      expect(payload['height_cm'], 175);
      expect(payload['activity_level'], 'moderate');
      expect(payload['goal_type'], 'lose');
      expect(payload['goal_rate_kg_week'], 0.5);
      expect(payload['target_kcal'], 2000);
      expect(payload['protein_g'], 120);
      expect(payload['carb_g'], 220);
      expect(payload['fat_g'], 60);
      expect(payload['locale'], 'id-ID');
      expect(payload['created_at'], endsWith('Z'));
      expect(payload.containsKey('updated_at'), isFalse);
      expect(payload['deleted_at'], isNull);
    });

    test(
      'saving again coalesces the pending outbox row into an update',
      () async {
        await writer.saveProfile(profileCompanion(targetKcal: 2000));
        await writer.saveProfile(profileCompanion(targetKcal: 1800));

        final rows = await outbox();
        expect(rows, hasLength(1));
        expect(rows.single.op, OutboxOp.update);
        expect(decodePayload(rows.single)['target_kcal'], 1800);
      },
    );
  });

  group('user food', () {
    test(
      'saveUserFood encodes servings as a JSON array in the payload',
      () async {
        final row = await writer.saveUserFood(
          FoodsUserCompanion.insert(
            id: 'food-1',
            userId: _userId,
            name: 'Sambal buatan sendiri',
            kcal_100g: 90.5,
            protein_100g: const Value(2),
            carb_100g: const Value(12.5),
            fat_100g: const Value(3.25),
            fiber_100g: const Value(1.5),
            servings: const Value('[{"label":"sdm","grams":15}]'),
          ),
        );

        expect(row.name, 'Sambal buatan sendiri');
        final rows = await outbox();
        expect(rows, hasLength(1));
        final item = rows.single;
        expect(item.table_name, 'foods_user');
        expect(item.rowId, 'food-1');
        expect(item.op, OutboxOp.insert);

        final payload = decodePayload(item);
        expect(payload['servings'], [
          {'label': 'sdm', 'grams': 15},
        ]);
        expect(payload['kcal_100g'], 90.5);
        expect(payload['fiber_100g'], 1.5);
        expect(payload['created_at'], endsWith('Z'));
        expect(payload.containsKey('updated_at'), isFalse);
        expect(payload['deleted_at'], isNull);
      },
    );

    test(
      'softDeleteUserFood queues a tombstone payload and then is a no-op',
      () async {
        await writer.saveUserFood(
          FoodsUserCompanion.insert(
            id: 'food-1',
            userId: _userId,
            name: 'Sambal',
            kcal_100g: 90,
          ),
        );

        expect(await writer.softDeleteUserFood('food-1'), isTrue);
        final local = await db.foodDao.userFoodById('food-1');
        expect(local!.deletedAt, isNotNull);

        final rows = await outbox();
        expect(rows, hasLength(1));
        expect(rows.single.op, OutboxOp.delete);
        final payload = decodePayload(rows.single);
        expect(payload['id'], 'food-1');
        expect(payload['deleted_at'], isNotNull);
        expect(payload['name'], 'Sambal');

        expect(await writer.softDeleteUserFood('food-1'), isFalse);
        expect(await writer.softDeleteUserFood('unknown'), isFalse);
        expect(await outbox(), hasLength(1));
      },
    );
  });

  group('entries', () {
    test(
      'addEntry keeps the nutrition snapshot and queues the full row',
      () async {
        final entry = await writer.addEntry(
          userId: _userId,
          name: 'Nasi Putih',
          kcal100g: 130,
          protein100g: 2.5,
          carb100g: 28,
          fat100g: 0.3,
          qtyG: 150,
          meal: Meal.lunch,
          loggedDate: DateTime(2026, 12, 14, 12, 30),
          foodType: FoodType.global,
          foodId: 'food-1',
          portionLabel: '1 mangkuk',
          source: EntrySource.manual,
        );

        expect(entry.kcal, closeTo(195, 1e-9));
        expect(entry.protein, closeTo(3.75, 1e-9));
        expect(entry.carb, closeTo(42, 1e-9));
        expect(entry.fat, closeTo(0.45, 1e-9));
        expect(entry.loggedDate, '2026-12-14');

        final item = (await outbox()).single;
        expect(item.table_name, 'entries');
        expect(item.rowId, entry.id);
        expect(item.op, OutboxOp.insert);

        final payload = decodePayload(item);
        expect(payload.keys, {
          'id',
          'user_id',
          'food_type',
          'food_id',
          'name_snapshot',
          'kcal',
          'protein',
          'carb',
          'fat',
          'qty_g',
          'portion_label',
          'meal',
          'logged_date',
          'source',
          'ai_confidence',
          'client_created_at',
          'created_at',
          'deleted_at',
        });
        expect(payload['user_id'], _userId);
        expect(payload['food_type'], 'global');
        expect(payload['food_id'], 'food-1');
        expect(payload['name_snapshot'], 'Nasi Putih');
        expect(payload['kcal'], closeTo(195, 1e-9));
        expect(payload['protein'], closeTo(3.75, 1e-9));
        expect(payload['qty_g'], 150);
        expect(payload['portion_label'], '1 mangkuk');
        expect(payload['meal'], 'lunch');
        expect(payload['logged_date'], '2026-12-14');
        expect(payload['source'], 'manual');
        expect(payload['ai_confidence'], isNull);
        expect(payload['client_created_at'], endsWith('Z'));
        expect(payload.containsKey('updated_at'), isFalse);
        expect(payload['deleted_at'], isNull);
      },
    );

    test(
      'upsertEntry updates fields, keeps the snapshot and coalesces',
      () async {
        final entry = await writer.addEntry(
          userId: _userId,
          name: 'Nasi Putih',
          kcal100g: 130,
          qtyG: 150,
          meal: Meal.lunch,
          loggedDate: DateTime(2026, 12, 14),
        );

        final edited = await writer.upsertEntry(
          entry
              .toCompanion(false)
              .copyWith(
                nameSnapshot: const Value('Nasi Putih (besar)'),
                qtyG: const Value(200),
                kcal: const Value(260),
              ),
        );

        expect(edited.id, entry.id);
        expect(edited.nameSnapshot, 'Nasi Putih (besar)');
        expect(edited.qtyG, 200);
        expect(edited.kcal, 260);
        expect(edited.createdAt, entry.createdAt);

        final rows = await outbox();
        expect(rows, hasLength(1));
        expect(rows.single.op, OutboxOp.update);
        expect(
          decodePayload(rows.single)['name_snapshot'],
          'Nasi Putih (besar)',
        );
        expect(decodePayload(rows.single)['kcal'], 260);
      },
    );

    test('upsertEntry inserts when the entry does not exist yet', () async {
      final inserted = await writer.upsertEntry(
        EntriesCompanion.insert(
          id: 'entry-new',
          userId: _userId,
          foodType: FoodType.global,
          foodId: const Value(null),
          nameSnapshot: 'Teh manis',
          kcal: 90,
          qtyG: 250,
          portionLabel: const Value(null),
          meal: Meal.snack,
          loggedDate: '2026-12-14',
          source: EntrySource.manual,
        ),
      );

      expect(inserted.id, 'entry-new');
      expect(inserted.kcal, 90);
      final item = (await outbox()).single;
      expect(item.op, OutboxOp.insert);
      expect(decodePayload(item)['name_snapshot'], 'Teh manis');
      expect(decodePayload(item)['food_id'], isNull);
    });

    test('softDeleteEntry keeps the snapshot and queues a tombstone', () async {
      final entry = await writer.addEntry(
        userId: _userId,
        name: 'Nasi Putih',
        kcal100g: 130,
        qtyG: 150,
        meal: Meal.lunch,
        loggedDate: DateTime(2026, 12, 14),
      );

      expect(await writer.softDeleteEntry(entry.id), isTrue);
      expect(await writer.softDeleteEntry(entry.id), isFalse);

      final rows = await outbox();
      expect(rows, hasLength(1));
      expect(rows.single.op, OutboxOp.delete);
      final payload = decodePayload(rows.single);
      expect(payload['deleted_at'], isNotNull);
      expect(payload['name_snapshot'], 'Nasi Putih');
      expect(payload['kcal'], closeTo(195, 1e-9));

      final local = await db.entryDao.entriesForDate(
        _userId,
        DateTime(2026, 12, 14),
      );
      expect(local, isEmpty);
    });
  });

  group('weight', () {
    test(
      'upsertWeight inserts, then updates the same row and coalesces',
      () async {
        final first = await writer.upsertWeight(
          userId: _userId,
          loggedDate: DateTime(2026, 12, 14),
          weightKg: 70.5,
        );
        final item = (await outbox()).single;
        expect(item.table_name, 'weight_logs');
        expect(item.rowId, first.id);
        expect(item.op, OutboxOp.insert);
        expect(decodePayload(item)['weight_kg'], 70.5);
        expect(decodePayload(item)['logged_date'], '2026-12-14');
        expect(decodePayload(item).containsKey('updated_at'), isFalse);

        final second = await writer.upsertWeight(
          userId: _userId,
          loggedDate: DateTime(2026, 12, 14, 7),
          weightKg: 71.25,
        );
        expect(second.id, first.id);
        expect(second.weightKg, 71.25);
        final rows = await outbox();
        expect(rows, hasLength(1));
        expect(rows.single.op, OutboxOp.update);
        expect(decodePayload(rows.single)['weight_kg'], 71.25);
      },
    );

    test('softDeleteWeight queues a tombstone and then is a no-op', () async {
      await writer.upsertWeight(
        userId: _userId,
        loggedDate: DateTime(2026, 12, 14),
        weightKg: 70.5,
      );

      expect(
        await writer.softDeleteWeight(
          userId: _userId,
          loggedDate: DateTime(2026, 12, 14),
        ),
        isTrue,
      );
      expect(
        await writer.softDeleteWeight(
          userId: _userId,
          loggedDate: DateTime(2026, 12, 14),
        ),
        isFalse,
      );

      final rows = await outbox();
      expect(rows, hasLength(1));
      expect(rows.single.op, OutboxOp.delete);
      final payload = decodePayload(rows.single);
      expect(payload['deleted_at'], isNotNull);
      expect(payload['weight_kg'], 70.5);
      expect(
        await db.weightDao.weightForDate(_userId, DateTime(2026, 12, 14)),
        isNull,
      );
    });
  });

  group('favorites', () {
    test('addFavorite queues an insert with the full row', () async {
      expect(
        await writer.addFavorite(
          userId: _userId,
          foodType: FoodType.global,
          foodId: 'food-1',
        ),
        isTrue,
      );
      // Adding twice is a local no-op and does not queue anything new.
      expect(
        await writer.addFavorite(
          userId: _userId,
          foodType: FoodType.global,
          foodId: 'food-1',
        ),
        isFalse,
      );

      final rows = await outbox();
      expect(rows, hasLength(1));
      final item = rows.single;
      expect(item.table_name, 'favorites');
      expect(item.rowId, '$_userId|global|food-1');
      expect(item.op, OutboxOp.insert);

      final payload = decodePayload(item);
      expect(payload['user_id'], _userId);
      expect(payload['food_type'], 'global');
      expect(payload['food_id'], 'food-1');
      expect(payload['created_at'], endsWith('Z'));
    });

    test(
      'removeFavorite removes locally and queues a composite-key delete',
      () async {
        await writer.addFavorite(
          userId: _userId,
          foodType: FoodType.user,
          foodId: 'food-2',
        );

        expect(
          await writer.removeFavorite(
            userId: _userId,
            foodType: FoodType.user,
            foodId: 'food-2',
          ),
          isTrue,
        );
        expect(
          await writer.removeFavorite(
            userId: _userId,
            foodType: FoodType.user,
            foodId: 'food-2',
          ),
          isFalse,
        );

        final rows = await outbox();
        expect(rows, hasLength(1));
        expect(rows.single.op, OutboxOp.delete);
        expect(rows.single.rowId, '$_userId|user|food-2');
        final payload = decodePayload(rows.single);
        expect(payload['user_id'], _userId);
        expect(payload['food_type'], 'user');
        expect(payload['food_id'], 'food-2');
        expect(payload['created_at'], isNull);
      },
    );

    test('toggleFavorite flips the state and the queued operation', () async {
      final added = await writer.toggleFavorite(
        userId: _userId,
        foodType: FoodType.global,
        foodId: 'food-3',
      );
      expect(added, isTrue);
      expect((await outbox()).single.op, OutboxOp.insert);

      final removed = await writer.toggleFavorite(
        userId: _userId,
        foodType: FoodType.global,
        foodId: 'food-3',
      );
      expect(removed, isFalse);
      final rows = await outbox();
      expect(rows, hasLength(1));
      expect(rows.single.op, OutboxOp.delete);
    });
  });

  group('atomicity', () {
    test('a failing outbox insert rolls back the local write', () async {
      await db.customStatement(
        'create trigger outbox_fail before insert on outbox '
        "begin select raise(abort, 'outbox unavailable'); end;",
      );

      await expectLater(
        writer.saveProfile(profileCompanion()),
        throwsA(anything),
      );
      expect(await db.select(db.profiles).get(), isEmpty);

      await expectLater(
        writer.addEntry(
          userId: _userId,
          name: 'Nasi Putih',
          kcal100g: 130,
          qtyG: 150,
          meal: Meal.lunch,
          loggedDate: DateTime(2026, 12, 14),
        ),
        throwsA(anything),
      );
      expect(await db.select(db.entries).get(), isEmpty);

      await expectLater(
        writer.addFavorite(
          userId: _userId,
          foodType: FoodType.global,
          foodId: 'food-1',
        ),
        throwsA(anything),
      );
      expect(await db.select(db.favorites).get(), isEmpty);

      await expectLater(
        writer.upsertWeight(
          userId: _userId,
          loggedDate: DateTime(2026, 12, 14),
          weightKg: 70,
        ),
        throwsA(anything),
      );
      expect(await db.select(db.weightLogs).get(), isEmpty);

      await db.customStatement('drop trigger outbox_fail');

      // Once the outbox accepts rows again the same calls succeed.
      await writer.addFavorite(
        userId: _userId,
        foodType: FoodType.global,
        foodId: 'food-1',
      );
      expect(await db.select(db.favorites).get(), hasLength(1));
      expect(await db.select(db.outbox).get(), hasLength(1));
    });
  });
}
