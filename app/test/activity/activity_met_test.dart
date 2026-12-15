import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/features/activity/activity_met.dart';

void main() {
  test('presets have unique keys and positive MET values', () {
    final keys = <String>{};
    for (final preset in kActivityPresets) {
      expect(preset.key, isNotEmpty);
      expect(keys.add(preset.key), isTrue, reason: 'duplicate ${preset.key}');
      expect(preset.name, isNotEmpty);
      expect(preset.met, greaterThan(0));
    }
    expect(activityPresetByKey('running')?.met, 8.0);
    expect(activityPresetByKey('missing'), isNull);
  });

  test('estimates and rounds calories from MET, weight and minutes', () {
    expect(
      estimateCaloriesBurned(met: 4, weightKg: 70, durationMin: 30),
      closeTo(140, 1e-9),
    );
    expect(
      roundCaloriesBurned(met: 3, weightKg: 70.5, durationMin: 45),
      159,
    );
    expect(
      roundCaloriesBurned(met: 8, weightKg: 70, durationMin: 30),
      280,
    );
  });

  test('parses and validates duration input', () {
    expect(parseDurationInput('30'), 30);
    expect(parseDurationInput(' 45 '), 45);
    expect(parseDurationInput('0'), 0);
    expect(parseDurationInput('abc'), isNull);
    expect(parseDurationInput('3.5'), isNull);

    expect(validateDurationInput('30'), isNull);
    expect(validateDurationInput('1'), isNull);
    expect(validateDurationInput('1440'), isNull);
    expect(validateDurationInput(''), 'Durasi wajib diisi.');
    expect(
      validateDurationInput('abc'),
      'Masukkan durasi dalam menit (angka bulat).',
    );
    expect(
      validateDurationInput('0'),
      'Durasi harus antara 1 dan 1.440 menit.',
    );
    expect(
      validateDurationInput('1441'),
      'Durasi harus antara 1 dan 1.440 menit.',
    );
  });
}
