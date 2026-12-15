/// Energy and macronutrient estimation for onboarding and profile editing
/// (PRD §7.1, FR-02, FR-03).
///
/// Pure Dart, deterministic and free of Flutter imports so the formulas can be
/// unit tested on their own and reused from any layer.
///
/// ### Formulas
///
/// * **BMR** (Mifflin-St Jeor):
///   `10 × kg + 6.25 × cm − 5 × age + (5 pria / −161 wanita)`.
/// * **TDEE** = BMR × activity factor
///   (1.2 / 1.375 / 1.55 / 1.725 / 1.9).
/// * **Goal delta**: 1 kg of body fat is approximated as 7700 kcal, so the
///   daily adjustment is `goalRateKgWeek × 7700 / 7` kcal. It is subtracted
///   for [GoalType.lose], added for [GoalType.gain] and zero for
///   [GoalType.maintain].
/// * **Safety floor** (FR-03): the target is never below 1.200 kcal for women
///   or 1.500 kcal for men. When the raw target is below the floor it is
///   clamped and [NutritionResult.floorClamped] is `true` so the UI can show a
///   note. This also applies to maintain/gain plans when the TDEE itself is
///   below the floor.
/// * **Macros**:
///   - protein = `1.6 g/kg` body weight,
///   - fat = `25%` of target kcal ÷ 9,
///   - carbohydrate = the remaining kcal ÷ 4.
///
///   Each gram value is rounded to the nearest whole gram with Dart's
///   `round()` (halves away from zero). Protein and fat are rounded first;
///   carbs then take `(targetKcal − 4 × proteinG − 9 × fatG) / 4`, rounded to
///   the nearest gram and clamped at zero. That makes the rounding error of
///   carbs land on the carbohydrate bucket: for normal inputs
///   `|4P + 4C + 9F − targetKcal| ≤ 2 kcal`. In the pathological corner where
///   `4 × proteinG + 9 × fatG` already exceeds the (floored) target — only
///   possible with a very high body weight combined with a low target — carbs
///   stay at 0 and the macro calories exceed the target because protein and
///   the 25% fat share are kept as specified.
library;

import '../db/enums.dart';

/// Inclusive input bounds accepted by [calculateNutrition].
///
/// They mirror the onboarding form and the `profiles` / `weight_logs` check
/// constraints in `tech-stack.md` §6.1.
abstract final class NutritionBounds {
  static const int minAge = 13;
  static const int maxAge = 100;
  static const int minHeightCm = 100;
  static const int maxHeightCm = 250;
  static const double minWeightKg = 20;
  static const double maxWeightKg = 400;
}

/// Minimum daily calorie target for women (FR-03).
const int kFemaleCalorieFloorKcal = 1200;

/// Minimum daily calorie target for men (FR-03).
const int kMaleCalorieFloorKcal = 1500;

/// Energy content of one kilogram of body fat, used for the goal delta.
const double kKcalPerKgBodyFat = 7700;

/// Protein target in grams per kilogram of body weight.
const double kProteinGramsPerKg = 1.6;

/// Share of the target calories that comes from fat.
const double kFatCalorieShare = 0.25;

/// Activity multipliers applied to the BMR.
const Map<ActivityLevel, double> kActivityFactors = {
  ActivityLevel.sedentary: 1.2,
  ActivityLevel.light: 1.375,
  ActivityLevel.moderate: 1.55,
  ActivityLevel.active: 1.725,
  ActivityLevel.very_active: 1.9,
};

/// Weekly weight-change rates offered for [GoalType.lose], in kg/week.
const List<double> kLoseRateOptionsKgWeek = [0.25, 0.5, 0.75];

/// Weekly weight-change rates offered for [GoalType.gain], in kg/week.
const List<double> kGainRateOptionsKgWeek = [0.25, 0.5];

/// Activity multiplier for [level].
double activityFactor(ActivityLevel level) => kActivityFactors[level]!;

/// Daily calorie floor for [sex].
int calorieFloorKcal(Sex sex) => switch (sex) {
  Sex.male => kMaleCalorieFloorKcal,
  Sex.female => kFemaleCalorieFloorKcal,
};

/// Weekly rate options offered by the UI for [goal].
///
/// Empty for [GoalType.maintain], which has no rate.
List<double> rateOptionsFor(GoalType goal) => switch (goal) {
  GoalType.lose => kLoseRateOptionsKgWeek,
  GoalType.gain => kGainRateOptionsKgWeek,
  GoalType.maintain => const [],
};

const double _epsilon = 1e-9;

/// Inputs of [calculateNutrition].
///
/// Constructing an input does not validate it; [calculateNutrition] throws an
/// [ArgumentError] when a value is out of range (see [NutritionBounds] and
/// [rateOptionsFor]).
class NutritionInput {
  const NutritionInput({
    required this.sex,
    required this.age,
    required this.heightCm,
    required this.weightKg,
    required this.activityLevel,
    required this.goalType,
    this.goalRateKgWeek,
  });

  final Sex sex;

  /// Age in completed years, [NutritionBounds.minAge]..[NutritionBounds.maxAge].
  final int age;

  /// Height in centimetres, 100..250.
  final int heightCm;

  /// Body weight in kilograms, 20..400.
  final double weightKg;

  final ActivityLevel activityLevel;
  final GoalType goalType;

  /// Weekly goal rate in kg for [GoalType.lose] / [GoalType.gain]; must be one
  /// of [rateOptionsFor] for the chosen goal. Ignored (and may be `null`) for
  /// [GoalType.maintain].
  final double? goalRateKgWeek;

  @override
  String toString() =>
      'NutritionInput(sex: ${sex.name}, age: $age, heightCm: $heightCm, '
      'weightKg: $weightKg, activityLevel: ${activityLevel.name}, '
      'goalType: ${goalType.name}, goalRateKgWeek: $goalRateKgWeek)';
}

/// Output of [calculateNutrition].
class NutritionResult {
  const NutritionResult({
    required this.bmr,
    required this.tdee,
    required this.rawTargetKcal,
    required this.targetKcal,
    required this.proteinG,
    required this.carbG,
    required this.fatG,
    required this.floorClamped,
    required this.floorKcal,
  });

  /// Basal metabolic rate in kcal/day (unrounded).
  final double bmr;

  /// Total daily energy expenditure in kcal/day (unrounded).
  final double tdee;

  /// Target before rounding and before the safety floor was applied.
  final double rawTargetKcal;

  /// Daily calorie target in whole kcal, never below [floorKcal].
  final int targetKcal;

  /// Daily protein target in whole grams.
  final int proteinG;

  /// Daily carbohydrate target in whole grams (non-negative).
  final int carbG;

  /// Daily fat target in whole grams.
  final int fatG;

  /// Whether [rawTargetKcal] was below [floorKcal] and got clamped.
  final bool floorClamped;

  /// The safety floor that applies to this sex: 1.200 (female) / 1.500 (male).
  final int floorKcal;

  /// Calories implied by the rounded macro targets (`4P + 4C + 9F`).
  int get macroKcal => proteinG * 4 + carbG * 4 + fatG * 9;

  @override
  bool operator ==(Object other) {
    return other is NutritionResult &&
        other.bmr == bmr &&
        other.tdee == tdee &&
        other.rawTargetKcal == rawTargetKcal &&
        other.targetKcal == targetKcal &&
        other.proteinG == proteinG &&
        other.carbG == carbG &&
        other.fatG == fatG &&
        other.floorClamped == floorClamped &&
        other.floorKcal == floorKcal;
  }

  @override
  int get hashCode => Object.hash(
    bmr,
    tdee,
    rawTargetKcal,
    targetKcal,
    proteinG,
    carbG,
    fatG,
    floorClamped,
    floorKcal,
  );

  @override
  String toString() =>
      'NutritionResult(bmr: $bmr, tdee: $tdee, rawTargetKcal: $rawTargetKcal, '
      'targetKcal: $targetKcal, proteinG: $proteinG, carbG: $carbG, '
      'fatG: $fatG, floorClamped: $floorClamped, floorKcal: $floorKcal)';
}

/// Mifflin-St Jeor basal metabolic rate in kcal/day.
double bmrMifflinStJeor({
  required Sex sex,
  required double weightKg,
  required double heightCm,
  required int age,
}) {
  final base = 10 * weightKg + 6.25 * heightCm - 5 * age;
  return sex == Sex.male ? base + 5 : base - 161;
}

/// Validates [input] and throws an [ArgumentError] describing the first
/// problem found.
void _validate(NutritionInput input) {
  if (input.age < NutritionBounds.minAge ||
      input.age > NutritionBounds.maxAge) {
    throw ArgumentError.value(
      input.age,
      'age',
      'must be between ${NutritionBounds.minAge} and '
          '${NutritionBounds.maxAge}',
    );
  }
  if (input.heightCm < NutritionBounds.minHeightCm ||
      input.heightCm > NutritionBounds.maxHeightCm) {
    throw ArgumentError.value(
      input.heightCm,
      'heightCm',
      'must be between ${NutritionBounds.minHeightCm} and '
          '${NutritionBounds.maxHeightCm}',
    );
  }
  if (!input.weightKg.isFinite ||
      input.weightKg < NutritionBounds.minWeightKg ||
      input.weightKg > NutritionBounds.maxWeightKg) {
    throw ArgumentError.value(
      input.weightKg,
      'weightKg',
      'must be a finite number between ${NutritionBounds.minWeightKg} and '
          '${NutritionBounds.maxWeightKg}',
    );
  }
  if (input.goalType == GoalType.maintain) {
    return;
  }

  final rate = input.goalRateKgWeek;
  if (rate == null) {
    throw ArgumentError.notNull('goalRateKgWeek');
  }
  if (!rate.isFinite || rate <= 0) {
    throw ArgumentError.value(
      rate,
      'goalRateKgWeek',
      'must be a finite positive number',
    );
  }
  final allowed = rateOptionsFor(input.goalType);
  final supported = allowed.any((option) => (option - rate).abs() < _epsilon);
  if (!supported) {
    throw ArgumentError.value(
      rate,
      'goalRateKgWeek',
      'must be one of $allowed for ${input.goalType.name}',
    );
  }
}

/// Computes BMR, TDEE, calorie target and macro targets for [input].
///
/// See the library documentation for the exact formulas, rounding and safety
/// floor. Throws an [ArgumentError] when a value is outside [NutritionBounds]
/// or the goal rate is missing/unsupported.
NutritionResult calculateNutrition(NutritionInput input) {
  _validate(input);

  final bmr = bmrMifflinStJeor(
    sex: input.sex,
    weightKg: input.weightKg,
    heightCm: input.heightCm.toDouble(),
    age: input.age,
  );
  final tdee = bmr * activityFactor(input.activityLevel);

  final double dailyDelta;
  switch (input.goalType) {
    case GoalType.lose:
      dailyDelta = -input.goalRateKgWeek! * kKcalPerKgBodyFat / 7;
    case GoalType.gain:
      dailyDelta = input.goalRateKgWeek! * kKcalPerKgBodyFat / 7;
    case GoalType.maintain:
      dailyDelta = 0;
  }
  final rawTarget = tdee + dailyDelta;

  final floor = calorieFloorKcal(input.sex);
  final floorClamped = rawTarget < floor;
  final targetKcal = floorClamped ? floor : rawTarget.round();

  // Protein first, then fat as 25% of the final target, then carbs absorb the
  // remaining calories and the gram rounding error.
  final proteinG = (kProteinGramsPerKg * input.weightKg).round();
  final fatG = (kFatCalorieShare * targetKcal / 9).round();
  final remainingKcal = targetKcal - 4 * proteinG - 9 * fatG;
  final carbG = remainingKcal <= 0 ? 0 : (remainingKcal / 4).round();

  return NutritionResult(
    bmr: bmr,
    tdee: tdee,
    rawTargetKcal: rawTarget,
    targetKcal: targetKcal,
    proteinG: proteinG < 0 ? 0 : proteinG,
    carbG: carbG,
    fatG: fatG < 0 ? 0 : fatG,
    floorClamped: floorClamped,
    floorKcal: floor,
  );
}

/// Approximate birth date for onboarding, where the user enters an age
/// (13..100) instead of a full date of birth.
///
/// Returns `DateTime(now.year - age, now.month, now.day)` in local time, i.e.
/// the person is assumed to have their birthday today. On 29 February in a
/// non-leap target year `DateTime` normalises the date to 1 March. Throws an
/// [ArgumentError] when [age] is outside [NutritionBounds.minAge]..
/// [NutritionBounds.maxAge].
DateTime approximateBirthDate(int age, {DateTime? now}) {
  if (age < NutritionBounds.minAge || age > NutritionBounds.maxAge) {
    throw ArgumentError.value(
      age,
      'age',
      'must be between ${NutritionBounds.minAge} and '
          '${NutritionBounds.maxAge}',
    );
  }
  final reference = now ?? DateTime.now();
  return DateTime(reference.year - age, reference.month, reference.day);
}

/// Completed years between [birthDate] and [today] (defaults to now).
///
/// Used to prefill the age field when editing a profile (FR-04). A person born
/// on 29 February is treated as having their birthday on 1 March in non-leap
/// years, matching [approximateBirthDate].
int ageFromBirthDate(DateTime birthDate, {DateTime? today}) {
  final reference = today ?? DateTime.now();
  var age = reference.year - birthDate.year;
  final hadBirthdayThisYear =
      reference.month > birthDate.month ||
      (reference.month == birthDate.month && reference.day >= birthDate.day);
  if (!hadBirthdayThisYear) {
    age--;
  }
  return age;
}
