import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/core/sync/remote_mappers.dart';

Map<String, dynamic> _remoteFood({Map<String, Object?> overrides = const {}}) {
  return {
    'id': 'food-1',
    'name': 'Nasi Putih',
    'brand': 'Rumahan',
    'barcode': '8991234567890',
    'kcal_100g': 130,
    'protein_100g': 2.5,
    'carb_100g': 28,
    'fat_100g': 0.3,
    'fiber_100g': 0.4,
    'servings': [
      {'label': 'centong', 'grams': 100},
    ],
    'category': 'makanan pokok',
    'source': 'tkpi',
    'verified': true,
    'image_url': null,
    'created_at': '2026-12-14T10:00:00+00:00',
    'updated_at': '2026-12-14T17:00:01.5+07:00',
    'deleted_at': null,
    ...overrides,
  };
}

void main() {
  group('foodGlobalCompanionFromRemote', () {
    test('maps every foods_global column', () {
      final companion = foodGlobalCompanionFromRemote(_remoteFood());

      expect(companion.id.value, 'food-1');
      expect(companion.name.value, 'Nasi Putih');
      expect(companion.brand.value, 'Rumahan');
      expect(companion.barcode.value, '8991234567890');
      expect(companion.kcal_100g.value, 130.0);
      expect(companion.protein_100g.value, 2.5);
      expect(companion.carb_100g.value, 28.0);
      expect(companion.fat_100g.value, 0.3);
      expect(companion.fiber_100g.value, 0.4);
      expect(companion.servings.value, '[{"label":"centong","grams":100}]');
      expect(companion.category.value, 'makanan pokok');
      expect(companion.source.value, FoodSource.tkpi);
      expect(companion.verified.value, isTrue);
      expect(companion.createdAt.value, DateTime.utc(2026, 12, 14, 10));
      expect(
        companion.updatedAt.value,
        DateTime.utc(2026, 12, 14, 10, 0, 1, 500),
      );
      expect(companion.createdAt.value.isUtc, isTrue);
      expect(companion.updatedAt.value.isUtc, isTrue);
      expect(companion.deletedAt.value, isNull);
      expect(companion.imageUrl.value, isNull);
    });

    test('maps image_url both when present and when missing', () {
      final withImage = foodGlobalCompanionFromRemote(
        _remoteFood(
          overrides: {
            'image_url': 'https://images.openfoodfacts.org/front.jpg',
            'source': 'off',
          },
        ),
      );
      expect(
        withImage.imageUrl.value,
        'https://images.openfoodfacts.org/front.jpg',
      );

      final legacy = foodGlobalCompanionFromRemote({
        'id': 'food-legacy',
        'name': 'Legacy',
        'kcal_100g': 10,
        'source': 'tkpi',
        'updated_at': '2026-12-14T10:00:00+00:00',
        'created_at': '2026-12-14T10:00:00+00:00',
        'deleted_at': null,
      });
      expect(legacy.imageUrl.value, isNull);
    });

    test('handles numeric strings, missing optionals and soft deletes', () {
      final companion = foodGlobalCompanionFromRemote({
        'id': 'food-2',
        'name': 'Produk OFF',
        'kcal_100g': '250.5',
        'protein_100g': 1,
        'servings': '[{"label":"sdm","grams":15}]',
        'source': 'off',
        'updated_at': '2026-12-14T10:00:00+00:00',
        'created_at': '2026-12-14T10:00:00+00:00',
        'deleted_at': '2026-12-15T00:00:00+00:00',
      });

      expect(companion.id.value, 'food-2');
      expect(companion.name.value, 'Produk OFF');
      expect(companion.brand.value, isNull);
      expect(companion.barcode.value, isNull);
      expect(companion.kcal_100g.value, 250.5);
      expect(companion.protein_100g.value, 1.0);
      expect(companion.carb_100g.value, 0.0);
      expect(companion.fat_100g.value, 0.0);
      expect(companion.fiber_100g.value, isNull);
      expect(companion.servings.value, '[{"label":"sdm","grams":15}]');
      expect(companion.category.value, isNull);
      expect(companion.source.value, FoodSource.off);
      expect(companion.verified.value, isFalse);
      expect(companion.deletedAt.value, DateTime.utc(2026, 12, 15));
    });

    test('encodes jsonb servings lists and defaults null servings to []', () {
      final fromList = foodGlobalCompanionFromRemote(
        _remoteFood(
          overrides: {
            'servings': [
              {'label': 'piring', 'grams': 200},
            ],
            'source': 'admin',
            'verified': false,
          },
        ),
      );
      expect(fromList.servings.value, '[{"label":"piring","grams":200}]');
      expect(fromList.source.value, FoodSource.admin);
      expect(fromList.verified.value, isFalse);

      final fromNull = foodGlobalCompanionFromRemote(
        _remoteFood(overrides: {'servings': null}),
      );
      expect(fromNull.servings.value, '[]');
    });

    test('rejects malformed rows with FormatException', () {
      final invalidRows = <Map<String, Object?>>[
        {'name': 'No id', 'kcal_100g': 1, 'source': 'tkpi'},
        _remoteFood(overrides: {'name': null}),
        _remoteFood(overrides: {'kcal_100g': 'not a number'}),
        _remoteFood(overrides: {'source': 'unknown'}),
        _remoteFood(overrides: {'verified': 'yes'}),
        _remoteFood(overrides: {'updated_at': 'not a timestamp'}),
        _remoteFood(overrides: {'deleted_at': 'yesterday'}),
        _remoteFood(overrides: {'servings': 42}),
      ];

      for (final json in invalidRows) {
        expect(
          () => foodGlobalCompanionFromRemote(Map<String, dynamic>.from(json)),
          throwsFormatException,
          reason: 'row $json',
        );
      }
    });
  });
}
