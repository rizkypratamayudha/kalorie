import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/config/app_config.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/core/sync/sync.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

class _MemoryAsyncStorage implements GotrueAsyncStorage {
  final Map<String, String> _values = {};

  @override
  Future<String?> getItem({required String key}) async => _values[key];

  @override
  Future<void> setItem({required String key, required String value}) async {
    _values[key] = value;
  }

  @override
  Future<void> removeItem({required String key}) async {
    _values.remove(key);
  }
}

/// Round-trip sync test against the local Supabase stack.
///
/// Skipped unless `SYNC_LOCAL_TEST=1` is set, so the regular `flutter test`
/// run (and CI) never needs Docker or network access. Users are created with a
/// `sync-test-` prefix so they can be cleaned up with:
///
/// ```sql
/// delete from auth.users where email like 'sync-test-%';
/// ```
void main() {
  final runLocal = Platform.environment['SYNC_LOCAL_TEST'] == '1';

  group(
    'sync round-trip against local Supabase',
    () {
      const password = 'sync-test-password-123';

      // Fresh client-generated UUIDs per run: the local stack keeps rows of
      // earlier `sync-test-*` users until the psql cleanup runs, and reusing
      // an id owned by another user would (rightly) fail RLS on upsert.
      late String userFoodId;
      late String entry1Id;
      late String entry2Id;
      late String fav1;
      late String fav3;

      late SupabaseClient clientA;
      late SupabaseClient clientB;
      late AppDatabase dbA;
      late AppDatabase dbB;
      late SyncWriter writerA;
      late SyncWriter writerB;
      late SyncEngine engineA;
      late SyncEngine engineB;
      late String userId;
      late String email;
      late DateTime testStartedAt;

      setUpAll(() async {
        driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
        testStartedAt = DateTime.now().toUtc();
        const uuid = Uuid();
        userFoodId = uuid.v7();
        entry1Id = uuid.v7();
        entry2Id = uuid.v7();
        fav1 = uuid.v7();
        fav3 = uuid.v7();

        final url =
            Platform.environment['SYNC_TEST_SUPABASE_URL'] ??
            AppConfig.supabaseUrl;
        final key =
            Platform.environment['SYNC_TEST_SUPABASE_KEY'] ??
            AppConfig.supabasePublishableKey;
        email =
            'sync-test-${DateTime.now().microsecondsSinceEpoch}@example.com';

        final authOptions = AuthClientOptions(
          autoRefreshToken: false,
          pkceAsyncStorage: _MemoryAsyncStorage(),
        );
        clientA = SupabaseClient(url, key, authOptions: authOptions);
        clientB = SupabaseClient(url, key, authOptions: authOptions);

        dbA = AppDatabase.forTesting(NativeDatabase.memory());
        dbB = AppDatabase.forTesting(NativeDatabase.memory());
        writerA = SyncWriter(dbA);
        writerB = SyncWriter(dbB);
        engineA = SyncEngine(
          db: dbA,
          remote: SupabaseSyncRemote(clientA),
          currentUserId: () => clientA.auth.currentSession?.user.id,
        );
        engineB = SyncEngine(
          db: dbB,
          remote: SupabaseSyncRemote(clientB),
          currentUserId: () => clientB.auth.currentSession?.user.id,
        );

        // Two independent sessions for the same test user (two devices).
        final signUp = await clientA.auth.signUp(
          email: email,
          password: password,
        );
        if (signUp.session == null) {
          await clientA.auth.signInWithPassword(
            email: email,
            password: password,
          );
        }
        userId = clientA.auth.currentUser!.id;
        await clientB.auth.signInWithPassword(email: email, password: password);
        expect(clientB.auth.currentUser!.id, userId);
      });

      tearDownAll(() async {
        await dbA.close();
        await dbB.close();
        await clientA.dispose();
        await clientB.dispose();
      });

      test('two clients converge through PostgREST', () async {
        // ---- Device A writes offline -------------------------------------
        await writerA.saveProfile(
          ProfilesCompanion.insert(
            id: userId,
            sex: Sex.female,
            birthDate: '1995-05-05',
            heightCm: 160,
            activityLevel: ActivityLevel.light,
            goalType: GoalType.lose,
            goalRateKgWeek: const Value(0.5),
            targetKcal: 1600,
            proteinG: 100,
            carbG: 170,
            fatG: 55,
          ),
        );
        await writerA.saveUserFood(
          FoodsUserCompanion.insert(
            id: userFoodId,
            userId: userId,
            name: 'Sambal rumahan',
            kcal_100g: 90.5,
            protein_100g: const Value(2),
            carb_100g: const Value(12.5),
            fat_100g: const Value(3.25),
            fiber_100g: const Value(1.5),
            servings: const Value('[{"label":"sdm","grams":15}]'),
          ),
        );
        await writerA.addEntry(
          userId: userId,
          id: entry1Id,
          name: 'Nasi Putih',
          kcal100g: 130,
          protein100g: 2.5,
          carb100g: 28,
          fat100g: 0.3,
          qtyG: 150,
          meal: Meal.lunch,
          loggedDate: DateTime(2026, 12, 14),
          foodType: FoodType.global,
          foodId: fav1,
          portionLabel: '1 mangkuk',
        );
        await writerA.addEntry(
          userId: userId,
          id: entry2Id,
          name: 'Tempe orek',
          kcal100g: 190,
          protein100g: 12,
          carb100g: 10,
          fat100g: 10,
          qtyG: 100,
          meal: Meal.dinner,
          loggedDate: DateTime(2026, 12, 15),
          foodType: FoodType.user,
          foodId: userFoodId,
          source: EntrySource.manual,
        );
        await writerA.upsertWeight(
          userId: userId,
          loggedDate: DateTime(2026, 12, 14),
          weightKg: 60.5,
        );
        await writerA.addFavorite(
          userId: userId,
          foodType: FoodType.global,
          foodId: fav1,
        );
        await writerA.addFavorite(
          userId: userId,
          foodType: FoodType.user,
          foodId: userFoodId,
        );

        final resultA1 = await engineA.sync();
        expect(resultA1.didSync, isTrue);
        expect(resultA1.permanentFailures, isEmpty);
        expect(resultA1.pendingCount, 0);
        expect(await dbA.select(dbA.outbox).get(), isEmpty);

        // Server rows carry server timestamps and are visible via RLS.
        final remoteProfile = await clientA
            .from('profiles')
            .select()
            .eq('id', userId)
            .single();
        expect(remoteProfile['target_kcal'], 1600);
        // The payload carries no `updated_at`, so the INSERT must use the
        // server default `now()` rather than a client clock value.
        final insertedUpdatedAt = DateTime.parse(
          remoteProfile['updated_at'] as String,
        ).toUtc();
        expect(
          insertedUpdatedAt.isBefore(testStartedAt),
          isFalse,
          reason: 'INSERT updated_at must be stamped by the server',
        );

        // ---- Device B pulls ----------------------------------------------
        final resultB1 = await engineB.sync();
        expect(resultB1.didSync, isTrue);
        expect(resultB1.permanentFailures, isEmpty);
        expect(resultB1.pendingCount, 0);

        final profileB = await dbB.profileDao.getProfile(userId);
        expect(profileB, isNotNull);
        expect(profileB!.sex, Sex.female);
        expect(profileB.targetKcal, 1600);
        expect(profileB.goalRateKgWeek, 0.5);

        final foodB = await dbB.foodDao.userFoodById(userFoodId);
        expect(foodB, isNotNull);
        expect(foodB!.name, 'Sambal rumahan');
        expect(foodB.kcal_100g, 90.5);
        // Postgres jsonb normalises object key order, so compare decoded JSON.
        expect(jsonDecode(foodB.servings), [
          {'label': 'sdm', 'grams': 15},
        ]);

        final entriesB1 = await dbB.entryDao.entriesForDate(
          userId,
          DateTime(2026, 12, 14),
        );
        expect(entriesB1, hasLength(1));
        expect(entriesB1.single.id, entry1Id);
        expect(entriesB1.single.kcal, closeTo(195, 1e-9));
        expect(entriesB1.single.nameSnapshot, 'Nasi Putih');
        expect(entriesB1.single.portionLabel, '1 mangkuk');
        expect(entriesB1.single.foodId, fav1);
        final entriesB2 = await dbB.entryDao.entriesForDate(
          userId,
          DateTime(2026, 12, 15),
        );
        expect(entriesB2.single.id, entry2Id);
        expect(entriesB2.single.foodType, FoodType.user);
        expect(entriesB2.single.foodId, userFoodId);

        final weightB = await dbB.weightDao.weightForDate(
          userId,
          DateTime(2026, 12, 14),
        );
        expect(weightB, isNotNull);
        expect(weightB!.weightKg, 60.5);
        expect(await dbB.favoriteDao.listFavorites(userId), hasLength(2));
        expect(
          await dbB.favoriteDao.isFavorite(
            userId: userId,
            foodType: FoodType.user,
            foodId: userFoodId,
          ),
          isTrue,
        );

        // Cursors are stored as raw server strings.
        for (final table in [
          'profiles',
          'foods_user',
          'entries',
          'weight_logs',
        ]) {
          final cursor = await dbB.syncDao.getCursor(table);
          expect(cursor, isNotNull, reason: 'cursor for $table');
          expect(DateTime.tryParse(cursor!), isNotNull);
        }
        expect(await dbB.syncDao.getCursor('entitlements'), isNull);
        expect(await dbB.syncDao.getCursor('favorites'), isNull);
        final entriesCursorB1 = await dbB.syncDao.getCursor('entries');

        // A second sync with no remote changes does not move the cursor.
        final resultB2 = await engineB.sync();
        expect(resultB2.pendingCount, 0);
        expect(resultB2.permanentFailures, isEmpty);
        expect(
          await dbB.syncDao.getCursor('entries'),
          entriesCursorB1,
          reason: 'an empty delta must not advance the cursor',
        );

        // ---- Device B edits offline --------------------------------------
        await writerB.upsertWeight(
          userId: userId,
          loggedDate: DateTime(2026, 12, 14),
          weightKg: 59.75,
        );
        expect(await writerB.softDeleteEntry(entry1Id), isTrue);
        await writerB.upsertEntry(
          entriesB2.single
              .toCompanion(false)
              .copyWith(nameSnapshot: const Value('Tempe orek manis')),
        );
        expect(await writerB.softDeleteUserFood(userFoodId), isTrue);
        await writerB.saveProfile(
          profileB.toCompanion(false).copyWith(targetKcal: const Value(1500)),
        );
        expect(
          await writerB.removeFavorite(
            userId: userId,
            foodType: FoodType.global,
            foodId: fav1,
          ),
          isTrue,
        );
        expect(
          await writerB.addFavorite(
            userId: userId,
            foodType: FoodType.global,
            foodId: fav3,
          ),
          isTrue,
        );
        final resultB3 = await engineB.sync();
        expect(resultB3.permanentFailures, isEmpty);
        expect(resultB3.pendingCount, 0);

        // ---- Device A pulls B's edits ------------------------------------
        final resultA2 = await engineA.sync();
        expect(resultA2.permanentFailures, isEmpty);
        expect(resultA2.pendingCount, 0);

        final profileA = await dbA.profileDao.getProfile(userId);
        expect(profileA!.targetKcal, 1500);
        final weightA = await dbA.weightDao.weightForDate(
          userId,
          DateTime(2026, 12, 14),
        );
        expect(weightA!.weightKg, 59.75);
        expect(
          await dbA.entryDao.entriesForDate(userId, DateTime(2026, 12, 14)),
          isEmpty,
        );
        final tombstone = await (dbA.select(
          dbA.entries,
        )..where((row) => row.id.equals(entry1Id))).getSingle();
        expect(tombstone.deletedAt, isNotNull);
        expect(tombstone.nameSnapshot, 'Nasi Putih');
        expect(tombstone.kcal, closeTo(195, 1e-9));

        expect(
          (await dbA.entryDao.entriesForDate(
            userId,
            DateTime(2026, 12, 15),
          )).single.nameSnapshot,
          'Tempe orek manis',
        );
        expect(await dbA.foodDao.searchUserFoods(userId, 'sambal'), isEmpty);
        expect(
          (await dbA.foodDao.userFoodById(userFoodId))!.deletedAt,
          isNotNull,
        );
        expect(
          await dbA.favoriteDao.isFavorite(
            userId: userId,
            foodType: FoodType.global,
            foodId: fav1,
          ),
          isFalse,
        );
        expect(
          await dbA.favoriteDao.isFavorite(
            userId: userId,
            foodType: FoodType.global,
            foodId: fav3,
          ),
          isTrue,
        );
        expect(
          await dbA.favoriteDao.isFavorite(
            userId: userId,
            foodType: FoodType.user,
            foodId: userFoodId,
          ),
          isTrue,
        );
        final favoritesA = await dbA.favoriteDao.listFavorites(userId);
        expect(favoritesA, hasLength(2));
        expect(favoritesA.map((row) => row.foodId).toSet(), {userFoodId, fav3});

        // ---- Server state reflects the soft deletes and hard delete ------
        final serverEntry = await clientA
            .from('entries')
            .select()
            .eq('id', entry1Id)
            .single();
        expect(serverEntry['deleted_at'], isNotNull);
        final serverFood = await clientA
            .from('foods_user')
            .select()
            .eq('id', userFoodId)
            .single();
        expect(serverFood['deleted_at'], isNotNull);
        final serverFavorites = await clientA.from('favorites').select();
        expect(serverFavorites, hasLength(2));
        expect(serverFavorites.map((row) => row['food_id']).toSet(), {
          userFoodId,
          fav3,
        });
        final serverWeight = await clientA
            .from('weight_logs')
            .select()
            .eq('user_id', userId)
            .single();
        expect(serverWeight['weight_kg'], 59.75);

        // One more round on both devices is a no-op (no pending, same state).
        final resultA3 = await engineA.sync();
        final resultB4 = await engineB.sync();
        expect(resultA3.pendingCount, 0);
        expect(resultB4.pendingCount, 0);
        expect(await dbA.favoriteDao.listFavorites(userId), hasLength(2));
        expect(await dbB.favoriteDao.listFavorites(userId), hasLength(2));
      });
    },
    skip: runLocal
        ? false
        : 'Set SYNC_LOCAL_TEST=1 to run against the local Supabase stack',
  );
}
