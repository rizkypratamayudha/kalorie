/// MET-based calorie-burn estimation and activity presets.
///
/// Pure Dart so the math can be unit tested without Flutter or a database.
/// One MET is roughly 1 kcal per kilogram of body weight per hour, so:
/// `kcal = MET x weightKg x (durationMin / 60)`.
library;

class ActivityPreset {
  const ActivityPreset({
    required this.key,
    required this.name,
    required this.met,
  });

  final String key;
  final String name;
  final double met;
}

/// Common activities with moderate-effort MET values (Compendium-style
/// approximations). Kept as snapshots on logged rows, so editing these later
/// never changes history.
const List<ActivityPreset> kActivityPresets = [
  ActivityPreset(key: 'walking_slow', name: 'Jalan santai', met: 3.0),
  ActivityPreset(key: 'walking_fast', name: 'Jalan cepat', met: 4.3),
  ActivityPreset(key: 'running', name: 'Lari', met: 8.0),
  ActivityPreset(key: 'cycling', name: 'Bersepeda', met: 6.8),
  ActivityPreset(key: 'swimming', name: 'Berenang', met: 5.8),
  ActivityPreset(key: 'strength', name: 'Angkat beban', met: 3.5),
  ActivityPreset(key: 'yoga', name: 'Yoga', met: 2.5),
  ActivityPreset(key: 'aerobics', name: 'Senam aerobik', met: 5.0),
  ActivityPreset(key: 'jump_rope', name: 'Lompat tali', met: 10.0),
  ActivityPreset(key: 'badminton', name: 'Bulu tangkis', met: 5.5),
  ActivityPreset(key: 'football', name: 'Sepak bola', met: 7.0),
  ActivityPreset(key: 'basketball', name: 'Basket', met: 6.5),
  ActivityPreset(key: 'cleaning', name: 'Bersih-bersih rumah', met: 3.3),
  ActivityPreset(key: 'gardening', name: 'Berkebun', met: 3.8),
  ActivityPreset(key: 'stairs', name: 'Naik tangga', met: 8.0),
];

ActivityPreset? activityPresetByKey(String key) {
  for (final preset in kActivityPresets) {
    if (preset.key == key) return preset;
  }
  return null;
}

const int kMinActivityDurationMin = 1;
const int kMaxActivityDurationMin = 1440;

final RegExp _durationPattern = RegExp(r'^\d+$');

/// Estimated calories burned for [met], [weightKg] and [durationMin] (unrounded).
double estimateCaloriesBurned({
  required double met,
  required double weightKg,
  required int durationMin,
}) {
  return met * weightKg * (durationMin / 60);
}

/// Rounded whole-kcal estimate stored on an activity row.
int roundCaloriesBurned({
  required double met,
  required double weightKg,
  required int durationMin,
}) {
  final value = estimateCaloriesBurned(
    met: met,
    weightKg: weightKg,
    durationMin: durationMin,
  );
  return value.isFinite ? value.round() : 0;
}

/// Parses duration input in whole minutes, or returns `null` when malformed.
int? parseDurationInput(String raw) {
  final trimmed = raw.trim();
  if (!_durationPattern.hasMatch(trimmed)) return null;
  return int.tryParse(trimmed);
}

/// Returns an Indonesian inline error for a duration input, or `null` if valid.
String? validateDurationInput(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return 'Durasi wajib diisi.';
  final value = parseDurationInput(trimmed);
  if (value == null) return 'Masukkan durasi dalam menit (angka bulat).';
  if (value < kMinActivityDurationMin || value > kMaxActivityDurationMin) {
    return 'Durasi harus antara 1 dan 1.440 menit.';
  }
  return null;
}
