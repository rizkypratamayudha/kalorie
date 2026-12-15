import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/core/nutrition/nutrition.dart';

NutritionInput _input({
  Sex sex = Sex.male,
  int age = 30,
  int heightCm = 175,
  double weightKg = 75,
  ActivityLevel activityLevel = ActivityLevel.moderate,
  GoalType goalType = GoalType.maintain,
  double? goalRateKgWeek,
}) {
  return NutritionInput(
    sex: sex,
    age: age,
    heightCm: heightCm,
    weightKg: weightKg,
    activityLevel: activityLevel,
    goalType: goalType,
    goalRateKgWeek: goalRateKgWeek,
  );
}

void main() {
  group('BMR (Mifflin-St Jeor)', () {
    test('computes the male constant (+5)', () {
      // 10*75 + 6.25*175 - 5*30 + 5 = 750 + 1093.75 - 150 + 5
      expect(
        bmrMifflinStJeor(
          sex: Sex.male,
          weightKg: 75,
          heightCm: 175,
          age: 30,
        ),
        closeTo(1698.75, 1e-9),
      );
    });

    test('computes the female constant (-161)', () {
      // 10*60 + 6.25*160 - 5*28 - 161 = 600 + 1000 - 140 - 161
      expect(
        bmrMifflinStJeor(
          sex: Sex.female,
          weightKg: 60,
          heightCm: 160,
          age: 28,
        ),
        closeTo(1299, 1e-9),
      );
    });
  });

  group('activity factors', () {
    const expected = {
      ActivityLevel.sedentary: 1.2,
      ActivityLevel.light: 1.375,
      ActivityLevel.moderate: 1.55,
      ActivityLevel.active: 1.725,
      ActivityLevel.very_active: 1.9,
    };

    test('exposes all five factors', () {
      expect(kActivityFactors, expected);
      for (final entry in expected.entries) {
        expect(activityFactor(entry.key), entry.value);
      }
    });

    test('multiplies BMR by each activity factor for TDEE', () {
      for (final entry in expected.entries) {
        final result = calculateNutrition(
          _input(activityLevel: entry.key),
        );
        expect(result.bmr, closeTo(1698.75, 1e-9));
        expect(result.tdee, closeTo(1698.75 * entry.value, 1e-9));
      }
    });
  });

  group('goal delta', () {
    // Male 30y, 175cm, 75kg, moderate: BMR 1698.75, TDEE 2633.0625.
    const tdee = 2633.0625;

    test('maintain keeps TDEE and ignores the rate', () {
      final withoutRate = calculateNutrition(_input());
      final withRate = calculateNutrition(
        _input(goalType: GoalType.maintain, goalRateKgWeek: 0.5),
      );

      expect(withoutRate.rawTargetKcal, closeTo(tdee, 1e-9));
      expect(withoutRate.targetKcal, 2633);
      expect(withRate, withoutRate);
      expect(withoutRate.floorClamped, isFalse);
      expect(withoutRate.floorKcal, 1500);
    });

    test('lose subtracts rate * 7700 / 7 per day', () {
      // 0.25 kg/week -> 275 kcal/day; 0.5 -> 550; 0.75 -> 825.
      final cases = {
        0.25: tdee - 275,
        0.5: tdee - 550,
        0.75: tdee - 825,
      };
      for (final entry in cases.entries) {
        final result = calculateNutrition(
          _input(goalType: GoalType.lose, goalRateKgWeek: entry.key),
        );
        expect(result.rawTargetKcal, closeTo(entry.value, 1e-9));
        expect(result.targetKcal, entry.value.round());
        expect(result.floorClamped, isFalse);
      }
    });

    test('gain adds rate * 7700 / 7 per day', () {
      final cases = {
        0.25: tdee + 275,
        0.5: tdee + 550,
      };
      for (final entry in cases.entries) {
        final result = calculateNutrition(
          _input(goalType: GoalType.gain, goalRateKgWeek: entry.key),
        );
        expect(result.rawTargetKcal, closeTo(entry.value, 1e-9));
        expect(result.targetKcal, entry.value.round());
        expect(result.floorClamped, isFalse);
      }
    });

    test('lists the supported rate options per goal', () {
      expect(rateOptionsFor(GoalType.lose), [0.25, 0.5, 0.75]);
      expect(rateOptionsFor(GoalType.gain), [0.25, 0.5]);
      expect(rateOptionsFor(GoalType.maintain), isEmpty);
    });
  });

  group('macros', () {
    test('male maintain example matches the documented algorithm', () {
      final result = calculateNutrition(_input());
      // target 2633; protein = round(1.6*75) = 120; fat = round(0.25*2633/9)
      // = round(73.14) = 73; remaining = 2633 - 480 - 657 = 1496; carb = 374.
      expect(result.targetKcal, 2633);
      expect(result.proteinG, 120);
      expect(result.fatG, 73);
      expect(result.carbG, 374);
      expect(result.macroKcal, 2633);
    });

    test('female sedentary lose example is floor clamped and consistent', () {
      final result = calculateNutrition(
        _input(
          sex: Sex.female,
          age: 28,
          heightCm: 160,
          weightKg: 60,
          activityLevel: ActivityLevel.sedentary,
          goalType: GoalType.lose,
          goalRateKgWeek: 0.5,
        ),
      );

      // BMR 1299, TDEE 1558.8, raw target 1008.8 -> clamped to 1200.
      expect(result.bmr, closeTo(1299, 1e-9));
      expect(result.tdee, closeTo(1558.8, 1e-9));
      expect(result.rawTargetKcal, closeTo(1008.8, 1e-9));
      expect(result.floorClamped, isTrue);
      expect(result.floorKcal, 1200);
      expect(result.targetKcal, 1200);
      expect(result.proteinG, 96);
      expect(result.fatG, 33);
      expect(result.carbG, 130);
      // 4*96 + 4*130 + 9*33 = 1201, within 1 kcal of the target.
      expect(result.macroKcal, 1201);
      expect((result.macroKcal - result.targetKcal).abs(), lessThanOrEqualTo(2));
    });

    test('macro invariants hold across a realistic input matrix', () {
      const weights = [45.0, 60.0, 75.0, 100.0];
      const heights = [150, 165, 180];
      const ages = [18, 30, 50, 70];

      for (final sex in Sex.values) {
        for (final weight in weights) {
          for (final height in heights) {
            for (final age in ages) {
              for (final activity in ActivityLevel.values) {
                for (final goal in GoalType.values) {
                  final rates = goal == GoalType.maintain
                      ? <double?>[null]
                      : rateOptionsFor(goal).cast<double?>();
                  for (final rate in rates) {
                    final result = calculateNutrition(
                      _input(
                        sex: sex,
                        age: age,
                        heightCm: height,
                        weightKg: weight,
                        activityLevel: activity,
                        goalType: goal,
                        goalRateKgWeek: rate,
                      ),
                    );
                    final reason =
                        'sex=${sex.name} weight=$weight height=$height '
                        'age=$age activity=${activity.name} '
                        'goal=${goal.name} rate=$rate';

                    expect(result.proteinG, (1.6 * weight).round(), reason: reason);
                    expect(
                      result.fatG,
                      (0.25 * result.targetKcal / 9).round(),
                      reason: reason,
                    );
                    expect(result.carbG, greaterThanOrEqualTo(0), reason: reason);
                    expect(result.proteinG, greaterThan(0), reason: reason);
                    expect(result.fatG, greaterThan(0), reason: reason);
                    expect(result.targetKcal, greaterThanOrEqualTo(result.floorKcal), reason: reason);
                    expect(
                      result.floorClamped,
                      result.rawTargetKcal < result.floorKcal,
                      reason: reason,
                    );
                    if (result.floorClamped) {
                      expect(result.targetKcal, result.floorKcal, reason: reason);
                    } else {
                      expect(result.targetKcal, result.rawTargetKcal.round(), reason: reason);
                    }
                    expect(
                      (result.macroKcal - result.targetKcal).abs(),
                      lessThanOrEqualTo(2),
                      reason: reason,
                    );
                  }
                }
              }
            }
          }
        }
      }
    });

    test('carbs stay non-negative even when protein and fat exceed target', () {
      // Extreme but schema-valid corner: 170 kg, 100 cm, 100 y, sedentary
      // female on an aggressive lose plan gets floored to 1200 kcal while
      // 4*protein + 9*fat alone exceed the target.
      final result = calculateNutrition(
        _input(
          sex: Sex.female,
          age: 100,
          heightCm: 100,
          weightKg: 170,
          activityLevel: ActivityLevel.sedentary,
          goalType: GoalType.lose,
          goalRateKgWeek: 0.75,
        ),
      );

      expect(result.floorClamped, isTrue);
      expect(result.targetKcal, 1200);
      expect(result.proteinG, 272);
      expect(result.carbG, 0);
      expect(result.macroKcal, greaterThan(result.targetKcal));
    });
  });

  group('safety floor (FR-03)', () {
    test('clamps women at 1200 kcal', () {
      final result = calculateNutrition(
        _input(
          sex: Sex.female,
          age: 20,
          heightCm: 150,
          weightKg: 45,
          activityLevel: ActivityLevel.sedentary,
          goalType: GoalType.lose,
          goalRateKgWeek: 0.75,
        ),
      );

      expect(result.rawTargetKcal, lessThan(1200));
      expect(result.floorClamped, isTrue);
      expect(result.floorKcal, kFemaleCalorieFloorKcal);
      expect(result.targetKcal, 1200);
    });

    test('clamps men at 1500 kcal', () {
      final result = calculateNutrition(
        _input(
          sex: Sex.male,
          age: 80,
          heightCm: 150,
          weightKg: 45,
          activityLevel: ActivityLevel.sedentary,
          goalType: GoalType.lose,
          goalRateKgWeek: 0.75,
        ),
      );

      expect(result.rawTargetKcal, lessThan(1500));
      expect(result.floorClamped, isTrue);
      expect(result.floorKcal, kMaleCalorieFloorKcal);
      expect(result.targetKcal, 1500);
    });

    test('never goes below the floor even for maintain and gain', () {
      // Very small BMR/TDEE: female 100 y, 100 cm, 20 kg, sedentary.
      // BMR 164, TDEE 196.8.
      for (final goal in GoalType.values) {
        final result = calculateNutrition(
          _input(
            sex: Sex.female,
            age: 100,
            heightCm: 100,
            weightKg: 20,
            activityLevel: ActivityLevel.sedentary,
            goalType: goal,
            goalRateKgWeek: goal == GoalType.maintain ? null : 0.25,
          ),
        );
        expect(result.floorClamped, isTrue, reason: goal.name);
        expect(result.targetKcal, 1200, reason: goal.name);
        expect(result.targetKcal, greaterThanOrEqualTo(result.floorKcal));
      }
    });

    test('does not clamp when the raw target is at or above the floor', () {
      final result = calculateNutrition(
        _input(
          sex: Sex.female,
          age: 28,
          heightCm: 160,
          weightKg: 60,
          activityLevel: ActivityLevel.sedentary,
          goalType: GoalType.maintain,
        ),
      );

      // TDEE 1558.8 -> 1559.
      expect(result.rawTargetKcal, closeTo(1558.8, 1e-9));
      expect(result.floorClamped, isFalse);
      expect(result.targetKcal, 1559);
    });
  });

  group('validation', () {
    test('rejects age outside 13..100', () {
      expect(() => calculateNutrition(_input(age: 12)), throwsArgumentError);
      expect(() => calculateNutrition(_input(age: 101)), throwsArgumentError);
    });

    test('rejects height outside 100..250', () {
      expect(() => calculateNutrition(_input(heightCm: 99)), throwsArgumentError);
      expect(() => calculateNutrition(_input(heightCm: 251)), throwsArgumentError);
    });

    test('rejects weight outside 20..400 or non-finite', () {
      expect(() => calculateNutrition(_input(weightKg: 19.9)), throwsArgumentError);
      expect(() => calculateNutrition(_input(weightKg: 400.1)), throwsArgumentError);
      expect(() => calculateNutrition(_input(weightKg: double.nan)), throwsArgumentError);
      expect(() => calculateNutrition(_input(weightKg: double.infinity)), throwsArgumentError);
    });

    test('requires a supported rate for lose and gain', () {
      expect(
        () => calculateNutrition(_input(goalType: GoalType.lose)),
        throwsArgumentError,
      );
      expect(
        () => calculateNutrition(_input(goalType: GoalType.gain)),
        throwsArgumentError,
      );
      expect(
        () => calculateNutrition(
          _input(goalType: GoalType.lose, goalRateKgWeek: 0.3),
        ),
        throwsArgumentError,
      );
      expect(
        () => calculateNutrition(
          _input(goalType: GoalType.lose, goalRateKgWeek: 0.5),
        ),
        returnsNormally,
      );
      expect(
        () => calculateNutrition(
          _input(goalType: GoalType.gain, goalRateKgWeek: 0.75),
        ),
        throwsArgumentError,
      );
      expect(
        () => calculateNutrition(
          _input(goalType: GoalType.gain, goalRateKgWeek: 0),
        ),
        throwsArgumentError,
      );
      expect(
        () => calculateNutrition(
          _input(goalType: GoalType.lose, goalRateKgWeek: double.nan),
        ),
        throwsArgumentError,
      );
    });

    test('accepts the exact boundaries', () {
      final result = calculateNutrition(
        _input(
          sex: Sex.male,
          age: 13,
          heightCm: 250,
          weightKg: 400,
          activityLevel: ActivityLevel.very_active,
          goalType: GoalType.gain,
          goalRateKgWeek: 0.5,
        ),
      );
      expect(result.floorClamped, isFalse);
      expect(result.targetKcal, greaterThan(0));
    });
  });

  group('birth date helpers', () {
    final today = DateTime(2026, 12, 15);

    test('approximateBirthDate shifts the year by the age', () {
      expect(approximateBirthDate(28, now: today), DateTime(1998, 12, 15));
      expect(approximateBirthDate(13, now: today), DateTime(2013, 12, 15));
      expect(approximateBirthDate(100, now: today), DateTime(1926, 12, 15));
    });

    test('approximateBirthDate rejects out-of-range ages', () {
      expect(() => approximateBirthDate(12, now: today), throwsArgumentError);
      expect(() => approximateBirthDate(101, now: today), throwsArgumentError);
    });

    test('ageFromBirthDate counts completed years', () {
      expect(ageFromBirthDate(DateTime(1998, 12, 15), today: today), 28);
      // The day before the birthday.
      expect(ageFromBirthDate(DateTime(1998, 12, 16), today: today), 27);
      // The day after the birthday.
      expect(ageFromBirthDate(DateTime(1998, 12, 14), today: today), 28);
    });

    test('round-trips the onboarding approximation', () {
      for (final age in [13, 28, 45, 100]) {
        final birthDate = approximateBirthDate(age, now: today);
        expect(ageFromBirthDate(birthDate, today: today), age, reason: '$age');
      }
    });
  });
}
