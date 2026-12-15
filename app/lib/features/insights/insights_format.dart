import 'package:intl/intl.dart';

/// Indonesian date formatting for the Riwayat screen (`ui-design.md` §9).

final DateFormat _dayFormat = DateFormat('d MMM yyyy', 'id_ID');
final DateFormat _axisDayFormat = DateFormat('d MMM', 'id_ID');
final DateFormat _weekdayFormat = DateFormat('E', 'id_ID');

/// Formats a history day as `14 Des 2026`.
String formatHistoryDay(DateTime day) => _dayFormat.format(day);

/// Short day label for chart axes (`14 Des`).
String formatAxisDay(DateTime day) => _axisDayFormat.format(day);

/// Short weekday label for the 7-day chart (`Sen`, `Sel`, ...).
String formatWeekdayShort(DateTime day) => _weekdayFormat.format(day);

/// Range caption from [from] to [to], oldest first (`9 Des – 15 Des`).
String formatHistoryRange(DateTime from, DateTime to) =>
    '${formatAxisDay(from)} – ${formatAxisDay(to)}';
