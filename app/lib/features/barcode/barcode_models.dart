import 'dart:convert';

import 'package:drift/drift.dart' show Value;

import '../../core/db/app_database.dart';
import '../../core/db/enums.dart';
import '../foods/food_models.dart';

/// Remaining quota reported by the barcode-lookup function.
class BarcodeQuota {
  const BarcodeQuota({
    required this.limit,
    required this.used,
    required this.remaining,
  });

  final int limit;
  final int used;
  final int remaining;

  static BarcodeQuota? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final limit = _asInt(raw['limit']);
    final used = _asInt(raw['used']);
    final remaining = _asInt(raw['remaining']);
    if (limit == null || used == null || remaining == null) return null;
    return BarcodeQuota(limit: limit, used: used, remaining: remaining);
  }
}

/// A food row returned by the `barcode-lookup` Edge Function.
class BarcodeFood {
  const BarcodeFood({
    required this.id,
    required this.name,
    this.brand,
    this.barcode,
    required this.kcal100g,
    this.protein100g = 0,
    this.carb100g = 0,
    this.fat100g = 0,
    this.fiber100g,
    this.servings = const [],
    this.category,
    required this.source,
    this.verified = false,
    this.imageUrl,
  });

  factory BarcodeFood.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    if (id is! String || id.trim().isEmpty) {
      throw const FormatException('food.id is missing');
    }
    final name = json['name'];
    if (name is! String || name.trim().isEmpty) {
      throw const FormatException('food.name is missing');
    }
    final kcal = _asDouble(json['kcal_100g'], fallback: double.nan);
    if (!kcal.isFinite || kcal < 0) {
      throw const FormatException('food.kcal_100g is missing');
    }

    final brand = json['brand'];
    final barcode = json['barcode'];
    final category = json['category'];
    final fiber = json['fiber_100g'];

    return BarcodeFood(
      id: id,
      name: name.trim(),
      brand: brand is String && brand.trim().isNotEmpty ? brand.trim() : null,
      barcode: barcode is String && barcode.trim().isNotEmpty
          ? barcode.trim()
          : null,
      kcal100g: kcal,
      protein100g: _asDouble(json['protein_100g']),
      carb100g: _asDouble(json['carb_100g']),
      fat100g: _asDouble(json['fat_100g']),
      fiber100g: fiber == null ? null : _asDouble(fiber),
      servings: parseServingsValue(json['servings']),
      category: category is String && category.trim().isNotEmpty
          ? category.trim()
          : null,
      source: _parseFoodSource(json['source']),
      verified: json['verified'] == true,
      imageUrl: _parseHttpsUrl(json['image_url']),
    );
  }

  final String id;
  final String name;
  final String? brand;
  final String? barcode;
  final double kcal100g;
  final double protein100g;
  final double carb100g;
  final double fat100g;
  final double? fiber100g;
  final List<FoodServing> servings;
  final String? category;
  final FoodSource source;
  final bool verified;
  final String? imageUrl;

  FoodItem toFoodItem() {
    return FoodItem(
      foodType: FoodType.global,
      foodId: id,
      name: name,
      kcal100g: kcal100g,
      protein100g: protein100g,
      carb100g: carb100g,
      fat100g: fat100g,
      fiber100g: fiber100g,
      servings: servings,
      source: source,
      category: category,
      imageUrl: imageUrl,
    );
  }

  /// Local cache row for `foods_global` so favorites/recents can resolve it.
  FoodsGlobalCompanion toCompanion() {
    return FoodsGlobalCompanion.insert(
      id: id,
      name: name,
      brand: Value(brand),
      barcode: Value(barcode),
      kcal_100g: kcal100g,
      protein_100g: Value(protein100g),
      carb_100g: Value(carb100g),
      fat_100g: Value(fat100g),
      fiber_100g: Value(fiber100g),
      servings: Value(servingsToJson(servings)),
      category: Value(category),
      source: source,
      verified: Value(verified),
      imageUrl: Value(imageUrl),
    );
  }
}

/// Response of `POST /functions/v1/barcode-lookup`.
sealed class BarcodeLookupResult {
  const BarcodeLookupResult();
}

final class BarcodeFound extends BarcodeLookupResult {
  const BarcodeFound({required this.food, required this.source});

  final BarcodeFood food;

  /// `cache` when the server answered from `foods_global`, `off` when the
  /// product was just fetched from Open Food Facts.
  final String source;
}

final class BarcodeNotFound extends BarcodeLookupResult {
  const BarcodeNotFound();
}

final class BarcodeQuotaExhausted extends BarcodeLookupResult {
  const BarcodeQuotaExhausted({this.quota});

  final BarcodeQuota? quota;
}

final class BarcodeInvalidBarcode extends BarcodeLookupResult {
  const BarcodeInvalidBarcode();
}

final class BarcodeUnauthorized extends BarcodeLookupResult {
  const BarcodeUnauthorized();
}

final class BarcodeUnavailable extends BarcodeLookupResult {
  const BarcodeUnavailable();
}

/// Parses the `servings` payload of a food row.
///
/// PostgREST returns JSON arrays as lists; tests or older clients may pass the
/// JSON string stored in SQLite. Both are accepted, malformed entries ignored.
List<FoodServing> parseServingsValue(Object? raw) {
  if (raw is String) return parseServings(raw);
  if (raw is List) {
    try {
      return parseServings(jsonEncode(raw));
    } on Object {
      return const [];
    }
  }
  return const [];
}

/// Encodes servings in the JSON string format stored in SQLite.
String servingsToJson(List<FoodServing> servings) {
  return jsonEncode([
    for (final serving in servings)
      {'label': serving.label, 'grams': serving.grams},
  ]);
}

double _asDouble(Object? raw, {double fallback = 0}) {
  if (raw is num && raw.isFinite) return raw.toDouble();
  if (raw is String) {
    final parsed = double.tryParse(raw.trim().replaceAll(',', '.'));
    if (parsed != null && parsed.isFinite) return parsed;
  }
  return fallback;
}

int? _asInt(Object? raw) {
  if (raw is int) return raw;
  if (raw is num && raw.isFinite) return raw.round();
  if (raw is String) return int.tryParse(raw.trim());
  return null;
}

FoodSource _parseFoodSource(Object? raw) {
  for (final source in FoodSource.values) {
    if (source.name == raw) return source;
  }
  return FoodSource.off;
}

/// Accepts only absolute https URLs so malformed rows cannot trigger mixed
/// content or non-network image loads.
String? _parseHttpsUrl(Object? raw) {
  if (raw is! String) return null;
  final trimmed = raw.trim();
  if (!trimmed.startsWith('https://') || trimmed.length <= 8) return null;
  final uri = Uri.tryParse(trimmed);
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
  return trimmed;
}
