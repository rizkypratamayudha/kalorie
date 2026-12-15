import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/db/catalog_seeder.dart';
import 'package:kalori/core/db/dao/sync_dao.dart';
import 'package:kalori/core/db/enums.dart';

import 'test_database.dart';

const String _idNasi = '00000000-0000-5000-8000-000000000001';
const String _idNasiMerah = '00000000-0000-5000-8000-000000000002';

Map<String, Object?> _food({
  String id = _idNasi,
  String name = 'Nasi Putih',
  Object? category = 'Serealia',
  Object? kcal = 180,
  Object? protein = 3,
  Object? carb = 39.8,
  Object? fat = 0.3,
  Object? fiber = 0.2,
  Object? servings = const [
    {'label': 'centong', 'grams': 100},
  ],
  Object? source = 'tkpi',
  Object? verified = false,
}) {
  return {
    'id': id,
    'name': name,
    'category': category,
    'kcal_100g': kcal,
    'protein_100g': protein,
    'carb_100g': carb,
    'fat_100g': fat,
    'fiber_100g': fiber,
    'servings': servings,
    'source': source,
    'verified': verified,
  };
}

Map<String, Object?> _nasiMerah() => _food(
  id: _idNasiMerah,
  name: 'Nasi Merah',
  kcal: 149,
  protein: 2.8,
  carb: 32.5,
  fat: 0.4,
  fiber: null,
  servings: const [],
);

String _seedJson({
  Object? version = 1,
  List<Object?>? foods,
  Map<String, Object?>? extra,
}) {
  return jsonEncode({
    'version': version,
    'source': 'test-fixture',
    'generated_at': '2026-01-01T00:00:00Z',
    'foods': foods ?? [_food(), _nasiMerah()],
    ...?extra,
  });
}

class _MemoryBundle extends CachingAssetBundle {
  _MemoryBundle(this.content);

  final String content;

  @override
  Future<ByteData> load(String key) async {
    if (key != catalogSeedAssetPath) {
      throw FlutterError('Unknown asset: $key');
    }
    return ByteData.sublistView(Uint8List.fromList(utf8.encode(content)));
  }
}

class _MissingBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    throw FlutterError('Unable to load asset: $key');
  }
}

void main() {
  late AppDatabase db;

  setUp(() {
    db = openTestDatabase();
  });

  tearDown(() async {
    await db.close();
  });

  CatalogSeeder seeder({int batchSize = CatalogSeeder.defaultBatchSize}) {
    return CatalogSeeder(db, batchSize: batchSize);
  }

  Future<String?> meta(String key) => db.syncDao.getMeta(key);

  Future<CatalogStateRow?> stateRow() {
    return (db.select(
      db.catalogState,
    )..where((row) => row.id.equals(1))).getSingleOrNull();
  }

  test('first seed imports rows and writes meta and catalog_state', () async {
    final result = await seeder().seedFromJson(_seedJson());

    expect(result.status, CatalogSeedStatus.seeded);
    expect(result.inserted, 2);
    expect(result.skipped, 0);
    expect(result.version, 1);
    expect(result.alreadySeeded, isFalse);
    expect(result.isSuccess, isTrue);
    expect(result.error, isNull);

    final rows = await db.select(db.foodsGlobal).get();
    expect(rows, hasLength(2));

    final nasi = rows.singleWhere((row) => row.id == _idNasi);
    expect(nasi.name, 'Nasi Putih');
    expect(nasi.category, 'Serealia');
    expect(nasi.kcal_100g, 180);
    expect(nasi.protein_100g, 3);
    expect(nasi.carb_100g, 39.8);
    expect(nasi.fat_100g, 0.3);
    expect(nasi.fiber_100g, 0.2);
    expect(nasi.servings, '[{"label":"centong","grams":100}]');
    expect(nasi.source, FoodSource.tkpi);
    expect(nasi.verified, isFalse);
    expect(nasi.brand, isNull);
    expect(nasi.barcode, isNull);
    expect(nasi.deletedAt, isNull);
    expect(nasi.createdAt, isNotNull);
    expect(nasi.updatedAt, isNotNull);

    final merah = rows.singleWhere((row) => row.id == _idNasiMerah);
    expect(merah.fiber_100g, isNull);
    expect(merah.servings, '[]');

    expect(await meta(CatalogSeedMetaKeys.seedVersion), '1');
    expect(await meta(CatalogSeedMetaKeys.catalogVersion), '1');
    expect(await meta(SyncDao.catalogVersionKey), '1');

    final state = await stateRow();
    expect(state, isNotNull);
    expect(state!.id, 1);
    expect(state.version, 1);
    expect(state.updatedAt, isNotNull);
  });

  test('second run is a no-op', () async {
    final first = await seeder().seedFromJson(_seedJson());
    expect(first.status, CatalogSeedStatus.seeded);

    // Mark the local row so a re-upsert would be observable.
    await (db.update(
      db.foodsGlobal,
    )..where((row) => row.id.equals(_idNasi))).write(
      const FoodsGlobalCompanion(name: Value('Edited locally')),
    );

    final second = await seeder().seedFromJson(_seedJson());

    expect(second.status, CatalogSeedStatus.upToDate);
    expect(second.inserted, 0);
    expect(second.skipped, 0);
    expect(second.version, 1);
    expect(second.alreadySeeded, isTrue);
    expect(second.isSuccess, isTrue);
    expect(second.error, isNull);

    final rows = await db.select(db.foodsGlobal).get();
    expect(rows, hasLength(2));
    expect(
      rows.singleWhere((row) => row.id == _idNasi).name,
      'Edited locally',
      reason: 'an up-to-date seed must not touch existing rows',
    );
  });

  test('newer bundled version re-imports and bumps the markers', () async {
    final first = await seeder().seedFromJson(_seedJson());
    expect(first.status, CatalogSeedStatus.seeded);

    final v2 = _seedJson(
      version: 2,
      foods: [
        _food(kcal: 185),
        _nasiMerah(),
        _food(
          id: '00000000-0000-5000-8000-000000000003',
          name: 'Tempe Goreng',
          kcal: 336,
        ),
      ],
    );
    final second = await seeder().seedFromJson(v2);

    expect(second.status, CatalogSeedStatus.seeded);
    expect(second.inserted, 3);
    expect(second.version, 2);
    expect(second.alreadySeeded, isFalse);

    expect(await db.select(db.foodsGlobal).get(), hasLength(3));
    final nasi = await db.foodDao.globalFoodById(_idNasi);
    expect(nasi!.kcal_100g, 185);
    expect(await meta(CatalogSeedMetaKeys.seedVersion), '2');
    expect(await meta(CatalogSeedMetaKeys.catalogVersion), '2');
    expect((await stateRow())!.version, 2);
  });

  test('malformed rows are skipped and counted', () async {
    final foods = <Object?>[
      _food(),
      _food(id: _idNasiMerah, name: '   '),
      _food(
        id: '00000000-0000-5000-8000-000000000003',
        name: 'Kalori Negatif',
        kcal: -5,
      ),
      _food(
        id: '00000000-0000-5000-8000-000000000004',
        name: 'Servings Rusak',
        servings: [
          {'label': 'porsi', 'grams': 0},
        ],
      ),
      'not-an-object',
      _food(id: '00000000-0000-5000-8000-000000000005', fiber: 'banyak'),
      _food(id: _idNasi, name: 'Duplikat Id'),
      _food(
        id: '00000000-0000-5000-8000-000000000006',
        name: 'Sumber Aneh',
        source: 'magic',
      ),
    ];

    final result = await seeder().seedFromJson(_seedJson(foods: foods));

    expect(result.status, CatalogSeedStatus.seeded);
    expect(result.inserted, 1);
    expect(result.skipped, 7);
    expect(result.version, 1);

    final rows = await db.select(db.foodsGlobal).get();
    expect(rows.map((row) => row.name), ['Nasi Putih']);
  });

  test('absent optional macros become 0 and null fiber stays null', () async {
    final foods = <Object?>[
      {
        'id': _idNasi,
        'name': 'Tanpa Makro',
        'kcal_100g': 50,
        'fiber_100g': null,
      },
    ];

    final result = await seeder().seedFromJson(_seedJson(foods: foods));

    expect(result.status, CatalogSeedStatus.seeded);
    expect(result.inserted, 1);
    expect(result.skipped, 0);

    final row = (await db.foodDao.globalFoodById(_idNasi))!;
    expect(row.protein_100g, 0);
    expect(row.carb_100g, 0);
    expect(row.fat_100g, 0);
    expect(row.fiber_100g, isNull);
    expect(row.servings, '[]');
    expect(row.category, isNull);
    expect(row.source, FoodSource.tkpi);
    expect(row.verified, isFalse);
  });

  test('seeded rows are searchable through FoodDao', () async {
    await seeder().seedFromJson(_seedJson());

    final nasi = await db.foodDao.searchGlobalFoods('nasi');
    expect(nasi.map((food) => food.name), ['Nasi Merah', 'Nasi Putih']);

    final putih = await db.foodDao.searchGlobalFoods('PUTIH');
    expect(putih.map((food) => food.id), [_idNasi]);
  });

  test('higher remote catalog version is not clobbered', () async {
    await db.syncDao.setMeta(SyncDao.catalogVersionKey, '5');
    await db
        .into(db.catalogState)
        .insertOnConflictUpdate(
          CatalogStateCompanion.insert(
            id: const Value(1),
            version: const Value(5),
            updatedAt: Value(DateTime.utc(2026, 1, 1)),
          ),
        );

    final result = await seeder().seedFromJson(_seedJson());

    expect(result.status, CatalogSeedStatus.newerCatalogPresent);
    expect(result.inserted, 0);
    expect(result.skipped, 0);
    expect(result.version, 1);
    expect(result.alreadySeeded, isTrue);
    expect(result.isSuccess, isTrue);

    expect(await meta(SyncDao.catalogVersionKey), '5');
    expect(await meta(CatalogSeedMetaKeys.seedVersion), isNull);
    final state = await stateRow();
    expect(state!.version, 5);
    expect(state.updatedAt.toUtc(), DateTime.utc(2026, 1, 1));
    expect(await db.select(db.foodsGlobal).get(), isEmpty);
  });

  test('a higher catalog_state row alone also skips the seed', () async {
    await db
        .into(db.catalogState)
        .insertOnConflictUpdate(
          CatalogStateCompanion.insert(
            id: const Value(1),
            version: const Value(3),
          ),
        );

    final result = await seeder().seedFromJson(_seedJson());

    expect(result.status, CatalogSeedStatus.newerCatalogPresent);
    expect(result.inserted, 0);
    expect(await meta(SyncDao.catalogVersionKey), isNull);
    expect(await meta(CatalogSeedMetaKeys.seedVersion), isNull);
    expect((await stateRow())!.version, 3);
    expect(await db.select(db.foodsGlobal).get(), isEmpty);
  });

  test('equal remote catalog version is kept while seed rows import', () async {
    await db.syncDao.setMeta(SyncDao.catalogVersionKey, '1');
    final remoteStamp = DateTime.utc(2026, 1, 1);
    await db
        .into(db.catalogState)
        .insertOnConflictUpdate(
          CatalogStateCompanion.insert(
            id: const Value(1),
            version: const Value(1),
            updatedAt: Value(remoteStamp),
          ),
        );

    final result = await seeder().seedFromJson(_seedJson());

    expect(result.status, CatalogSeedStatus.seeded);
    expect(result.inserted, 2);
    expect(await meta(SyncDao.catalogVersionKey), '1');
    expect(await meta(CatalogSeedMetaKeys.seedVersion), '1');
    final state = await stateRow();
    expect(state!.version, 1);
    expect(
      state.updatedAt.toUtc(),
      remoteStamp,
      reason: 'an equal catalog_state row is not rewritten',
    );
  });

  test('a newer seed version raises a lower shared catalog version', () async {
    await db.syncDao.setMeta(SyncDao.catalogVersionKey, '1');
    await db
        .into(db.catalogState)
        .insertOnConflictUpdate(
          CatalogStateCompanion.insert(
            id: const Value(1),
            version: const Value(1),
          ),
        );

    final result = await seeder().seedFromJson(_seedJson(version: 2));

    expect(result.status, CatalogSeedStatus.seeded);
    expect(result.inserted, 2);
    expect(await meta(CatalogSeedMetaKeys.seedVersion), '2');
    expect(await meta(SyncDao.catalogVersionKey), '2');
    expect((await stateRow())!.version, 2);
  });

  test('invalid payloads fail cleanly without writing markers', () async {
    // A pre-existing custom food must survive a failed seed run.
    await db.foodDao.upsertGlobalFoods([
      FoodsGlobalCompanion.insert(
        id: 'custom-1',
        name: 'Custom Food',
        kcal_100g: 100,
        source: FoodSource.admin,
      ),
    ]);

    final payloads = <String>[
      'not json at all',
      jsonEncode([1, 2, 3]),
      jsonEncode({'foods': [_food()]}),
      jsonEncode({'version': 0, 'foods': [_food()]}),
      jsonEncode({'version': '1', 'foods': [_food()]}),
      jsonEncode({'version': 1}),
      jsonEncode({'version': 1, 'foods': <Object?>[]}),
      _seedJson(foods: ['nope', 42]),
    ];

    for (final payload in payloads) {
      final result = await seeder().seedFromJson(payload);
      expect(result.status, CatalogSeedStatus.failed, reason: payload);
      expect(result.inserted, 0, reason: payload);
      expect(result.skipped, 0, reason: payload);
      expect(result.version, isNull, reason: payload);
      expect(result.alreadySeeded, isFalse, reason: payload);
      expect(result.isSuccess, isFalse, reason: payload);
      expect(result.error, isNotNull, reason: payload);
    }

    expect(await meta(CatalogSeedMetaKeys.seedVersion), isNull);
    expect(await meta(CatalogSeedMetaKeys.catalogVersion), isNull);
    expect(await stateRow(), isNull);
    final rows = await db.select(db.foodsGlobal).get();
    expect(rows.map((row) => row.name), ['Custom Food']);
  });

  test('imports in batches of the configured size', () async {
    final foods = List<Object?>.generate(
      7,
      (index) => _food(
        id: '00000000-0000-5000-8000-00000000010$index',
        name: 'Makanan $index',
        servings: const [],
      ),
    );

    final result = await seeder(batchSize: 2).seedFromJson(_seedJson(foods: foods));

    expect(result.status, CatalogSeedStatus.seeded);
    expect(result.inserted, 7);
    expect(result.skipped, 0);
    expect(await db.select(db.foodsGlobal).get(), hasLength(7));
  });

  test('seedIfNeeded loads the injected asset bundle and runs once', () async {
    final s = CatalogSeeder(db, bundle: _MemoryBundle(_seedJson()));

    final results = await Future.wait([s.seedIfNeeded(), s.seedIfNeeded()]);

    expect(results[0].status, CatalogSeedStatus.seeded);
    expect(identical(results[0], results[1]), isTrue);
    expect(results[0].inserted, 2);
    expect(await db.select(db.foodsGlobal).get(), hasLength(2));

    final again = await s.seedIfNeeded();
    expect(again.status, CatalogSeedStatus.upToDate);
    expect(again.alreadySeeded, isTrue);
  });

  test('a missing asset returns a failed result instead of throwing', () async {
    final s = CatalogSeeder(db, bundle: _MissingBundle());

    final result = await s.seedIfNeeded();

    expect(result.status, CatalogSeedStatus.failed);
    expect(result.inserted, 0);
    expect(result.isSuccess, isFalse);
    expect(result.error, contains(catalogSeedAssetPath));
    expect(await db.select(db.foodsGlobal).get(), isEmpty);
    expect(await meta(CatalogSeedMetaKeys.seedVersion), isNull);
  });
}
