import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/db/catalog_seeder.dart';
import 'package:kalori/core/db/dao/sync_dao.dart';

import '../db/test_database.dart';

final RegExp _uuidV5 = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-5[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
);

Map<String, dynamic> _asMap(Object? value, String field) {
  if (value is Map<String, dynamic>) return value;
  fail('$field must be a JSON object');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Map<String, dynamic> seed;
  late List<Map<String, dynamic>> foods;

  setUpAll(() async {
    final raw = await rootBundle.loadString(catalogSeedAssetPath);
    seed = _asMap(jsonDecode(raw), 'root');
    final rawFoods = seed['foods'];
    if (rawFoods is! List) fail('foods must be a JSON array');
    foods = rawFoods.map((food) => _asMap(food, 'food')).toList();
  });

  test('bundled seed header matches the documented schema', () {
    expect(seed['version'], 1);
    expect(seed['source'], 'tkpi-working-copy');
    expect(seed['generated_at'], isA<String>());
    expect(DateTime.tryParse(seed['generated_at'] as String), isNotNull);
    expect(seed.keys.toSet(), {'version', 'source', 'generated_at', 'foods'});
  });

  test('bundles at least 1,000 foods with unique lowercase UUIDv5 ids', () {
    expect(foods.length, greaterThanOrEqualTo(1000));

    final ids = <String>{};
    final names = <String>{};
    for (final food in foods) {
      final id = food['id'];
      expect(id, isA<String>(), reason: 'id of ${food['name']}');
      final idText = id! as String;
      expect(_uuidV5.hasMatch(idText), isTrue, reason: 'not a UUIDv5: $idText');
      expect(ids.add(idText), isTrue, reason: 'duplicate id: $idText');

      final name = food['name'];
      expect(name, isA<String>());
      final nameText = (name! as String).trim();
      expect(nameText, isNotEmpty);
      expect(nameText, name, reason: 'names are stored trimmed');
      expect(
        names.add(nameText.toLowerCase()),
        isTrue,
        reason: 'duplicate name: $nameText',
      );
    }
  });

  test('every row has the required fields with valid values', () {
    const requiredKeys = {
      'id',
      'name',
      'category',
      'kcal_100g',
      'protein_100g',
      'carb_100g',
      'fat_100g',
      'fiber_100g',
      'servings',
      'source',
      'verified',
    };
    const servingLabels = {
      'centong',
      'porsi',
      'mangkuk',
      'butir',
      'potong',
      'lembar',
      'buah',
      'gelas',
      'sendok makan',
      'sendok teh',
      'siung',
    };

    var withServings = 0;
    for (final food in foods) {
      final name = food['name'];
      expect(
        food.keys.toSet(),
        requiredKeys,
        reason: 'keys of $name',
      );

      expect(food['category'], isA<String>(), reason: 'category of $name');
      expect((food['category']! as String).trim(), isNotEmpty);

      for (final field in ['kcal_100g', 'protein_100g', 'carb_100g', 'fat_100g']) {
        final value = food[field];
        expect(value, isA<num>(), reason: '$field of $name');
        final number = (value! as num).toDouble();
        expect(number.isFinite, isTrue, reason: '$field of $name');
        expect(number, greaterThanOrEqualTo(0), reason: '$field of $name');
      }

      final fiber = food['fiber_100g'];
      if (fiber != null) {
        expect(fiber, isA<num>(), reason: 'fiber_100g of $name');
        expect(
          (fiber as num).toDouble(),
          greaterThanOrEqualTo(0),
          reason: 'fiber_100g of $name',
        );
      }

      expect(food['source'], 'tkpi');
      expect(food['verified'], isFalse);

      final servings = food['servings'];
      expect(servings, isA<List<dynamic>>(), reason: 'servings of $name');
      final servingList = servings! as List<dynamic>;
      if (servingList.isNotEmpty) withServings++;
      for (final servingRaw in servingList) {
        final serving = _asMap(servingRaw, 'serving of $name');
        expect(serving.keys.toSet(), {'label', 'grams'});
        final label = serving['label'];
        expect(label, isA<String>());
        expect(servingLabels, contains(label));
        final grams = serving['grams'];
        expect(grams, isA<num>());
        expect((grams! as num).toDouble(), greaterThan(0));
      }
    }

    expect(
      withServings,
      greaterThanOrEqualTo(25),
      reason: 'curated household serving overrides',
    );
    expect(withServings, lessThanOrEqualTo(40));
  });

  test('spot checks match the TKPI source values', () {
    Map<String, dynamic> byName(String name) {
      return foods.firstWhere(
        (food) => food['name'] == name,
        orElse: () => fail('missing seed food: $name'),
      );
    }

    final nasi = byName('Nasi');
    expect(nasi['kcal_100g'], 180);
    expect(nasi['protein_100g'], 3);
    expect(nasi['carb_100g'], 39.8);
    expect(nasi['fat_100g'], 0.3);
    expect(nasi['fiber_100g'], 0.2);
    expect(nasi['category'], 'Serealia');
    expect(nasi['servings'], [
      {'label': 'centong', 'grams': 100},
      {'label': 'porsi', 'grams': 150},
    ]);

    final tempe = byName('Tempe kedelai murni, mentah');
    expect(tempe['kcal_100g'], 201);
    expect(tempe['protein_100g'], 20.8);
    expect(tempe['carb_100g'], 13.5);
    expect(tempe['fat_100g'], 8.8);
    expect(tempe['fiber_100g'], 1.4);
    expect(tempe['servings'], [
      {'label': 'potong', 'grams': 85},
    ]);

    final telur = byName(
      'Telur ayam ras, segar (Domestic chicken, egg, fresh)',
    );
    expect(telur['kcal_100g'], 154);
    expect(telur['protein_100g'], 12.4);
    expect(telur['fat_100g'], 10.8);

    final minyak = byName('Minyak kelapa sawit (Palm oil)');
    expect(minyak['kcal_100g'], 884);
    expect(minyak['fat_100g'], 100);

    final salak = byName('Salak, segar (snake fruit, fresh)');
    expect(salak['kcal_100g'], 77);
    expect(salak['fat_100g'], 0, reason: 'blank fat in CSV normalized to 0');
    expect(salak['fiber_100g'], isNull);
    expect(salak['servings'], [
      {'label': 'buah', 'grams': 40},
    ]);

    final bihun = byName('Bihun goreng instan');
    expect(bihun['fiber_100g'], isNull);
    expect(bihun['servings'], isEmpty);
  });

  test('the real asset imports into Drift and is idempotent', () async {
    final db = openTestDatabase();
    addTearDown(db.close);

    final seeder = CatalogSeeder(db);
    final first = await seeder.seedIfNeeded();

    expect(first.status, CatalogSeedStatus.seeded);
    expect(first.inserted, foods.length);
    expect(first.skipped, 0);
    expect(first.version, 1);
    expect(first.alreadySeeded, isFalse);
    expect(await db.select(db.foodsGlobal).get(), hasLength(foods.length));
    expect(await db.syncDao.getMeta(CatalogSeedMetaKeys.seedVersion), '1');
    expect(await db.syncDao.getMeta(SyncDao.catalogVersionKey), '1');
    final state = await (db.select(
      db.catalogState,
    )..where((row) => row.id.equals(1))).getSingle();
    expect(state.version, 1);

    final nasi = await db.foodDao.searchGlobalFoods('nasi');
    expect(nasi, isNotEmpty);
    expect(nasi.map((food) => food.name), contains('Nasi'));

    final second = await seeder.seedIfNeeded();
    expect(second.status, CatalogSeedStatus.upToDate);
    expect(second.inserted, 0);
    expect(second.alreadySeeded, isTrue);
  });
}
