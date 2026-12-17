import 'dart:convert';

import '../../core/db/app_database.dart';
import '../../core/db/enums.dart';

/// One food snapshot inside a reusable [SavedMeal].
class SavedMealItem {
  const SavedMealItem({
    required this.name,
    required this.foodType,
    required this.qtyG,
    required this.kcal,
    required this.protein,
    required this.carb,
    required this.fat,
    this.foodId,
    this.portionLabel,
  });

  factory SavedMealItem.fromEntry(Entry entry) => SavedMealItem(
    name: entry.nameSnapshot,
    foodType: entry.foodType,
    foodId: entry.foodId,
    qtyG: entry.qtyG,
    portionLabel: entry.portionLabel,
    kcal: entry.kcal,
    protein: entry.protein,
    carb: entry.carb,
    fat: entry.fat,
  );

  static SavedMealItem? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final name = raw['name'];
    final qtyG = _toDouble(raw['qty_g']);
    final kcal = _toDouble(raw['kcal']);
    if (name is! String || name.trim().isEmpty || qtyG == null || qtyG <= 0) {
      return null;
    }
    if (kcal == null || kcal < 0) return null;

    final rawFoodType = raw['food_type'];
    final foodType = rawFoodType == FoodType.global.name
        ? FoodType.global
        : FoodType.user;
    final foodId = raw['food_id'] is String ? raw['food_id'] as String : null;
    final portionLabel = raw['portion_label'] is String
        ? raw['portion_label'] as String
        : null;

    return SavedMealItem(
      name: name.trim(),
      foodType: foodType,
      foodId: foodId,
      qtyG: qtyG,
      portionLabel: portionLabel,
      kcal: kcal,
      protein: (_toDouble(raw['protein']) ?? 0).clamp(0, 10000).toDouble(),
      carb: (_toDouble(raw['carb']) ?? 0).clamp(0, 10000).toDouble(),
      fat: (_toDouble(raw['fat']) ?? 0).clamp(0, 10000).toDouble(),
    );
  }

  final String name;
  final FoodType foodType;
  final String? foodId;
  final double qtyG;
  final String? portionLabel;
  final double kcal;
  final double protein;
  final double carb;
  final double fat;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'name': name,
    'food_type': foodType.name,
    'food_id': foodId,
    'qty_g': qtyG,
    'portion_label': portionLabel,
    'kcal': kcal,
    'protein': protein,
    'carb': carb,
    'fat': fat,
  };
}

/// Reusable multi-item meal preset (e.g. "Sarapan Rutin" = nasi + telur + kopi).
class SavedMeal {
  const SavedMeal({
    required this.id,
    required this.name,
    required this.items,
    required this.createdAt,
  });

  static SavedMeal? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final name = raw['name'];
    final rawItems = raw['items'];
    if (id is! String || id.isEmpty || name is! String || name.trim().isEmpty) {
      return null;
    }
    if (rawItems is! List) return null;
    final items = <SavedMealItem>[
      for (final item in rawItems) ?SavedMealItem.fromJson(item),
    ];
    if (items.isEmpty) return null;

    final createdRaw = raw['created_at'];
    final createdAt = createdRaw is String
        ? (DateTime.tryParse(createdRaw)?.toUtc() ?? DateTime.now().toUtc())
        : DateTime.now().toUtc();

    return SavedMeal(
      id: id,
      name: name.trim(),
      items: List<SavedMealItem>.unmodifiable(items),
      createdAt: createdAt,
    );
  }

  final String id;
  final String name;
  final List<SavedMealItem> items;
  final DateTime createdAt;

  double get totalKcal =>
      items.fold<double>(0, (sum, item) => sum + item.kcal);

  double get totalProtein =>
      items.fold<double>(0, (sum, item) => sum + item.protein);

  double get totalCarb =>
      items.fold<double>(0, (sum, item) => sum + item.carb);

  double get totalFat =>
      items.fold<double>(0, (sum, item) => sum + item.fat);

  /// Compact preview of up to 3 item names (`Nasi putih, Ayam goreng, +1`).
  String get itemsPreview {
    if (items.length <= 2) {
      return items.map((e) => e.name).join(', ');
    }
    final firstTwo = items.take(2).map((e) => e.name).join(', ');
    return '$firstTwo, +${items.length - 2} lainnya';
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'name': name,
    'created_at': createdAt.toIso8601String(),
    'items': [for (final item in items) item.toJson()],
  };
}

List<SavedMeal> decodeSavedMeals(String? raw) {
  if (raw == null || raw.trim().isEmpty) return const <SavedMeal>[];
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! List) return const <SavedMeal>[];
    final meals = <SavedMeal>[
      for (final item in decoded) ?SavedMeal.fromJson(item),
    ];
    return List<SavedMeal>.unmodifiable(meals);
  } catch (_) {
    return const <SavedMeal>[];
  }
}

String encodeSavedMeals(List<SavedMeal> meals) =>
    jsonEncode([for (final meal in meals) meal.toJson()]);

double? _toDouble(Object? value) {
  if (value is num) {
    final d = value.toDouble();
    return d.isFinite ? d : null;
  }
  return null;
}
