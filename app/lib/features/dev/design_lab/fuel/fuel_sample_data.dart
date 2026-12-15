import 'package:material_ui/material_ui.dart';

/// Static sample data for the Fuel design lab (no database, no providers).
///
/// Indonesian copy and id-ID numbers mirror the production content in
/// `docs/plans/ui-design.md`; everything here is illustrative only.
@immutable
class FuelMealItem {
  const FuelMealItem({
    required this.name,
    required this.portion,
    required this.kcal,
  });

  final String name;
  final String portion;
  final int kcal;
}

@immutable
class FuelMealLog {
  const FuelMealLog({required this.label, required this.items});

  final String label;
  final List<FuelMealItem> items;

  int get subtotalKcal => items.fold(0, (sum, item) => sum + item.kcal);
}

@immutable
class FuelQuickFood {
  const FuelQuickFood({
    required this.name,
    required this.lastPortion,
    required this.kcal,
  });

  final String name;
  final String lastPortion;
  final int kcal;
}

@immutable
class FuelFoodResult {
  const FuelFoodResult({
    required this.name,
    required this.kcalPer100g,
    required this.sourceTag,
  });

  final String name;
  final int kcalPer100g;
  final String sourceTag;
}

abstract final class FuelSampleData {
  static const String dateLabel = 'Selasa, 15 Des';
  static const String streakLabel = '12 hari';

  static const int targetKcal = 2100;
  static const int consumedKcal = 1480;
  static const int remainingKcal = targetKcal - consumedKcal;
  static const double targetFraction = consumedKcal / targetKcal;

  static const int proteinG = 78;
  static const int proteinTargetG = 105;
  static const int carbG = 160;
  static const int carbTargetG = 230;
  static const int fatG = 52;
  static const int fatTargetG = 70;
  static const double waterL = 1.2;
  static const double waterTargetL = 2.5;

  /// Eight small dots in the water tile; four are filled at 1,2 L.
  static const int waterDotCount = 8;

  /// Sarapan 420 + Makan siang 680 + Camilan 0 + Makan malam 380 = 1.480.
  ///
  /// Makan malam keeps the 380 total from the brief with rice at 1,5 centong
  /// (195 kkal, consistent with 1 centong = 130 kkal at breakfast).
  static const List<FuelMealLog> meals = [
    FuelMealLog(
      label: 'Sarapan',
      items: [
        FuelMealItem(name: 'Nasi putih', portion: '1 centong', kcal: 130),
        FuelMealItem(name: 'Telur dadar', portion: '1 butir', kcal: 78),
        FuelMealItem(name: 'Kopi susu', portion: '1 gelas', kcal: 90),
        FuelMealItem(name: 'Pisang ambon', portion: '1 buah', kcal: 122),
      ],
    ),
    FuelMealLog(
      label: 'Makan siang',
      items: [
        FuelMealItem(name: 'Nasi putih', portion: '2 centong', kcal: 260),
        FuelMealItem(name: 'Ayam goreng', portion: '1 potong', kcal: 300),
        FuelMealItem(name: 'Sayur sop', portion: '1 mangkuk', kcal: 120),
      ],
    ),
    FuelMealLog(label: 'Camilan', items: []),
    FuelMealLog(
      label: 'Makan malam',
      items: [
        FuelMealItem(name: 'Nasi putih', portion: '1,5 centong', kcal: 195),
        FuelMealItem(name: 'Tempe orek', portion: '1 porsi', kcal: 110),
        FuelMealItem(name: 'Tumis kangkung', portion: '1 mangkuk', kcal: 75),
      ],
    ),
  ];

  static const List<FuelQuickFood> quickFoods = [
    FuelQuickFood(name: 'Nasi putih', lastPortion: '1,5 centong', kcal: 195),
    FuelQuickFood(name: 'Telur dadar', lastPortion: '1 butir', kcal: 78),
    FuelQuickFood(name: 'Kopi susu', lastPortion: '1 gelas', kcal: 90),
    FuelQuickFood(name: 'Ayam goreng', lastPortion: '1 potong', kcal: 300),
  ];

  static const List<String> categories = [
    'Semua',
    'Nasi',
    'Lauk',
    'Sayur',
    'Buah',
    'Minuman',
  ];

  static const List<FuelFoodResult> searchResults = [
    FuelFoodResult(name: 'Nasi putih', kcalPer100g: 180, sourceTag: 'TKPI'),
    FuelFoodResult(name: 'Nasi goreng', kcalPer100g: 168, sourceTag: 'TKPI'),
    FuelFoodResult(name: 'Nasi rames', kcalPer100g: 155, sourceTag: 'TKPI'),
    FuelFoodResult(name: 'Nasi tim', kcalPer100g: 120, sourceTag: 'TKPI'),
  ];

  // Portion screen sample: Nasi goreng, 168 kkal / 100 g.
  static const String portionFoodName = 'Nasi goreng';
  static const int portionKcalPer100g = 168;
  static const double portionProteinPer100g = 4;
  static const double portionCarbPer100g = 24;
  static const double portionFatPer100g = 6;
  static const double portionInitialGrams = 300;

  static const List<String> portionMeals = [
    'Sarapan',
    'Makan siang',
    'Makan malam',
    'Camilan',
  ];
}
