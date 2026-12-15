import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/ui/macro_bar.dart';
import '../../../core/ui/motion.dart';
import '../../../core/ui/primary_button.dart';
import '../../foods/food_format.dart';
import '../../onboarding/onboarding_providers.dart';
import '../history_aggregation.dart';
import '../insights_format.dart';
import '../insights_providers.dart';
import 'day_summary_sheet.dart';
import 'history_calories_chart.dart';

/// Riwayat (`/riwayat`): calorie bar chart with target line, averages and
/// macro summary for the last 7 or 30 local calendar days.
///
/// Reads the local Drift database reactively; works fully offline. When there
/// is no signed-in user (or the auth guard is disabled in widget tests) it
/// renders a placeholder without touching the database.
class HistoryPage extends ConsumerStatefulWidget {
  const HistoryPage({super.key});

  @override
  ConsumerState<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends ConsumerState<HistoryPage> {
  InsightsRange _range = InsightsRange.week;

  @override
  Widget build(BuildContext context) {
    final userId = ref.watch(currentUserIdProvider);
    if (userId == null) {
      return const _HistoryPlaceholder();
    }

    final palette = context.palette;
    final summaryAsync = ref.watch(historySummaryProvider(_range));
    final summary = summaryAsync.value;

    final Widget body;
    if (summary == null) {
      body = summaryAsync.hasError
          ? _HistoryError(
              onRetry: () => ref.invalidate(historySummaryProvider(_range)),
            )
          : const _HistorySkeleton();
    } else if (summary.isEmpty) {
      body = const _HistoryEmpty();
    } else {
      body = _HistoryContent(summary: summary);
    }

    return Scaffold(
      key: const Key('history-page'),
      backgroundColor: palette.background,
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Riwayat',
                        style: AppTypography.h1Style(palette.textPrimary),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      _RangeSelector(
                        selected: _range,
                        onChanged: (range) {
                          if (range != _range) {
                            setState(() => _range = range);
                          }
                        },
                      ),
                    ],
                  ),
                ),
                Expanded(child: body),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HistoryPlaceholder extends StatelessWidget {
  const _HistoryPlaceholder();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Scaffold(
      key: const Key('history-page'),
      backgroundColor: palette.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                  child: Text(
                    'Riwayat',
                    style: AppTypography.h1Style(palette.textPrimary),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'Grafik kalori dan makro akan tampil di sini.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: 15,
                          height: 22 / 15,
                          fontWeight: FontWeight.w500,
                          color: palette.textSecondary,
                        ),
                      ),
                    ),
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

class _RangeSelector extends StatelessWidget {
  const _RangeSelector({required this.selected, required this.onChanged});

  final InsightsRange selected;
  final ValueChanged<InsightsRange> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: SegmentedButton<InsightsRange>(
        key: const Key('history-range-selector'),
        segments: [
          for (final range in InsightsRange.values)
            ButtonSegment<InsightsRange>(
              value: range,
              label: Text(range.label, key: Key('history-range-${range.name}')),
            ),
        ],
        selected: <InsightsRange>{selected},
        onSelectionChanged: (selection) {
          if (selection.isNotEmpty) {
            onChanged(selection.first);
          }
        },
        showSelectedIcon: false,
        style: const ButtonStyle(
          minimumSize: WidgetStatePropertyAll<Size>(Size(48, 48)),
        ),
      ),
    );
  }
}

class _HistoryEmpty extends StatelessWidget {
  const _HistoryEmpty();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Center(
      key: const Key('history-empty-state'),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: palette.surface,
                border: Border.all(color: palette.outline),
              ),
              child: Icon(
                Icons.insights_outlined,
                size: 24,
                color: palette.primaryText,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              'Belum ada data',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppTypography.displayFontFamily,
                fontSize: 22,
                height: 26 / 22,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
                color: palette.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Mulai mencatat hari ini?',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: 15,
                height: 22 / 15,
                fontWeight: FontWeight.w500,
                color: palette.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            PrimaryButton(
              key: const Key('history-empty-cta'),
              label: 'Ke Hari Ini',
              icon: Icons.today_outlined,
              expand: false,
              onPressed: () {
                final router = GoRouter.maybeOf(context);
                if (router != null) {
                  router.go('/');
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _HistoryError extends StatelessWidget {
  const _HistoryError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Center(
      key: const Key('history-error-state'),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: palette.surface,
                border: Border.all(color: palette.outline),
              ),
              child: Icon(
                Icons.error_outline,
                size: 24,
                color: palette.primaryText,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              'Riwayat belum bisa dimuat',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppTypography.displayFontFamily,
                fontSize: 22,
                height: 26 / 22,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
                color: palette.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Data lokal belum bisa dibaca. Coba lagi.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: 15,
                height: 22 / 15,
                fontWeight: FontWeight.w500,
                color: palette.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            PrimaryButton(
              key: const Key('history-retry'),
              label: 'Coba lagi',
              expand: false,
              onPressed: onRetry,
            ),
          ],
        ),
      ),
    );
  }
}

class _HistoryContent extends StatelessWidget {
  const _HistoryContent({required this.summary});

  final HistorySummary summary;

  Future<void> _showDay(BuildContext context, DayIntake day) {
    return showDaySummarySheet(
      context,
      day: day,
      dateLabel: formatHistoryDay(day.date),
      targetKcal: summary.targetKcal,
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final days = summary.days;
    final averageCopy = summary.targetKcal > 0
        ? 'Rata-rata ${formatKcal(summary.averageKcal)} · '
              'target ${formatKcal(summary.targetKcal)}'
        : 'Rata-rata ${formatKcal(summary.averageKcal)}';
    final heroStyle = AppTypography.heroStyle(palette.textPrimary)
        .copyWith(fontSize: 56, height: 60 / 56);
    final captionStyle = TextStyle(
      fontFamily: AppTypography.fontFamily,
      fontSize: 13,
      height: 18 / 13,
      fontWeight: FontWeight.w500,
      color: palette.textSecondary,
    );

    return ListView(
      key: const Key('history-content'),
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 64),
      children: [
        Text(
          'RATA-RATA',
          style: AppTypography.sectionLabelStyle(palette.textSecondary),
        ),
        const SizedBox(height: AppSpacing.xs),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              AnimatedCountText(
                value: summary.averageKcal,
                format: (v) => formatKcalNumber(v),
                style: heroStyle,
              ),
              const SizedBox(width: 8),
              Text(
                'kkal',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: 16,
                  height: 20 / 16,
                  fontWeight: FontWeight.w600,
                  color: palette.textSecondary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          averageCopy,
          key: const Key('history-average-summary'),
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: 14,
            height: 20 / 14,
            fontWeight: FontWeight.w600,
            color: palette.textSecondary,
            fontFeatures: AppTypography.tabularFigures,
          ),
        ),
        if (summary.loggedDayCount < days.length) ...[
          const SizedBox(height: 2),
          Text(
            'Dihitung dari ${summary.loggedDayCount} hari yang tercatat.',
            key: const Key('history-logged-days'),
            style: captionStyle,
          ),
        ],
        const SizedBox(height: 20),
        FadeSlideIn(
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: palette.outline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        formatHistoryRange(days.first.date, days.last.date),
                        key: const Key('history-range-label'),
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: 13,
                          height: 18 / 13,
                          fontWeight: FontWeight.w600,
                          color: palette.textSecondary,
                          fontFeatures: AppTypography.tabularFigures,
                        ),
                      ),
                    ),
                    if (summary.targetKcal > 0)
                      _TargetLegend(targetKcal: summary.targetKcal),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                HistoryCaloriesChart(
                  summary: summary,
                  onDayTap: (day) => unawaited(_showDay(context, day)),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        Text(
          'MAKRO (RATA-RATA)',
          style: AppTypography.sectionLabelStyle(palette.textSecondary),
        ),
        const SizedBox(height: AppSpacing.sm),
        FadeSlideIn(
          delay: const Duration(milliseconds: 60),
          child: Container(
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: palette.outline),
            ),
            child: Column(
              children: [
                MacroBar(
                  key: const Key('history-macro-protein'),
                  label: 'Protein',
                  value: summary.averageProtein,
                  target: summary.targetProtein,
                  color: palette.protein,
                ),
                Container(
                  height: 1,
                  color: palette.outline,
                  margin: const EdgeInsets.symmetric(vertical: 14),
                ),
                MacroBar(
                  key: const Key('history-macro-carb'),
                  label: 'Karbo',
                  value: summary.averageCarb,
                  target: summary.targetCarb,
                  color: palette.carb,
                ),
                Container(
                  height: 1,
                  color: palette.outline,
                  margin: const EdgeInsets.symmetric(vertical: 14),
                ),
                MacroBar(
                  key: const Key('history-macro-fat'),
                  label: 'Lemak',
                  value: summary.averageFat,
                  target: summary.targetFat,
                  color: palette.fat,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Text(
          'Rata-rata dihitung dari hari yang ada catatannya. '
          'Ketuk batang untuk melihat ringkasan hari.',
          style: captionStyle,
        ),
      ],
    );
  }
}

class _TargetLegend extends StatelessWidget {
  const _TargetLegend({required this.targetKcal});

  final double targetKcal;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final targetColor = Theme.of(context).brightness == Brightness.dark
        ? palette.accent
        : palette.warning;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 16, height: 2, color: targetColor),
        const SizedBox(width: AppSpacing.xs),
        Text(
          'Target ${formatKcal(targetKcal)}',
          key: const Key('history-target-legend'),
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: 12,
            height: 16 / 12,
            fontWeight: FontWeight.w600,
            color: palette.textSecondary,
            fontFeatures: AppTypography.tabularFigures,
          ),
        ),
      ],
    );
  }
}

class _HistorySkeleton extends StatelessWidget {
  const _HistorySkeleton();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    Widget card({double height = 88}) => Container(
      height: height,
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.outline),
      ),
    );

    return ListView(
      key: const Key('history-skeleton'),
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      children: [
        card(height: 56),
        const SizedBox(height: AppSpacing.md),
        card(height: 280),
        const SizedBox(height: AppSpacing.lg),
        card(height: 140),
      ],
    );
  }
}
