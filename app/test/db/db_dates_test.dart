import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/db/db_dates.dart';

void main() {
  test('dayKey pads month and day', () {
    expect(dayKey(DateTime(2026, 1, 5)), '2026-01-05');
    expect(dayKey(DateTime(2026, 11, 3)), '2026-11-03');
  });

  test('dayKey ignores the time of day', () {
    expect(dayKey(DateTime(2026, 1, 5, 23, 59, 59)), '2026-01-05');
  });

  test('parseDayKey parses a day key back to local midnight', () {
    expect(parseDayKey('2026-01-05'), DateTime(2026, 1, 5));
    expect(parseDayKey('2026-12-31'), DateTime(2026, 12, 31));
  });

  test('dayKey and parseDayKey round trip', () {
    final date = DateTime(2026, 7, 9, 18, 30);
    expect(parseDayKey(dayKey(date)), DateTime(2026, 7, 9));
  });

  test('parseDayKey rejects a malformed key', () {
    expect(() => parseDayKey('2026-01'), throwsFormatException);
    expect(() => parseDayKey('05/01/2026'), throwsFormatException);
  });

  test('dayOnly drops the time of day', () {
    expect(dayOnly(DateTime(2026, 1, 5, 13, 45)), DateTime(2026, 1, 5));
  });

  test('nowUtc is the current UTC instant', () {
    final now = nowUtc();

    expect(now.isUtc, isTrue);
    expect(now.difference(DateTime.now().toUtc()).inSeconds.abs(), lessThan(5));
  });
}
