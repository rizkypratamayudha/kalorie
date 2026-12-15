import 'package:intl/intl.dart';

import '../../../core/db/enums.dart';

/// Indonesian copy and number formatting helpers for the onboarding wizard.
///
/// Numbers follow `ui-design.md` §9: thousands separator `.` and decimal comma
/// (e.g. `2.100 kkal`, `0,5 kg / minggu`).

final NumberFormat _thousands = NumberFormat.decimalPattern('id_ID');
final NumberFormat _decimal = NumberFormat('0.##', 'id_ID');

/// Formats whole calories as `1.850 kkal`.
String formatKcal(int kcal) => '${_thousands.format(kcal)} kkal';

/// Formats a weekly rate as `0,5 kg / minggu`.
String formatWeeklyRate(double kgPerWeek) =>
    '${_decimal.format(kgPerWeek)} kg / minggu';

/// Formats a decimal number with Indonesian decimal comma (`0,25`).
String formatDecimalId(double value) => _decimal.format(value);

/// Formats a weight in kilograms (`68,4 kg`).
String formatWeightKg(double kg) => '${_decimal.format(kg)} kg';

String sexLabel(Sex sex) => switch (sex) {
  Sex.male => 'Laki-laki',
  Sex.female => 'Perempuan',
};

String activityLabel(ActivityLevel level) => switch (level) {
  ActivityLevel.sedentary => 'Minim gerak',
  ActivityLevel.light => 'Ringan',
  ActivityLevel.moderate => 'Sedang',
  ActivityLevel.active => 'Aktif',
  ActivityLevel.very_active => 'Sangat aktif',
};

String activityDescription(ActivityLevel level) => switch (level) {
  ActivityLevel.sedentary =>
    'Banyak duduk, hampir tidak berolahraga. Contoh: kerja kantor, jarang jalan kaki.',
  ActivityLevel.light =>
    'Olahraga ringan 1–3 hari per minggu. Contoh: jalan cepat, bersepeda santai.',
  ActivityLevel.moderate =>
    'Olahraga sedang 3–5 hari per minggu. Contoh: lari ringan, angkat beban.',
  ActivityLevel.active =>
    'Olahraga berat 6–7 hari per minggu. Contoh: latihan intens, olahraga kompetisi.',
  ActivityLevel.very_active =>
    'Pekerjaan fisik berat atau latihan intens setiap hari. Contoh: kuli bangunan, atlet.',
};

String goalLabel(GoalType goal) => switch (goal) {
  GoalType.lose => 'Turunkan berat badan',
  GoalType.maintain => 'Jaga berat badan',
  GoalType.gain => 'Naikkan berat badan',
};

String goalDescription(GoalType goal) => switch (goal) {
  GoalType.lose => 'Target kalori di bawah kebutuhan harian.',
  GoalType.maintain => 'Target kalori sama dengan kebutuhan harian.',
  GoalType.gain => 'Target kalori di atas kebutuhan harian.',
};

/// Short helper text for a weekly rate option.
String rateDescription(GoalType goal, double rateKgWeek) {
  if (goal == GoalType.gain) {
    return rateKgWeek <= 0.25
        ? 'Bertahap dan terkendali'
        : 'Cepat, butuh konsistensi tinggi';
  }
  if (rateKgWeek <= 0.25) return 'Pelan dan mudah dijalani';
  if (rateKgWeek <= 0.5) return 'Seimbang dan umum';
  return 'Cepat, butuh konsistensi tinggi';
}

/// Weekly goal line for the result screen, e.g. `turun 0,5 kg / minggu`.
String weeklyGoalText(GoalType goal, double? rateKgWeek) {
  switch (goal) {
    case GoalType.lose:
      return 'turun ${formatWeeklyRate(rateKgWeek ?? 0.5)}';
    case GoalType.gain:
      return 'naik ${formatWeeklyRate(rateKgWeek ?? 0.25)}';
    case GoalType.maintain:
      return 'menjaga berat badan';
  }
}
