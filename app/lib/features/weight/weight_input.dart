/// Input parsing and validation for the daily weight log.
library;

/// Smallest accepted weight in kilograms (mirrors the DB CHECK constraint).
const double minWeightKg = 20;

/// Largest accepted weight in kilograms (mirrors the DB CHECK constraint).
const double maxWeightKg = 400;

final RegExp _weightPattern = RegExp(r'^\d+(?:[.,]\d+)?$');

/// Parses user input into kilograms.
///
/// Accepts a dot or a comma as the decimal separator (`68,4` and `68.4` are
/// both `68.4`). Returns `null` for empty, malformed or non-finite input.
/// Range limits are checked separately by [validateWeightInput].
double? parseWeightInput(String raw) {
  final normalized = raw.trim().replaceAll(',', '.');
  if (!_weightPattern.hasMatch(normalized)) return null;
  final value = double.tryParse(normalized);
  if (value == null || !value.isFinite) return null;
  return value;
}

/// Returns an Indonesian inline error for [raw], or `null` when it is a valid
/// weight between [minWeightKg] and [maxWeightKg] (inclusive).
String? validateWeightInput(String raw) {
  final value = parseWeightInput(raw);
  if (value == null) {
    return 'Masukkan angka berat badan yang valid.';
  }
  if (value < minWeightKg || value > maxWeightKg) {
    return 'Berat badan harus antara 20 dan 400 kg.';
  }
  return null;
}
