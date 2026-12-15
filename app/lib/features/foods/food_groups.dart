import 'food_models.dart';

/// Fuel food-browse groups shown as filter chips in food search.
///
/// [FoodGroup.all] means "no group filter": search results are not narrowed and
/// an empty query keeps the Favorit/Terakhir browse view.
enum FoodGroup {
  all(label: 'Semua', key: 'all'),
  staple(label: 'Makanan pokok', key: 'staple'),
  protein(label: 'Lauk & protein', key: 'protein'),
  vegetable(label: 'Sayur', key: 'vegetable'),
  fruit(label: 'Buah', key: 'fruit'),
  snack(label: 'Camilan', key: 'snack'),
  drink(label: 'Minuman', key: 'drink'),
  seasoning(label: 'Bumbu', key: 'seasoning');

  const FoodGroup({required this.label, required this.key});

  /// Indonesian chip label.
  final String label;

  /// Stable key suffix for `food-category-<key>`.
  final String key;

  bool get isAll => this == FoodGroup.all;
}

/// Maps a food to one browse group.
///
/// Deterministic rules, in order:
/// 1. **Strong name overrides** for foods whose catalog category is misleading:
///    snacks (`Kerupuk` is Konfeksioneri/Kacang, `Pisang goreng` is Buah,
///    `Es krim` is Susu, `Kue ...` is Serealia), drinks (`Kopi bubuk` is
///    Konfeksioneri, `Kopi susu`/`Teh tarik`/`Susu UHT` are Susu or uncategorized)
///    and seasonings (`Sambal`, `Kecap`, `Minyak`, `Garam`). Drinks are checked
///    before dairy so `Kopi susu` and `Susu UHT` land in Minuman, while plain
///    `Susu sapi` keeps category Susu -> Lauk & protein.
/// 2. **Catalog category**: all 13 TKPI categories plus common Indonesian and
///    English admin/OFF labels (Serealia/Umbi -> Makanan pokok, Daging/Ikan/
///    Kacang/Telur/Susu -> Lauk & protein, Sayuran -> Sayur, Buah -> Buah,
///    Konfeksioneri -> Camilan, Minuman -> Minuman, Bumbu/Minyak-Lemak -> Bumbu).
/// 3. **Name keywords** for foods without a recognized category (custom foods,
///    OFF/admin rows): seasoning fallback, then Makanan pokok, Lauk & protein,
///    Sayur, Buah. Protein keywords win over `soto`/`sop`/`sup` in the vegetable
///    list, so `Soto ayam` stays Lauk & protein while plain `Soto` is Sayur.
/// 4. **Default**: unknown foods fall back to Lauk & protein so no catalog row
///    disappears from every group filter.
FoodGroup foodGroupFor({String? category, required String name}) {
  final n = name.trim().toLowerCase();
  final c = category?.trim().toLowerCase() ?? '';

  if (_matchesAny(n, _snackKeywords)) return FoodGroup.snack;
  if (_matchesAny(n, _drinkKeywords) || _containsWord(n, 'tea')) {
    return FoodGroup.drink;
  }
  if (_matchesAny(n, _seasoningOverrideKeywords)) {
    return FoodGroup.seasoning;
  }

  final fromCategory = _groupForCategory(c);
  if (fromCategory != null) return fromCategory;

  if (_matchesAny(n, _seasoningFallbackKeywords)) {
    return FoodGroup.seasoning;
  }
  if (_matchesAny(n, _stapleKeywords) ||
      _containsWord(n, 'mi') ||
      _containsWord(n, 'rice')) {
    return FoodGroup.staple;
  }
  if (_matchesAny(n, _proteinKeywords)) return FoodGroup.protein;
  if (_matchesAny(n, _vegetableKeywords) ||
      _containsWord(n, 'kol') ||
      _containsWord(n, 'sup') ||
      _containsWord(n, 'sop')) {
    return FoodGroup.vegetable;
  }
  if (_matchesAny(n, _fruitKeywords)) return FoodGroup.fruit;
  return FoodGroup.protein;
}

/// Convenience wrapper for a [FoodItem].
FoodGroup foodGroupForFood(FoodItem food) =>
    foodGroupFor(name: food.name, category: food.category);

FoodGroup? _groupForCategory(String category) {
  if (category.isEmpty) return null;

  if (_matchesAny(category, const [
    'serealia',
    'sereal',
    'makanan pokok',
    'umbi',
    'siap saji',
    'staple',
    'cereal',
    'grain',
    'rice',
    'noodle',
    'pasta',
    'bread',
    'potato',
    'tuber',
  ])) {
    return FoodGroup.staple;
  }

  if (_matchesAny(category, const [
    'daging',
    'ikan',
    'kerang',
    'udang',
    'telur',
    'kacang',
    'susu',
    'keju',
    'protein',
    'lauk',
    'meat',
    'fish',
    'seafood',
    'egg',
    'poultry',
    'legume',
    'nut',
    'dairy',
    'sausage',
  ])) {
    return FoodGroup.protein;
  }

  if (_matchesAny(category, const ['sayur', 'vegetable', 'soup'])) {
    return FoodGroup.vegetable;
  }

  if (_matchesAny(category, const ['buah', 'fruit'])) {
    return FoodGroup.fruit;
  }

  if (_matchesAny(category, const [
    'konfeksioneri',
    'camilan',
    'makanan ringan',
    'snack',
    'kue',
    'biskuit',
    'confection',
    'dessert',
    'sweet',
    'chocolate',
    'cake',
    'biscuit',
    'cracker',
    'kerupuk',
    'keripik',
  ])) {
    return FoodGroup.snack;
  }

  if (_matchesAny(category, const [
        'minuman',
        'beverage',
        'drink',
        'coffee',
        'juice',
        'water',
      ]) ||
      _containsWord(category, 'tea')) {
    return FoodGroup.drink;
  }

  if (_matchesAny(category, const [
    'bumbu',
    'rempah',
    'minyak',
    'lemak',
    'seasoning',
    'spice',
    'condiment',
    'sauce',
    'oil',
    'fat',
  ])) {
    return FoodGroup.seasoning;
  }

  return null;
}

const List<String> _snackKeywords = [
  'kerupuk',
  'keripik',
  'emping',
  'rempeyek',
  'peyek',
  'cracker',
  'chips',
  'chip',
  'kue',
  'biskuit',
  'biscuit',
  'cookie',
  'kukis',
  'bolu',
  'cake',
  'pastry',
  'wafer',
  'donat',
  'donut',
  'coklat',
  'cokelat',
  'chocolate',
  'cocoa',
  'es krim',
  'eskrim',
  'ice cream',
  'pisang goreng',
  'gorengan',
  'bakwan',
  'risoles',
  'risol',
  'pastel',
  'martabak manis',
  'apang',
  'apem',
  'bakpia',
  'kelepon',
  'klepon',
  'getuk',
  'sagon',
];

const List<String> _drinkKeywords = [
  'kopi',
  'coffee',
  'espresso',
  'latte',
  'teh',
  'jus',
  'juice',
  'sirup',
  'syrup',
  'squash',
  'soda',
  'minuman',
  'beverage',
  'drink',
  'uht',
  'susu kedelai',
  'susu almond',
  'susu oat',
  'air mineral',
  'air putih',
  'air kelapa',
  'air tebu',
];

const List<String> _seasoningOverrideKeywords = [
  'bumbu',
  'garam',
  'sambal',
  'kecap',
  'minyak',
  'saus',
  'saos',
  'terasi',
  'kaldu',
  'micin',
  'vetsin',
];

const List<String> _seasoningFallbackKeywords = [
  ..._seasoningOverrideKeywords,
  'rempah',
  'merica',
  'lada',
  'ketumbar',
  'kemiri',
  'jahe',
  'kunyit',
  'lengkuas',
  'laos',
  'serai',
  'sereh',
  'daun salam',
  'daun jeruk',
  'kayu manis',
  'cengkeh',
  'pala',
  'mentega',
  'margarin',
  'margarine',
  'santan',
  'gula',
  'madu',
];

const List<String> _stapleKeywords = [
  'nasi',
  'beras',
  'mie',
  'bakmi',
  'bihun',
  'kwetiau',
  'kway teow',
  'roti',
  'bread',
  'bubur',
  'lontong',
  'ketupat',
  'serealia',
  'sereal',
  'oat',
  'havermut',
  'pasta',
  'spaghetti',
  'macaroni',
  'makaron',
  'jagung',
  'ubi',
  'singkong',
  'ketela',
  'kentang',
  'talas',
  'sagu',
  'tepung',
];

const List<String> _proteinKeywords = [
  'daging',
  'ayam',
  'bebek',
  'unggas',
  'ikan',
  'telur',
  'tahu',
  'tempe',
  'oncom',
  'kacang',
  'susu',
  'keju',
  'udang',
  'cumi',
  'sotong',
  'kerang',
  'kepiting',
  'rajungan',
  'belut',
  'sapi',
  'kambing',
  'domba',
  'babi',
  'bakso',
  'sosis',
  'dendeng',
  'rendang',
  'sate',
  'seafood',
  'yoghurt',
  'yogurt',
];

const List<String> _vegetableKeywords = [
  'sayur',
  'bayam',
  'kangkung',
  'sawi',
  'caisin',
  'wortel',
  'brokoli',
  'kubis',
  'buncis',
  'labu',
  'terong',
  'timun',
  'mentimun',
  'tomat',
  'selada',
  'tauge',
  'toge',
  'asparagus',
  'pakcoy',
  'oyong',
  'gambas',
  'pare',
  'jamur',
  'mushroom',
  'vegetable',
  'spinach',
  'cabbage',
  'carrot',
  'lettuce',
  'sop',
  'sup',
  'soto',
  'pecel',
  'gado-gado',
  'lodeh',
  'urap',
  'asinan',
];

const List<String> _fruitKeywords = [
  'buah',
  'fruit',
  'pisang',
  'banana',
  'apel',
  'apple',
  'jeruk',
  'orange',
  'mangga',
  'mango',
  'anggur',
  'grape',
  'semangka',
  'watermelon',
  'melon',
  'nanas',
  'pineapple',
  'pepaya',
  'papaya',
  'alpukat',
  'avocado',
  'durian',
  'rambutan',
  'duku',
  'langsat',
  'salak',
  'jambu',
  'stroberi',
  'strawberry',
  'blueberry',
  'belimbing',
  'sirsak',
  'markisa',
  'kelapa muda',
];

bool _matchesAny(String haystack, List<String> needles) {
  for (final needle in needles) {
    if (haystack.contains(needle)) return true;
  }
  return false;
}

bool _containsWord(String haystack, String word) {
  return RegExp('(^|[^a-z0-9])${RegExp.escape(word)}([^a-z0-9]|\$)')
      .hasMatch(haystack);
}
