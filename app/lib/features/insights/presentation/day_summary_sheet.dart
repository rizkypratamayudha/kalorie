import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/app_typography.dart';
import '../../foods/food_format.dart';
import '../history_aggregation.dart';

/// Shows the small summary sheet of one day of the history chart: total
/// calories, target, macro totals and entry count. Copy stays neutral (no
/// judgement when the day is above target).
Future<void> showDaySummarySheet(
  BuildContext context, {
  required DayIntake day,
  required String dateLabel,
  required double targetKcal,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    backgroundColor: context.palette.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) {
      return _DaySummarySheet(
        day: day,
        dateLabel: dateLabel,
        targetKcal: targetKcal,
      );
    },
  );
}

class _DaySummarySheet extends StatelessWidget {
  const _DaySummarySheet({
    required this.day,
    required this.dateLabel,
    required this.targetKcal,
  });

  final DayIntake day;
  final String dateLabel;
  final double targetKcal;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final totals = day.totals;
    final heroStyle = AppTypography.heroStyle(palette.textPrimary).copyWith(
      fontSize: 52,
      height: 56 / 52,
    );

    return SafeArea(
      top: false,
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Padding(
            key: const Key('day-summary-sheet'),
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: palette.textSecondary.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Text(
                        dateLabel,
                        key: const Key('day-summary-date'),
                        style: AppTypography.h1Style(
                          palette.textPrimary,
                        ).copyWith(fontSize: 24, height: 28 / 24),
                      ),
                    ),
                    IconButton(
                      key: const Key('day-summary-close'),
                      tooltip: 'Tutup',
                      onPressed: () => Navigator.of(context).pop(),
                      color: palette.textSecondary,
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    formatKcal(totals.kcal),
                    key: const Key('day-summary-kcal'),
                    style: heroStyle,
                  ),
                ),
                if (targetKcal > 0) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Target ${formatKcal(targetKcal)}',
                    key: const Key('day-summary-target'),
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: 13,
                      height: 18 / 13,
                      fontWeight: FontWeight.w600,
                      color: palette.textSecondary,
                      fontFeatures: AppTypography.tabularFigures,
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.lg),
                Container(height: 1, color: palette.outline),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Protein ${formatGrams(totals.protein)} · '
                  'Karbo ${formatGrams(totals.carb)} · '
                  'Lemak ${formatGrams(totals.fat)}',
                  key: const Key('day-summary-macros'),
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: 15,
                    height: 22 / 15,
                    fontWeight: FontWeight.w500,
                    color: palette.textPrimary,
                    fontFeatures: AppTypography.tabularFigures,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  '${totals.entryCount} catatan',
                  key: const Key('day-summary-count'),
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: 13,
                    height: 18 / 13,
                    fontWeight: FontWeight.w500,
                    color: palette.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
