import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../weight_format.dart';
import '../weight_trend.dart';

/// Line chart of logged weight and its 7-day moving average.
///
/// The x-axis is calendar days since the first log, so days without a log
/// leave a horizontal gap instead of being squeezed together. The raw logs are
/// drawn as a thin line with dots; the moving average as a thicker primary
/// line. First and last dates are printed below the chart (ui-design.md §5.5).
class WeightChart extends StatelessWidget {
  const WeightChart({super.key, required this.trend, this.goalKg});

  /// Trend with at least one point.
  final WeightTrend trend;

  /// Optional target weight drawn as a dashed horizontal reference line.
  final double? goalKg;

  /// Calendar-day offset between two local dates (DST safe).
  static int dayOffset(DateTime date, DateTime origin) {
    final a = DateTime.utc(date.year, date.month, date.day);
    final b = DateTime.utc(origin.year, origin.month, origin.day);
    return a.difference(b).inDays;
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // Darker lime in light mode so the moving-average stroke stays legible
    // on the surface; dark mode keeps the lime accent.
    final averageColor = isDark ? palette.primary : const Color(0xFF5F7A00);
    final textTheme = Theme.of(context).textTheme;
    final points = trend.points;
    final origin = points.first.date;
    final lastOffset = dayOffset(points.last.date, origin).toDouble();

    final rawSpots = <FlSpot>[];
    final averageSpots = <FlSpot>[];
    var minWeight = double.infinity;
    var maxWeight = double.negativeInfinity;
    for (final point in points) {
      final x = dayOffset(point.date, origin).toDouble();
      rawSpots.add(FlSpot(x, point.weightKg));
      averageSpots.add(FlSpot(x, point.movingAverageKg));
      minWeight = math.min(
        minWeight,
        math.min(point.weightKg, point.movingAverageKg),
      );
      maxWeight = math.max(
        maxWeight,
        math.max(point.weightKg, point.movingAverageKg),
      );
    }
    if (goalKg != null) {
      minWeight = math.min(minWeight, goalKg!);
      maxWeight = math.max(maxWeight, goalKg!);
    }

    final spread = maxWeight - minWeight;
    final padding = spread < 0.05 ? 1.0 : spread * 0.2;
    final minY = math.max(0.0, minWeight - padding);
    final maxY = maxWeight + padding;
    final gridInterval = math.max((maxY - minY) / 3, 0.1);

    final singlePoint = lastOffset <= 0;
    final minX = singlePoint ? -0.5 : -0.3;
    final maxX = singlePoint ? 0.5 : lastOffset + 0.3;

    final data = LineChartData(
      minX: minX,
      maxX: maxX,
      minY: minY,
      maxY: maxY,
      titlesData: const FlTitlesData(show: false),
      borderData: FlBorderData(show: false),
      gridData: FlGridData(
        show: true,
        drawVerticalLine: false,
        horizontalInterval: gridInterval,
        getDrawingHorizontalLine: (value) => FlLine(
          color: palette.outline.withValues(alpha: 0.6),
          strokeWidth: 1,
        ),
      ),
      lineTouchData: LineTouchData(
        enabled: true,
        handleBuiltInTouches: true,
        touchTooltipData: LineTouchTooltipData(
          tooltipPadding: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 8,
          ),
          tooltipBorderRadius: BorderRadius.circular(10),
          tooltipBorder: BorderSide(
            color: palette.borderStrong,
            width: AppBorderWidth.regular,
          ),
          getTooltipColor: (_) => isDark ? palette.surface : palette.textPrimary,
          getTooltipItems: (touchedSpots) {
            return touchedSpots.map((spot) {
              final idx = spot.spotIndex;
              if (idx < 0 || idx >= points.length) return null;
              final point = points[idx];
              final fg = isDark ? palette.textPrimary : palette.surface;
              if (spot.barIndex == 0) {
                return LineTooltipItem(
                  '${formatWeightShortDate(point.date)}\n'
                  '${formatWeightKg(point.weightKg)}',
                  TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                );
              }
              return LineTooltipItem(
                'Rata-rata ${formatWeightKg(point.movingAverageKg)}',
                TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: isDark ? palette.primary : const Color(0xFFC6F24E),
                ),
              );
            }).toList();
          },
        ),
      ),
      extraLinesData: goalKg == null
          ? null
          : ExtraLinesData(
              horizontalLines: [
                HorizontalLine(
                  y: goalKg!,
                  color: palette.accent,
                  strokeWidth: 1.5,
                  dashArray: [6, 4],
                ),
              ],
            ),
      lineBarsData: [
        LineChartBarData(
          spots: rawSpots,
          color: palette.textSecondary,
          barWidth: 1.5,
          dotData: const FlDotData(show: true),
        ),
        LineChartBarData(
          spots: averageSpots,
          color: averageColor,
          barWidth: 3,
          isCurved: points.length > 2,
          preventCurveOverShooting: true,
          isStrokeCapRound: true,
          isStrokeJoinRound: true,
          dotData: const FlDotData(show: false),
        ),
      ],
    );

    final firstDate = formatWeightShortDate(points.first.date);
    final lastDate = formatWeightShortDate(points.last.date);

    return Semantics(
      label: 'Grafik berat badan dari $firstDate sampai $lastDate',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            key: const Key('weight-chart'),
            height: 200,
            child: LineChart(data, duration: AppDuration.normal),
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            key: const Key('weight-chart-dates'),
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(firstDate, style: textTheme.bodySmall),
              Text(lastDate, style: textTheme.bodySmall),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.xs,
            children: [
              _LegendItem(color: palette.textSecondary, label: 'Berat'),
              _LegendItem(color: averageColor, label: 'Rata-rata 7 hari'),
              if (goalKg != null)
                _LegendItem(
                  color: palette.accent,
                  label: 'Target ${formatWeightKg(goalKg!)}',
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 16,
          height: 3,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}
