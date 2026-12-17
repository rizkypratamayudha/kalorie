import 'food_models.dart';

/// Suggests sensible Indonesian household serving units (URT) for catalog foods
/// that do not ship with explicit `servings` metadata.
///
/// Always returns an empty list when [food] already defines explicit servings,
/// or when no confident category/name rule matches. Values are conservative
/// Indonesian household estimates intended to make logging faster in
/// `PortionSheet` while keeping `gram` as the default selection.
List<FoodServing> suggestIndonesianServings(FoodItem food) {
  if (food.servings.isNotEmpty) return const <FoodServing>[];

  final name = food.name.toLowerCase();
  final cat = (food.category ?? '').toLowerCase();

  bool hasAny(List<String> keywords) =>
      keywords.any((k) => name.contains(k));

  // Rice & porridge.
  if (hasAny(['bubur'])) {
    return const [FoodServing(label: 'mangkuk', grams: 250)];
  }
  if (hasAny(['nasi'])) {
    return const [
      FoodServing(label: 'centong', grams: 100),
      FoodServing(label: 'porsi', grams: 150),
    ];
  }
  if (hasAny(['lontong', 'ketupat'])) {
    return const [FoodServing(label: 'potong', grams: 100)];
  }

  // Noodles & soups.
  if (hasAny(['mie', 'mi ', 'bihun', 'kwetiau', 'bakmi', 'soto', 'sop', 'bakso', 'rawon', 'gulai', 'opor', 'lodeh', 'asem'])) {
    return const [
      FoodServing(label: 'mangkuk', grams: 250),
      FoodServing(label: 'porsi', grams: 200),
    ];
  }

  // Eggs.
  if (hasAny(['telur', 'telor']) || cat.contains('telur')) {
    return const [FoodServing(label: 'butir', grams: 55)];
  }

  // Tofu & tempe.
  if (hasAny(['tempe', 'tahu'])) {
    return const [FoodServing(label: 'potong', grams: 60)];
  }

  // Oils, sugars, sauces, spreads & condiments.
  if (hasAny([
        'minyak',
        'mentega',
        'margarin',
        'gula',
        'kecap',
        'saus',
        'sambal',
        'madu',
        'selai',
        'mayones',
        'santan',
      ]) ||
      cat.contains('lemak') ||
      cat.contains('bumbu')) {
    return const [
      FoodServing(label: 'sendok makan', grams: 15),
      FoodServing(label: 'sendok teh', grams: 5),
    ];
  }

  // Drinks & dairy liquids.
  if (hasAny(['susu', 'teh', 'kopi', 'jus', 'sirup', 'air kelapa', 'minuman', 'es ', 'yogurt']) ||
      cat.contains('minuman') ||
      cat.contains('susu')) {
    return const [FoodServing(label: 'gelas', grams: 200)];
  }

  // Bread, cakes & snacks.
  if (hasAny(['roti'])) {
    return const [FoodServing(label: 'lembar', grams: 35)];
  }
  if (hasAny(['kue', 'bolu', 'donat', 'martabak', 'lemper', 'risoles', 'pastel', 'bakwan', 'gorengan'])) {
    return const [FoodServing(label: 'potong', grams: 50)];
  }
  if (hasAny(['kerupuk', 'keripik', 'emping', 'biskuit'])) {
    return const [FoodServing(label: 'porsi', grams: 30)];
  }

  // Meat, poultry & seafood.
  if (hasAny(['ayam', 'daging', 'sapi', 'kambing', 'ikan', 'lele', 'tongkol', 'tuna', 'salmon', 'bandeng', 'udang', 'cumi', 'rendang', 'empal', 'sate']) ||
      cat.contains('daging') ||
      cat.contains('ikan')) {
    return const [FoodServing(label: 'potong', grams: 80)];
  }

  // Fruits.
  if (hasAny(['semangka', 'melon', 'pepaya', 'nanas'])) {
    return const [FoodServing(label: 'potong', grams: 120)];
  }
  if (hasAny(['pisang', 'apel', 'jeruk', 'mangga', 'pir', 'jambu', 'alpukat', 'salak', 'sawo', 'belimbing']) ||
      cat.contains('buah')) {
    return const [FoodServing(label: 'buah', grams: 100)];
  }

  // Vegetables & cooked vegetable dishes.
  if (hasAny(['sayur', 'bayam', 'kangkung', 'brokoli', 'wortel', 'sawi', 'kubis', 'buncis', 'tumis', 'capcay', 'pecel', 'urap', 'lalap']) ||
      cat.contains('sayur')) {
    return const [FoodServing(label: 'mangkuk', grams: 100)];
  }

  // Nuts & legumes.
  if (hasAny(['kacang']) || cat.contains('kacang')) {
    return const [FoodServing(label: 'sendok makan', grams: 15)];
  }

  return const <FoodServing>[];
}
