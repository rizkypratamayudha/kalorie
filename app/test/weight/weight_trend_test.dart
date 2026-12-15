import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/features/weight/weight_format.dart';
import 'package:kalori/features/weight/weight_input.dart';
import 'package:kalori/features/weight/weight_trend.dart';

WeightLog _log(String date, double kg, {DateTime? deletedAt}) {
  return WeightLog(
    id: 'log-$date',
    userId: 'user-1',
    weightKg: kg,
    loggedDate: date,
    createdAt: DateTime.utc(2026, 1, 1),
    updatedAt: DateTime.utc(2026, 1, 1),
    deletedAt: deletedAt,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initializeDateFormatting('id_ID');
  });

  group('WeightTrend', () {
    test('empty logs produce an empty trend', () {
      final trend = WeightTrend.fromLogs(const <WeightLog>[]);

      expect(trend.isEmpty, isTrue);
      expect(trend.latest, isNull);
      expect(trend.oldest, isNull);
      expect(trend.delta30Days, isNull);
      expect(trend.points, isEmpty);
      expect(WeightTrend.empty.isEmpty, isTrue);
    });

    test('single log has a moving average equal to itself and no delta', () {
      final trend = WeightTrend.fromLogs([_log('2026-01-05', 68.4)]);

      expect(trend.isNotEmpty, isTrue);
      expect(trend.points, hasLength(1));
      expect(trend.latest!.date, DateTime(2026, 1, 5));
      expect(trend.latest!.weightKg, closeTo(68.4, 1e-9));
      expect(trend.latest!.movingAverageKg, closeTo(68.4, 1e-9));
      expect(trend.delta30Days, isNull);
    });

    test('7-day moving average uses a trailing calendar window', () {
      final trend = WeightTrend.fromLogs([
        // Unsorted on purpose.
        _log('2026-01-09', 74),
        _log('2026-01-02', 78),
        _log('2026-01-01', 80),
        _log('2026-01-03', 76),
      ]);

      expect(
        trend.points.map((point) => point.date).toList(),
        [
          DateTime(2026, 1, 1),
          DateTime(2026, 1, 2),
          DateTime(2026, 1, 3),
          DateTime(2026, 1, 9),
        ],
      );

      // Jan 1: [80] -> 80
      expect(trend.points[0].movingAverageKg, closeTo(80, 1e-9));
      // Jan 2: [80, 78] -> 79
      expect(trend.points[1].movingAverageKg, closeTo(79, 1e-9));
      // Jan 3: [80, 78, 76] -> 78
      expect(trend.points[2].movingAverageKg, closeTo(78, 1e-9));
      // Jan 9: window Jan 3..Jan 9 -> [76, 74] (Jan 1 and Jan 2 fall out)
      expect(trend.points[3].movingAverageKg, closeTo(75, 1e-9));
      expect(trend.points[3].weightKg, closeTo(74, 1e-9));

      // Latest Jan 9, earliest inside the window (from Dec 10) is Jan 1.
      expect(trend.delta30Days, closeTo(-6, 1e-9));
      expect(trend.latest!.date, DateTime(2026, 1, 9));
      expect(trend.oldest!.date, DateTime(2026, 1, 1));
    });

    test('30-day delta uses the earliest log inside the 30-day window', () {
      final trend = WeightTrend.fromLogs([
        _log('2025-12-01', 81),
        _log('2025-12-10', 80),
        _log('2026-01-05', 78),
      ]);

      // Latest Jan 5; window starts Dec 6 -> Dec 1 is outside, Dec 10 is
      // the baseline -> 78 - 80 = -2.
      expect(trend.delta30Days, closeTo(-2, 1e-9));
    });

    test('30-day delta is null when only one log is inside the window', () {
      final trend = WeightTrend.fromLogs([
        _log('2025-10-01', 90),
        _log('2026-01-05', 80),
      ]);

      expect(trend.points, hasLength(2));
      expect(trend.delta30Days, isNull);
    });

    test('30-day window boundary is inclusive', () {
      final inclusive = WeightTrend.fromLogs([
        _log('2026-01-01', 80),
        _log('2026-01-31', 78),
      ]);
      // Jan 31 - 30 days = Jan 1 -> included.
      expect(inclusive.delta30Days, closeTo(-2, 1e-9));

      final excluded = WeightTrend.fromLogs([
        _log('2025-12-31', 70),
        _log('2026-01-31', 78),
      ]);
      // Dec 31 is one day before the window start -> no baseline.
      expect(excluded.delta30Days, isNull);
    });

    test('delta can be positive or zero', () {
      final up = WeightTrend.fromLogs([
        _log('2026-01-01', 70),
        _log('2026-01-20', 71.5),
      ]);
      expect(up.delta30Days, closeTo(1.5, 1e-9));

      final flat = WeightTrend.fromLogs([
        _log('2026-01-01', 70),
        _log('2026-01-20', 70),
      ]);
      expect(flat.delta30Days, 0);
    });

    test('ignores soft deleted rows and collapses duplicate days', () {
      final trend = WeightTrend.fromLogs([
        _log('2026-01-01', 80),
        _log('2026-01-02', 70, deletedAt: DateTime.utc(2026, 1, 3)),
        _log('2026-01-03', 79),
        _log('2026-01-03', 78),
      ]);

      expect(trend.points, hasLength(2));
      expect(trend.points[0].weightKg, closeTo(80, 1e-9));
      expect(trend.points[1].weightKg, closeTo(78, 1e-9));
      expect(trend.points[1].date, DateTime(2026, 1, 3));
    });

    test('pointForDate matches the calendar day regardless of time', () {
      final trend = WeightTrend.fromLogs([_log('2026-01-05', 68.4)]);

      final match = trend.pointForDate(DateTime(2026, 1, 5, 21, 45));
      expect(match, isNotNull);
      expect(match!.weightKg, closeTo(68.4, 1e-9));
      expect(trend.pointForDate(DateTime(2026, 1, 6)), isNull);
    });
  });

  group('weight input', () {
    test('parseWeightInput accepts comma and dot decimals', () {
      expect(parseWeightInput('68,4'), closeTo(68.4, 1e-9));
      expect(parseWeightInput('68.4'), closeTo(68.4, 1e-9));
      expect(parseWeightInput(' 70 '), closeTo(70, 1e-9));
      expect(parseWeightInput('20'), closeTo(20, 1e-9));
      expect(parseWeightInput('400'), closeTo(400, 1e-9));
      expect(parseWeightInput('400.0'), closeTo(400, 1e-9));
    });

    test('parseWeightInput rejects malformed input', () {
      for (final raw in <String>[
        '',
        '   ',
        'abc',
        '68,4,5',
        '68.4.5',
        '-70',
        '68.',
        'NaN',
        'Infinity',
        '1e2',
        '68 kg',
      ]) {
        expect(parseWeightInput(raw), isNull, reason: 'input: "$raw"');
      }
    });

    test('validateWeightInput accepts 20..400 inclusive', () {
      expect(validateWeightInput('20'), isNull);
      expect(validateWeightInput('20,0'), isNull);
      expect(validateWeightInput('68,4'), isNull);
      expect(validateWeightInput('400'), isNull);
      expect(validateWeightInput('400.0'), isNull);
    });

    test('validateWeightInput rejects out-of-range weights', () {
      const rangeError = 'Berat badan harus antara 20 dan 400 kg.';
      expect(validateWeightInput('19,9'), rangeError);
      expect(validateWeightInput('19.99'), rangeError);
      expect(validateWeightInput('0'), rangeError);
      expect(validateWeightInput('400,1'), rangeError);
      expect(validateWeightInput('401'), rangeError);
      expect(validateWeightInput('1000'), rangeError);
    });

    test('validateWeightInput reports malformed input', () {
      expect(
        validateWeightInput('abc'),
        'Masukkan angka berat badan yang valid.',
      );
      expect(
        validateWeightInput(''),
        'Masukkan angka berat badan yang valid.',
      );
    });
  });

  group('weight formatting', () {
    test('formats kilograms with Indonesian decimal comma', () {
      expect(formatWeightKg(68.4), '68,4 kg');
      expect(formatWeightKg(70), '70,0 kg');
      expect(formatWeightNumber(1.2), '1,2');
      expect(formatWeightNumber(12), '12,0');
    });

    test('formats short and long Indonesian dates', () {
      expect(formatWeightShortDate(DateTime(2026, 12, 14)), '14 Des');
      expect(formatWeightLongDate(DateTime(2026, 12, 14)), '14 Des 2026');
    });
  });
}
