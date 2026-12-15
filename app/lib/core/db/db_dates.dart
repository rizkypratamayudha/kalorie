/// Helpers for date-only columns.
///
/// Supabase stores diary days as `date` (no time zone). Locally those columns
/// are `TEXT` in `yyyy-MM-dd` form so that range comparisons sort correctly and
/// a device time zone change can never shift an entry to another day.
library;

const int _padWidth = 2;

String _pad(int value) => value.toString().padLeft(_padWidth, '0');

/// Formats the *calendar* day of [date] as `yyyy-MM-dd` (local time zone).
String dayKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${_pad(date.month)}-${_pad(date.day)}';

/// Parses a `yyyy-MM-dd` day key back into local midnight.
///
/// Throws a [FormatException] when [key] isn't a day key.
DateTime parseDayKey(String key) {
  final parts = key.split('-');
  if (parts.length != 3) {
    throw FormatException('Expected a yyyy-MM-dd day key', key);
  }

  return DateTime(
    int.parse(parts[0]),
    int.parse(parts[1]),
    int.parse(parts[2]),
  );
}

/// Drops the time part of [date], keeping the local calendar day.
DateTime dayOnly(DateTime date) => DateTime(date.year, date.month, date.day);

/// The current instant in UTC, used as the client side default for the
/// `created_at` / `updated_at` audit columns.
DateTime nowUtc() => DateTime.now().toUtc();
