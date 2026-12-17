import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart' show AppBorderWidth, AppPaletteContext;

/// Fuel-style illustrative food tile.
///
/// Shows a soft category-tinted rounded square with an emoji picked by food
/// keyword first, then by the 13 TKPI categories, then a generic plate. When
/// [imageUrl] is an https URL (Open Food Facts product photo) it is loaded on
/// top with a static tinted placeholder and falls back to the emoji on error,
/// so no image cache package or network dependency is required for TKPI foods.
class FoodThumbnail extends StatelessWidget {
  const FoodThumbnail({
    super.key,
    required this.name,
    this.category,
    this.imageUrl,
    this.size = 44,
  });

  /// Food name used for keyword matching and the semantics label.
  final String name;

  /// Catalog category (13 TKPI categories or an OFF/curated label).
  final String? category;

  /// Optional product photo URL; only absolute https URLs are loaded.
  final String? imageUrl;

  /// Square edge length in logical pixels.
  final double size;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final emoji = foodEmojiFor(category: category, name: name);
    final tint = foodTintFor(category: category, name: name);
    final background = isDark
        ? Color.alphaBlend(tint.withValues(alpha: 0.18), palette.surface)
        : tint;

    final emojiFallback = Center(
      child: Text(
        emoji,
        maxLines: 1,
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: size * 0.5, height: 1.05),
      ),
    );

    final url = imageUrl?.trim();
    final hasPhoto =
        url != null &&
        url.startsWith('https://') &&
        url.length > 'https://'.length;

    final Widget content;
    if (!hasPhoto) {
      content = emojiFallback;
    } else {
      content = Image.network(
        url,
        width: size,
        height: size,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        // Static tinted placeholder (no indeterminate ticker) while loading.
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return SizedBox(
            width: size,
            height: size,
            child: ColoredBox(color: background),
          );
        },
        errorBuilder: (context, error, stackTrace) => emojiFallback,
      );
    }

    final radius = size <= 30 ? 7.0 : 10.0;
    return Semantics(
      image: true,
      label: 'Gambar $name',
      child: ExcludeSemantics(
        child: Container(
          width: size,
          height: size,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(
              color: palette.border,
              width: AppBorderWidth.thin,
            ),
          ),
          child: content,
        ),
      ),
    );
  }
}

/// Resolves an illustrative emoji: food keywords first, then category.
String foodEmojiFor({String? category, required String name}) {
  final n = name.toLowerCase();

  // Specific dishes and compound names before generic ingredients.
  if (_any(n, const [
    'nasi goreng',
    'nasi kuning',
    'nasi uduk',
    'nasi padang',
    'nasi liwet',
    'nasi campur',
    'nasi rames',
    'nasi ayam',
    'nasi bakar',
    'nasi kebuli',
    'biryani',
    'pilaf',
    'fried rice',
  ])) {
    return '🍛';
  }
  if (_any(n, const ['sate', 'satay'])) return '🍢';
  if (_any(n, const ['soto', 'sup ', 'sop ', 'sup,', 'soup'])) return '🍲';
  if (_any(n, const ['bakso', 'baso'])) return '🍜';
  if (_any(n, const ['bubur', 'congee', 'kolek'])) return '🥣';
  if (_any(n, const [
    'mie',
    'mi ',
    'bakmi',
    'bihun',
    'kwetiau',
    'kway teow',
    'ramen',
    'spaghetti',
    'pasta',
    'macaroni',
    'makaron',
    'noodle',
  ])) {
    return '🍜';
  }
  if (_any(n, const ['pisang goreng', 'banana fritter'])) return '🍌';
  if (_any(n, const [
    'kerupuk',
    'keripik',
    'emping',
    'rempeyek',
    'peyek',
    'cracker',
    'chip',
  ])) {
    return '🍘';
  }
  if (_any(n, const ['roti', 'bread', 'toast', 'baguette'])) return '🍞';
  if (_any(n, const ['telur', 'egg'])) return '🥚';
  if (_any(n, const ['ayam', 'chicken', 'bebek', 'duck', 'turkey'])) {
    return '🍗';
  }
  if (_any(n, const ['sosis', 'sausage', 'hot dog'])) return '🌭';
  if (_any(n, const [
    'daging',
    'sapi',
    'kambing',
    'domba',
    'steak',
    'rendang',
    'dendeng',
    'beef',
    'mutton',
    'lamb',
    'pork',
    'babi',
    'ham',
    'bacon',
  ])) {
    return '🥩';
  }
  if (_any(n, const ['udang', 'shrimp', 'prawn'])) return '🦐';
  if (_any(n, const ['cumi', 'squid', 'sotong', 'octopus', 'gurita'])) {
    return '🦑';
  }
  if (_any(n, const ['kepiting', 'crab', 'rajungan'])) return '🦀';
  if (_any(n, const ['kerang', 'clam', 'tiram', 'oyster', 'scallop'])) {
    return '🦪';
  }
  if (_any(n, const [
    'ikan',
    'fish',
    'salmon',
    'tuna',
    'lele',
    'nila',
    'tongkol',
    'tenggiri',
    'kembung',
    'teri',
    'bandeng',
    'kakap',
    'kerapu',
    'patin',
    'gurame',
    'mujair',
    'shark',
    'hiu',
    'sarden',
    'sardine',
    'mackerel',
  ])) {
    return '🐟';
  }
  // Staple rice dishes come after protein keywords so e.g. "Ikan Teri nasi"
  // (fish) and "Nasi ayam" (dish above) are not mislabelled as plain rice.
  if (_any(n, const ['nasi', 'beras', 'rice', 'ketupat', 'lontong'])) {
    return '🍚';
  }
  if (n.contains('tahu')) return '🫘';
  if (_any(n, const ['tempe', 'oncom'])) return '🧆';
  if (n.contains('jamur') || n.contains('mushroom')) return '🍄';
  if (n.contains('jagung') || n.contains('corn')) return '🌽';
  if (n.contains('kentang') || n.contains('potato')) return '🥔';
  if (_any(n, const ['ubi', 'singkong', 'ketela', 'cassava', 'sweet potato'])) {
    return '🍠';
  }
  if (_any(n, const [
    'sayur',
    'bayam',
    'kangkung',
    'sawi',
    'wortel',
    'brokoli',
    'kol',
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
    'vegetable',
    'spinach',
    'cabbage',
    'carrot',
    'lettuce',
  ])) {
    return '🥬';
  }

  // Fruit specifics before the generic fruit fallback.
  if (_any(n, const ['pisang', 'banana'])) return '🍌';
  if (_any(n, const ['apel', 'apple'])) return '🍎';
  if (_any(n, const ['jeruk', 'orange', 'lemon', 'nipis', 'lime'])) return '🍊';
  if (n.contains('semangka') || n.contains('watermelon')) return '🍉';
  if (n.contains('melon')) return '🍈';
  if (n.contains('mangga') || n.contains('mango')) return '🥭';
  if (n.contains('anggur') || n.contains('grape')) return '🍇';
  if (n.contains('nanas') || n.contains('pineapple')) return '🍍';
  if (_any(n, const ['stroberi', 'strawberry'])) return '🍓';
  if (n.contains('alpukat') || n.contains('avocado')) return '🥑';
  if (n.contains('kelapa') || n.contains('coconut')) return '🥥';
  if (n.contains('kiwi')) return '🥝';
  if (_any(n, const ['ceri', 'cherry'])) return '🍒';
  if (n.contains('pir') || n.contains('pear')) return '🍐';
  if (n.contains('persik') || n.contains('peach')) return '🍑';
  if (n.contains('delima') || n.contains('pomegranate')) return '🍎';
  if (n.contains('pepaya') || n.contains('papaya')) return '🥭';
  if (_any(n, const ['buah', 'fruit'])) return '🍎';

  // Drinks before dairy so "Kopi susu" / "Teh tarik" get their drink emoji.
  if (_any(n, const ['kopi', 'coffee', 'espresso', 'latte'])) return '☕';
  if (_any(n, const ['teh', 'tea'])) return '🍵';
  if (_any(n, const ['susu', 'milk', 'yogurt', 'yoghurt'])) return '🥛';
  if (_any(n, const ['keju', 'cheese'])) return '🧀';
  if (_any(n, const ['mentega', 'margarin', 'margarine', 'butter'])) {
    return '🧈';
  }
  if (_any(n, const ['coklat', 'cokelat', 'chocolate', 'cocoa'])) return '🍫';
  if (_any(n, const ['es krim', 'eskrim', 'ice cream'])) return '🍦';
  if (n.contains('donat') || n.contains('donut')) return '🍩';
  if (_any(n, const [
    'kue',
    'biskuit',
    'cookie',
    'kukis',
    'bolu',
    'cake',
    'pastry',
    'wafer',
  ])) {
    return '🍪';
  }
  if (n.contains('gula') || n.contains('sugar')) return '🍬';
  if (n.contains('madu') || n.contains('honey')) return '🍯';
  if (_any(n, const [
    'kacang',
    'almond',
    'kenari',
    'peanut',
    'nut',
    'kedelai',
  ])) {
    return '🥜';
  }
  if (_any(n, const ['cabe', 'cabai', 'chili', 'chilli', 'sambal'])) {
    return '🌶️';
  }
  if (_any(n, const [
    'bumbu',
    'garam',
    'salt',
    'merica',
    'pepper',
    'rempah',
    'spice',
  ])) {
    return '🧂';
  }
  if (_any(n, const ['minyak', 'oil', 'lemak', 'fat'])) return '🧈';
  if (_any(n, const ['air', 'water'])) return '💧';
  if (_any(n, const ['jus', 'juice'])) return '🧃';

  return _categoryEmoji(category) ?? '🍽️';
}

/// Emoji fallback for the 13 TKPI categories (plus a few OFF/curated labels).
String? _categoryEmoji(String? category) {
  final c = category?.trim().toLowerCase();
  if (c == null || c.isEmpty) return null;
  if (c.contains('serealia') ||
      c.contains('makanan pokok') ||
      c.contains('siap saji')) {
    return '🍚';
  }
  if (c.contains('umbi')) return '🥔';
  if (c.contains('kacang')) return '🫘';
  if (c.contains('sayur')) return '🥬';
  if (c.contains('buah')) return '🍎';
  if (c.contains('daging')) return '🥩';
  if (c.contains('ikan') ||
      c.contains('kerang') ||
      c.contains('udang') ||
      c.contains('seafood')) {
    return '🐟';
  }
  if (c.contains('telur')) return '🥚';
  if (c.contains('susu')) return '🥛';
  if (c.contains('minyak') || c.contains('lemak')) return '🧈';
  if (c.contains('bumbu')) return '🧂';
  if (c.contains('konfeksioneri') ||
      c.contains('kue') ||
      c.contains('camilan') ||
      c.contains('snack')) {
    return '🍪';
  }
  if (c.contains('minuman')) return '🥤';
  return null;
}

bool _any(String haystack, List<String> needles) {
  for (final needle in needles) {
    if (haystack.contains(needle)) return true;
  }
  return false;
}

/// Small Fuel-compatible pastel palette; the category (or name) picks one
/// deterministically so every food of a group shares a soft background tint.
const List<Color> _thumbnailTints = [
  Color(0xFFE9F9B8), // lime container
  Color(0xFFFFE4D4), // warm orange
  Color(0xFFDDEBFF), // soft blue
  Color(0xFFFFF0C7), // soft amber
  Color(0xFFEADFFF), // soft violet
  Color(0xFFD9F2E4), // soft green
];

/// Deterministic soft background tint for [category] (falling back to name).
Color foodTintFor({String? category, required String name}) {
  final key = (category?.trim().isNotEmpty ?? false)
      ? category!.trim().toLowerCase()
      : name.trim().toLowerCase();
  var hash = 0;
  for (final code in key.codeUnits) {
    hash = (hash * 31 + code) & 0x7fffffff;
  }
  return _thumbnailTints[hash % _thumbnailTints.length];
}
