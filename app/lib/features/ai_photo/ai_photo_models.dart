import 'dart:convert';

import 'package:drift/drift.dart' show Value;

import '../../core/db/app_database.dart';
import '../../core/db/enums.dart';
import '../foods/food_models.dart';

/// Remaining AI photo quota reported by `vision-estimate`.
class AiQuota {
  const AiQuota({
    required this.limit,
    required this.used,
    required this.remaining,
  });

  final int limit;
  final int used;
  final int remaining;

  static AiQuota? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final limit = _asInt(raw['limit']);
    final used = _asInt(raw['used']);
    final remaining = _asInt(raw['remaining']);
    if (limit == null || used == null || remaining == null) return null;
    return AiQuota(limit: limit, used: used, remaining: remaining);
  }
}

/// A `foods_global` row matched to an AI candidate.
class AiFoodMatch {
  const AiFoodMatch({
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

  factory AiFoodMatch.fromJson(
    Map<String, dynamic> json, {
    required String fallbackName,
  }) {
    final rawId = json['id'] ?? json['food_id'];
    if (rawId is! String || rawId.trim().isEmpty) {
      throw const FormatException('match.id is missing');
    }
    final rawName = json['name'];
    final name = rawName is String && rawName.trim().isNotEmpty
        ? rawName.trim()
        : fallbackName.trim();
    if (name.isEmpty) throw const FormatException('match.name is missing');

    final brand = json['brand'];
    final barcode = json['barcode'];
    final category = json['category'];
    final fiber = json['fiber_100g'];

    return AiFoodMatch(
      id: rawId,
      name: name,
      brand: brand is String && brand.trim().isNotEmpty ? brand.trim() : null,
      barcode: barcode is String && barcode.trim().isNotEmpty
          ? barcode.trim()
          : null,
      kcal100g: _asDouble(json['kcal_100g']),
      protein100g: _asDouble(json['protein_100g']),
      carb100g: _asDouble(json['carb_100g']),
      fat100g: _asDouble(json['fat_100g']),
      fiber100g: fiber == null ? null : _asDouble(fiber),
      servings: _parseServingsValue(json['servings']),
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

  /// Source badge for matched candidates.
  String get badgeLabel => switch (source) {
    FoodSource.off => 'data OFF',
    FoodSource.admin => 'data kurasi',
    FoodSource.tkpi => 'data TKPI',
  };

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
      servings: Value(_servingsToJson(servings)),
      category: Value(category),
      source: source,
      verified: Value(verified),
      imageUrl: Value(imageUrl),
    );
  }
}

/// Model-provided per-100 g nutrition estimate used as a fallback when a
/// candidate has no match in `foods_global`.
class AiNutritionEstimate {
  const AiNutritionEstimate({
    required this.kcal100g,
    this.protein100g = 0,
    this.carb100g = 0,
    this.fat100g = 0,
  });

  static AiNutritionEstimate? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final kcal = _asNonNegativeDouble(raw['kcal_100g']);
    final protein = _asNonNegativeDouble(raw['protein_100g']);
    final carb = _asNonNegativeDouble(raw['carb_100g']);
    final fat = _asNonNegativeDouble(raw['fat_100g']);
    if (kcal == null && protein == null && carb == null && fat == null) {
      return null;
    }
    return AiNutritionEstimate(
      kcal100g: kcal ?? 0,
      protein100g: protein ?? 0,
      carb100g: carb ?? 0,
      fat100g: fat ?? 0,
    );
  }

  final double kcal100g;
  final double protein100g;
  final double carb100g;
  final double fat100g;
}

/// One AI-suggested food item with an optional database match and/or estimate.
class AiCandidate {
  const AiCandidate({
    required this.name,
    required this.portionG,
    required this.confidence,
    this.match,
    this.estimate,
  });

  factory AiCandidate.fromJson(Map<String, dynamic> json) {
    final rawName = json['name'];
    if (rawName is! String || rawName.trim().isEmpty) {
      throw const FormatException('candidate.name is missing');
    }
    final name = rawName.trim();

    final portion = _asDouble(json['portion_g'], fallback: double.nan);
    if (!portion.isFinite || portion <= 0) {
      throw const FormatException('candidate.portion_g is invalid');
    }

    final confidence = _asDouble(json['confidence'], fallback: double.nan);
    if (!confidence.isFinite) {
      throw const FormatException('candidate.confidence is invalid');
    }

    final rawMatch = json['match'];
    AiFoodMatch? match;
    if (rawMatch is Map) {
      match = AiFoodMatch.fromJson(
        Map<String, dynamic>.from(rawMatch),
        fallbackName: name,
      );
    }

    return AiCandidate(
      name: name,
      portionG: portion,
      confidence: confidence.clamp(0, 1).toDouble(),
      match: match,
      estimate: AiNutritionEstimate.tryParse(json['estimate']),
    );
  }

  final String name;
  final double portionG;

  /// Confidence in the 0..1 range.
  final double confidence;

  /// Matched catalog food, or `null` when the candidate is only an estimate.
  final AiFoodMatch? match;

  /// Fallback per-100 g estimate, or `null` when the model did not provide one.
  final AiNutritionEstimate? estimate;

  bool get isMatched => match != null;

  bool get isEstimated => match == null && estimate != null;

  /// Whether the candidate can be selected and added to the diary.
  bool get canAdd => match != null || estimate != null;
}

/// Response of `POST /functions/v1/vision-estimate`.
sealed class VisionEstimateResult {
  const VisionEstimateResult();
}

final class VisionEstimateSuccess extends VisionEstimateResult {
  const VisionEstimateSuccess({required this.candidates, this.quota});

  final List<AiCandidate> candidates;
  final AiQuota? quota;
}

final class VisionQuotaExhausted extends VisionEstimateResult {
  const VisionQuotaExhausted({this.quota});

  final AiQuota? quota;
}

final class VisionInvalidImage extends VisionEstimateResult {
  const VisionInvalidImage();
}

final class VisionUnauthorized extends VisionEstimateResult {
  const VisionUnauthorized();
}

final class VisionProviderError extends VisionEstimateResult {
  const VisionProviderError();
}

final class VisionOffline extends VisionEstimateResult {
  const VisionOffline();
}

List<FoodServing> _parseServingsValue(Object? raw) {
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

String _servingsToJson(List<FoodServing> servings) {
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

/// Returns a finite, non-negative number or `null` when the value is invalid.
double? _asNonNegativeDouble(Object? raw) {
  final value = _asDouble(raw, fallback: double.nan);
  if (!value.isFinite) return null;
  return value < 0 ? 0 : value;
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
  return FoodSource.tkpi;
}

/// Accepts only absolute https URLs for product photos.
String? _parseHttpsUrl(Object? raw) {
  if (raw is! String) return null;
  final trimmed = raw.trim();
  if (!trimmed.startsWith('https://') || trimmed.length <= 8) return null;
  final uri = Uri.tryParse(trimmed);
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
  return trimmed;
}
