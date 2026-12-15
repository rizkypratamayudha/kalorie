import 'dart:convert';

import '../../core/db/app_database.dart';
import '../../core/db/enums.dart';

/// A household serving of a food (`{"label": "centong", "grams": 100}`).
class FoodServing {
  const FoodServing({required this.label, required this.grams});

  final String label;
  final double grams;
}

/// Stable key for a food across favorites, entries and widgets.
String foodKey(FoodType foodType, String foodId) => '${foodType.name}:$foodId';

/// A food ready for the UI, built either from `foods_global` or `foods_user`.
class FoodItem {
  const FoodItem({
    required this.foodType,
    required this.foodId,
    required this.name,
    required this.kcal100g,
    this.protein100g = 0,
    this.carb100g = 0,
    this.fat100g = 0,
    this.fiber100g,
    this.servings = const [],
    this.source,
    this.category,
    this.imageUrl,
  });

  factory FoodItem.fromGlobal(FoodGlobal row) => FoodItem(
    foodType: FoodType.global,
    foodId: row.id,
    name: row.name,
    kcal100g: row.kcal_100g,
    protein100g: row.protein_100g,
    carb100g: row.carb_100g,
    fat100g: row.fat_100g,
    fiber100g: row.fiber_100g,
    servings: parseServings(row.servings),
    source: row.source,
    category: row.category,
    imageUrl: row.imageUrl,
  );

  factory FoodItem.fromUser(FoodUser row) => FoodItem(
    foodType: FoodType.user,
    foodId: row.id,
    name: row.name,
    kcal100g: row.kcal_100g,
    protein100g: row.protein_100g,
    carb100g: row.carb_100g,
    fat100g: row.fat_100g,
    fiber100g: row.fiber_100g,
    servings: parseServings(row.servings),
  );

  final FoodType foodType;
  final String foodId;
  final String name;
  final double kcal100g;
  final double protein100g;
  final double carb100g;
  final double fat100g;
  final double? fiber100g;
  final List<FoodServing> servings;

  /// Origin of a catalog food (`foods_global.source`); null for user foods and
  /// for items built before the source was tracked.
  final FoodSource? source;

  /// Catalog category (`foods_global.category`), used for illustrative
  /// thumbnails; null for user foods and legacy items.
  final String? category;

  /// Optional https product photo URL (`foods_global.image_url`); null for
  /// user foods and TKPI rows without a photo.
  final String? imageUrl;

  String get key => foodKey(foodType, foodId);

  /// Source badge shown on search results.
  String get sourceBadge => switch (foodType) {
    FoodType.user => 'Buatan saya',
    FoodType.global => switch (source) {
      FoodSource.admin => 'Kurasi',
      FoodSource.off => 'OFF',
      _ => 'TKPI',
    },
  };
}

/// Parses the `servings` JSON column into valid servings.
///
/// Corrupt JSON, non-list values and malformed entries are ignored so a bad
/// catalog row can never crash search or the portion sheet.
List<FoodServing> parseServings(String raw) {
  final Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return const [];
  }
  if (decoded is! List) return const [];

  final servings = <FoodServing>[];
  for (final item in decoded) {
    if (item is! Map) continue;
    final label = item['label'];
    if (label is! String || label.trim().isEmpty) continue;

    final rawGrams = item['grams'];
    final double? grams;
    if (rawGrams is num) {
      grams = rawGrams.toDouble();
    } else if (rawGrams is String) {
      grams = double.tryParse(rawGrams.replaceAll(',', '.'));
    } else {
      grams = null;
    }
    if (grams == null || !grams.isFinite || grams <= 0) continue;

    servings.add(FoodServing(label: label.trim(), grams: grams));
  }
  return servings;
}
