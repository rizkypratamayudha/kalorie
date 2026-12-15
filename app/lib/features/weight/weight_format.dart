import 'package:intl/intl.dart';

/// Indonesian formatting helpers for the weight screen (`ui-design.md` §9).

final NumberFormat _weightFormat = NumberFormat('0.0', 'id_ID');
final DateFormat _shortDateFormat = DateFormat('d MMM', 'id_ID');
final DateFormat _longDateFormat = DateFormat('d MMM yyyy', 'id_ID');

/// Formats kilograms with one decimal and a decimal comma (`68,4 kg`).
String formatWeightKg(num kg) => '${_weightFormat.format(kg)} kg';

/// Formats a weight magnitude with one decimal, without the unit (`1,2`).
String formatWeightNumber(num kg) => _weightFormat.format(kg);

/// Short date used at the edges of the weight chart (`14 Des`).
String formatWeightShortDate(DateTime day) => _shortDateFormat.format(day);

/// Full date used in the recent logs list (`14 Des 2026`).
String formatWeightLongDate(DateTime day) => _longDateFormat.format(day);
