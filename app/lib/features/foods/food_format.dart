import 'package:intl/intl.dart';

import '../../core/db/app_database.dart';
import '../../core/db/enums.dart';

/// Indonesian formatting helpers for the diary and food features.
///
/// Numbers follow `ui-design.md` §9: thousands separator `.` and decimal comma
/// (`1.850 kkal`, `1,5 centong`, `150 g`).

final NumberFormat _thousands = NumberFormat.decimalPattern('id_ID');
final NumberFormat _decimal = NumberFormat('0.##', 'id_ID');
final DateFormat _diaryDateFormat = DateFormat('EEEE, d MMM', 'id_ID');

/// Formats a calorie value with thousands separators and no unit (`1.850`).
String formatKcalNumber(num value) => _thousands.format(value.round());

/// Formats calories with the `kkal` suffix (`1.850 kkal`).
String formatKcal(num value) => '${formatKcalNumber(value)} kkal';

/// Formats an at-most-two-decimal number with an Indonesian decimal comma.
String formatQuantity(num value) => _decimal.format(value);

/// Formats grams (`150 g`, `12,5 g`).
String formatGrams(num value) => '${formatQuantity(value)} g';

/// Meal labels used across the diary and portion sheet.
String mealLabel(Meal meal) => switch (meal) {
  Meal.breakfast => 'Sarapan',
  Meal.lunch => 'Makan siang',
  Meal.dinner => 'Makan malam',
  Meal.snack => 'Camilan',
};

/// Portion text of a stored entry: its label when present, otherwise grams.
String entryPortionText(Entry entry) =>
    entry.portionLabel ?? formatGrams(entry.qtyG);

/// Default meal for a new entry based on the time of day:
/// before 11 sarapan, 11–15 makan siang, 15–18 camilan, else makan malam.
Meal defaultMealForTime(DateTime time) {
  final hour = time.hour;
  if (hour < 11) return Meal.breakfast;
  if (hour < 15) return Meal.lunch;
  if (hour < 18) return Meal.snack;
  return Meal.dinner;
}

/// Parses a `meal` query parameter, or returns `null` when unknown/absent.
Meal? mealFromQuery(String? value) {
  if (value == null) return null;
  for (final meal in Meal.values) {
    if (meal.name == value) return meal;
  }
  return null;
}

/// Formats a diary day as `Selasa, 15 Des`.
String formatDiaryDate(DateTime day) {
  final formatted = _diaryDateFormat.format(day);
  if (formatted.isEmpty) return formatted;
  return formatted[0].toUpperCase() + formatted.substring(1);
}
