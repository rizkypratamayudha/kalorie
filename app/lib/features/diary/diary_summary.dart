import '../../core/db/app_database.dart';
import '../../core/db/dao/entry_dao.dart';
import '../../core/db/enums.dart';

/// Pure aggregation of one diary day: totals plus entries grouped by meal.
class DiarySummary {
  DiarySummary._({required this.totals, required this.byMeal});

  factory DiarySummary.fromEntries(Iterable<Entry> entries) {
    var kcal = 0.0;
    var protein = 0.0;
    var carb = 0.0;
    var fat = 0.0;
    var count = 0;
    final byMeal = <Meal, List<Entry>>{
      for (final meal in Meal.values) meal: <Entry>[],
    };

    for (final entry in entries) {
      kcal += entry.kcal;
      protein += entry.protein;
      carb += entry.carb;
      fat += entry.fat;
      count++;
      byMeal[entry.meal]!.add(entry);
    }

    return DiarySummary._(
      totals: DailyTotals(
        kcal: kcal,
        protein: protein,
        carb: carb,
        fat: fat,
        entryCount: count,
      ),
      byMeal: byMeal,
    );
  }

  final DailyTotals totals;

  /// Entries per meal, in the order they came from the stream.
  final Map<Meal, List<Entry>> byMeal;

  List<Entry> entriesFor(Meal meal) => byMeal[meal] ?? const [];

  double subtotalKcal(Meal meal) =>
      entriesFor(meal).fold(0.0, (sum, entry) => sum + entry.kcal);

  bool get isEmpty => totals.entryCount == 0;
}
