import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../foods/food_format.dart';
import '../history_aggregation.dart';
import '../insights_format.dart';

/// Bar chart of daily calories for a [HistorySummary] with a dashed target
/// line at `profile.targetKcal`.
///
/// One slot per day of the range. A day without entries draws nothing: the
/// placeholder rod has `toY: 0` and a fully transparent colour, which keeps
/// the slot widths uniform (and the bars aligned with the tapped column)
/// without painting a fake zero-height bar.
///
/// Tapping anywhere in a day's column calls [onDayTap] with that day when it
/// has data; columns without data are ignored. Tap handling is done by this
/// widget (the chart's own touch layer is disabled) so the hit area covers the
/// full column and the slot math stays exact.
class HistoryCaloriesChart extends StatelessWidget {
  const HistoryCaloriesChart({
    super.key,
    required this.summary,
    required this.onDayTap,
  });

  /// Width of the y-axis label gutter. The plot area starts after this many
  /// pixels; tap handling and tests rely on it.
  static const double leftAxisReservedSize = 48;

  /// Height reserved for the x-axis labels.
  static const double bottomAxisReservedSize = 22;

  /// Height of the chart itself.
  static const double chartHeight = 200;

  final HistorySummary summary;
  final ValueChanged<DayIntake> onDayTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // Lime #C6F24E on the bone/surface background is too low-contrast for
    // bars; light mode uses a darker lime while dark mode keeps the accent.
    final barColor = isDark ? palette.primary : const Color(0xFF5F7A00);
    final targetLineColor = isDark ? palette.accent : palette.warning;
    final textTheme = Theme.of(context).textTheme;
    final days = summary.days;
    final dayCount = days.length;
    final scale = summary.chartScale;
    final labelStyle =
        textTheme.bodySmall?.copyWith(
          fontSize: 10,
          color: palette.textSecondary,
          fontFeatures: const [FontFeature.tabularFigures()],
        ) ??
        TextStyle(fontSize: 10, color: palette.textSecondary);

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final plotWidth = width - leftAxisReservedSize;
        final slotWidth = dayCount == 0 ? 0.0 : plotWidth / dayCount;
        final barWidth = (slotWidth * 0.6).clamp(2.0, 24.0);

        final groups = <BarChartGroupData>[
          for (var i = 0; i < dayCount; i++)
            BarChartGroupData(
              x: i,
              barRods: [
                days[i].hasData
                    ? BarChartRodData(
                        toY: days[i].totals.kcal,
                        width: barWidth,
                        color: barColor,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(3),
                        ),
                      )
                    : BarChartRodData(
                        toY: 0,
                        width: barWidth,
                        color: const Color(0x00000000),
                        borderRadius: BorderRadius.zero,
                      ),
              ],
            ),
        ];

        final data = BarChartData(
          minY: 0,
          maxY: scale.maxY,
          alignment: BarChartAlignment.spaceAround,
          barGroups: groups,
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            horizontalInterval: scale.interval,
            getDrawingHorizontalLine: (value) => FlLine(
              color: palette.outline.withValues(alpha: 0.6),
              strokeWidth: 1,
            ),
          ),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: leftAxisReservedSize,
                interval: scale.interval,
                getTitlesWidget: (value, meta) {
                  return SideTitleWidget(
                    meta: meta,
                    space: 6,
                    child: Text(
                      formatKcalNumber(value),
                      style: labelStyle,
                      maxLines: 1,
                      softWrap: false,
                    ),
                  );
                },
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: bottomAxisReservedSize,
                interval: 1,
                getTitlesWidget: (value, meta) {
                  final index = value.round();
                  if ((value - index).abs() > 0.001 ||
                      index < 0 ||
                      index >= dayCount) {
                    return const SizedBox.shrink();
                  }
                  final label = _bottomLabel(index);
                  if (label == null) return const SizedBox.shrink();
                  return SideTitleWidget(
                    meta: meta,
                    space: 6,
                    child: Text(
                      label,
                      style: labelStyle,
                      maxLines: 1,
                      softWrap: false,
                    ),
                  );
                },
              ),
            ),
          ),
          extraLinesData: ExtraLinesData(
            horizontalLines: [
              if (summary.targetKcal > 0)
                HorizontalLine(
                  y: summary.targetKcal,
                  color: targetLineColor,
                  strokeWidth: 1.5,
                  dashArray: const [6, 4],
                ),
            ],
          ),
          barTouchData: const BarTouchData(enabled: false),
        );

        return GestureDetector(
          key: const Key('history-calories-chart'),
          behavior: HitTestBehavior.opaque,
          onTapUp: (details) {
            if (plotWidth <= 0 || dayCount == 0) return;
            final dx = details.localPosition.dx - leftAxisReservedSize;
            if (dx < 0 || dx >= plotWidth) return;
            final index = (dx / (plotWidth / dayCount)).floor().clamp(
              0,
              dayCount - 1,
            );
            final day = days[index];
            if (day.hasData) {
              onDayTap(day);
            }
          },
          child: SizedBox(
            height: chartHeight,
            child: BarChart(data, duration: AppDuration.normal),
          ),
        );
      },
    );
  }

  /// Weekday initial for the 7-day view; dates at the start, middle and end
  /// for the 30-day view so the axis stays readable.
  String? _bottomLabel(int index) {
    final days = summary.days;
    final date = days[index].date;
    if (days.length <= 7) {
      return formatWeekdayShort(date);
    }
    final middle = days.length ~/ 2;
    if (index == 0 || index == middle || index == days.length - 1) {
      return formatAxisDay(date);
    }
    return null;
  }
}
