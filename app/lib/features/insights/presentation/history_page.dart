import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/db/db_dates.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/ui/empty_state.dart';
import '../../../core/ui/macro_bar.dart';
import '../../../core/ui/motion.dart';
import '../../../core/ui/neo_widgets.dart';
import '../../../core/ui/primary_button.dart';
import '../../foods/food_format.dart';
import '../../onboarding/onboarding_providers.dart';
import '../history_aggregation.dart';
import '../insights_format.dart';
import '../insights_providers.dart';
import 'day_summary_sheet.dart';
import 'history_calories_chart.dart';

/// Riwayat (`/riwayat`): Neo-Brutalist calorie bar chart with target line,
/// averages, compliance heatmap, top foods, and macro summary.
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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 820;
                return Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: isWide ? 1120 : 560,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Riwayat',
                            style: AppTypography.h1Style(palette.textPrimary),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 420),
                            child: _RangeSelector(
                              selected: _range,
                              onChanged: (range) {
                                if (range != _range) {
                                  setState(() => _range = range);
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
            Expanded(child: body),
          ],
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
            constraints: const BoxConstraints(maxWidth: 560),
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
                      child: NeoSurface(
                        padding: const EdgeInsets.all(AppSpacing.xl),
                        radius: AppRadius.lg,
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
    return ConstrainedBox(
      key: const Key('history-empty-state'),
      constraints: const BoxConstraints(maxWidth: 560),
      child: EmptyState(
        icon: Icons.insights_outlined,
        title: 'Belum ada data',
        message: 'Mulai mencatat hari ini?',
        action: PrimaryButton(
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
      ),
    );
  }
}

class _HistoryError extends StatelessWidget {
  const _HistoryError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      key: const Key('history-error-state'),
      constraints: const BoxConstraints(maxWidth: 560),
      child: EmptyState(
        icon: Icons.error_outline,
        title: 'Riwayat belum bisa dimuat',
        message: 'Data lokal belum bisa dibaca. Coba lagi.',
        action: PrimaryButton(
          key: const Key('history-retry'),
          label: 'Coba lagi',
          expand: false,
          onPressed: onRetry,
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
        .copyWith(fontSize: 54, height: 58 / 54);
    final captionStyle = TextStyle(
      fontFamily: AppTypography.fontFamily,
      fontSize: 13,
      height: 18 / 13,
      fontWeight: FontWeight.w500,
      color: palette.textSecondary,
    );

    final heroAverageCard = NeoSurface(
      borderColor: palette.borderStrong,
      borderWidth: AppBorderWidth.regular,
      shadowOffset: 5,
      radius: AppRadius.lg,
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: NeoBadge(
              label: 'RATA-RATA',
              backgroundColor: palette.primary,
              foregroundColor: palette.onPrimary,
              borderColor: palette.borderStrong,
              dotColor: palette.accent,
            ),
          ),
          const SizedBox(height: 10),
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
                    fontWeight: FontWeight.w700,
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
              fontWeight: FontWeight.w700,
              color: palette.textPrimary,
              fontFeatures: AppTypography.tabularFigures,
            ),
          ),
          if (summary.loggedDayCount < days.length) ...[
            const SizedBox(height: 4),
            Text(
              'Dihitung dari ${summary.loggedDayCount} hari yang tercatat.',
              key: const Key('history-logged-days'),
              style: captionStyle,
            ),
          ],
        ],
      ),
    );

    final chartCard = FadeSlideIn(
      child: NeoSurface(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
        borderWidth: AppBorderWidth.regular,
        shadowOffset: AppElevation.md,
        radius: AppRadius.lg,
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
                      fontWeight: FontWeight.w700,
                      color: palette.textPrimary,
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
    );

    final macroSection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NeoSectionHeader(
          title: 'MAKRO (RATA-RATA)',
          markerColor: palette.primary,
          textColor: palette.textSecondary,
        ),
        const SizedBox(height: AppSpacing.sm),
        FadeSlideIn(
          delay: const Duration(milliseconds: 60),
          child: NeoSurface(
            padding: const EdgeInsets.all(AppSpacing.lg),
            borderWidth: AppBorderWidth.regular,
            shadowOffset: AppElevation.md,
            radius: AppRadius.lg,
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
      ],
    );

    final heatmapSection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NeoSectionHeader(
          title: 'KALENDER KEPATUHAN',
          markerColor: palette.success,
          textColor: palette.textSecondary,
        ),
        const SizedBox(height: AppSpacing.sm),
        FadeSlideIn(
          delay: const Duration(milliseconds: 90),
          child: _AdherenceHeatmapCard(
            summary: summary,
            onDayTap: (day) => unawaited(_showDay(context, day)),
          ),
        ),
      ],
    );

    final hasTopFoods =
        summary.topByKcal.isNotEmpty || summary.topByProtein.isNotEmpty;
    final topFoodsSection = hasTopFoods
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              NeoSectionHeader(
                title: 'PENYUMBANG TERBESAR',
                markerColor: palette.accent,
                textColor: palette.textSecondary,
              ),
              const SizedBox(height: AppSpacing.sm),
              FadeSlideIn(
                delay: const Duration(milliseconds: 120),
                child: _TopFoodsCard(summary: summary),
              ),
            ],
          )
        : null;

    final footerCaption = Text(
      'Rata-rata dihitung dari hari yang ada catatannya. '
      'Ketuk batang untuk melihat ringkasan hari.',
      style: captionStyle,
    );

    return ListView(
      key: const Key('history-content'),
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 64),
      children: [
        NeoAdaptiveTwoColumn(
          leftFlex: 6,
          rightFlex: 5,
          left: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              heroAverageCard,
              const SizedBox(height: 18),
              chartCard,
              const SizedBox(height: 22),
              macroSection,
            ],
          ),
          right: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              heatmapSection,
              if (topFoodsSection != null) ...[
                const SizedBox(height: 22),
                topFoodsSection,
              ],
              const SizedBox(height: AppSpacing.md),
              footerCaption,
            ],
          ),
          mobileChildren: [
            heroAverageCard,
            const SizedBox(height: 18),
            chartCard,
            const SizedBox(height: 22),
            macroSection,
            const SizedBox(height: 22),
            heatmapSection,
            if (topFoodsSection != null) ...[
              const SizedBox(height: 22),
              topFoodsSection,
            ],
            const SizedBox(height: AppSpacing.md),
            footerCaption,
          ],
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
        Container(width: 16, height: 2.5, color: targetColor),
        const SizedBox(width: AppSpacing.xs),
        Text(
          'Target ${formatKcal(targetKcal)}',
          key: const Key('history-target-legend'),
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: 12,
            height: 16 / 12,
            fontWeight: FontWeight.w700,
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
    Widget card({double height = 88}) => NeoSurface(
      height: height,
      radius: AppRadius.lg,
      shadowOffset: 3,
      child: const SizedBox.shrink(),
    );

    return ListView(
      key: const Key('history-skeleton'),
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                card(height: 80),
                const SizedBox(height: AppSpacing.md),
                card(height: 280),
                const SizedBox(height: AppSpacing.lg),
                card(height: 140),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

enum _TopFoodMetric { kcal, protein }

/// Visual grid showing daily calorie adherence across the selected 7 or 30 day
/// window. Tapping any logged day opens its summary sheet.
class _AdherenceHeatmapCard extends StatelessWidget {
  const _AdherenceHeatmapCard({
    required this.summary,
    required this.onDayTap,
  });

  final HistorySummary summary;
  final ValueChanged<DayIntake> onDayTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final days = summary.days;
    final target = summary.targetKcal;

    Color tileBg(DayIntake day) {
      if (!day.hasData) return palette.background;
      if (target <= 0 || day.totals.kcal <= target * 1.05) {
        return palette.primary;
      }
      if (day.totals.kcal <= target * 1.20) {
        return palette.carb.withValues(alpha: 0.35);
      }
      return palette.accent.withValues(alpha: 0.24);
    }

    Color tileFg(DayIntake day) {
      if (!day.hasData) return palette.textSecondary.withValues(alpha: 0.65);
      if (target <= 0 || day.totals.kcal <= target * 1.05) {
        return palette.onPrimary;
      }
      return palette.textPrimary;
    }

    Color tileBorder(DayIntake day) {
      if (!day.hasData) return palette.outline;
      if (target <= 0 || day.totals.kcal <= target * 1.05) {
        return palette.borderStrong;
      }
      if (day.totals.kcal <= target * 1.20) {
        return palette.carb;
      }
      return palette.accent;
    }

    final rows = <List<DayIntake>>[];
    for (var i = 0; i < days.length; i += 7) {
      rows.add(days.sublist(i, i + 7 > days.length ? days.length : i + 7));
    }

    return NeoSurface(
      key: const Key('history-heatmap-card'),
      padding: const EdgeInsets.all(AppSpacing.lg),
      borderWidth: AppBorderWidth.regular,
      shadowOffset: AppElevation.md,
      radius: AppRadius.lg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${summary.onTargetDayCount} dari ${summary.loggedDayCount} '
            'hari tercatat sesuai target',
            key: const Key('history-heatmap-summary'),
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: 13,
              height: 18 / 13,
              fontWeight: FontWeight.w700,
              color: palette.textPrimary,
              fontFeatures: AppTypography.tabularFigures,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          for (var r = 0; r < rows.length; r++) ...[
            if (r > 0) const SizedBox(height: 6),
            Row(
              children: [
                for (var c = 0; c < 7; c++) ...[
                  if (c > 0) const SizedBox(width: 6),
                  Expanded(
                    child: c < rows[r].length
                        ? _HeatmapDayCell(
                            day: rows[r][c],
                            bg: tileBg(rows[r][c]),
                            fg: tileFg(rows[r][c]),
                            border: tileBorder(rows[r][c]),
                            onTap: rows[r][c].hasData
                                ? () => onDayTap(rows[r][c])
                                : null,
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            children: [
              _HeatmapLegendDot(
                color: palette.primary,
                borderColor: palette.borderStrong,
                label: 'Sesuai target',
              ),
              _HeatmapLegendDot(
                color: palette.carb.withValues(alpha: 0.65),
                borderColor: palette.carb,
                label: 'Sedikit lebih',
              ),
              _HeatmapLegendDot(
                color: palette.accent.withValues(alpha: 0.65),
                borderColor: palette.accent,
                label: 'Melebihi',
              ),
              _HeatmapLegendDot(
                color: palette.background,
                borderColor: palette.outline,
                label: 'Kosong',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeatmapDayCell extends StatelessWidget {
  const _HeatmapDayCell({
    required this.day,
    required this.bg,
    required this.fg,
    required this.border,
    required this.onTap,
  });

  final DayIntake day;
  final Color bg;
  final Color fg;
  final Color border;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 36,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(
          color: border,
          width: day.hasData ? AppBorderWidth.thin : 1.0,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: Key('history-heatmap-day-${dayKey(day.date)}'),
          onTap: onTap,
          child: Center(
            child: Text(
              '${day.date.day}',
              style: TextStyle(
                fontFamily: AppTypography.displayFontFamily,
                fontSize: 12,
                height: 16 / 12,
                fontWeight: FontWeight.w700,
                color: fg,
                fontFeatures: AppTypography.tabularFigures,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HeatmapLegendDot extends StatelessWidget {
  const _HeatmapLegendDot({
    required this.color,
    required this.label,
    this.borderColor,
  });

  final Color color;
  final Color? borderColor;
  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
            border: borderColor == null
                ? null
                : Border.all(color: borderColor!, width: 1),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: 11,
            height: 14 / 11,
            fontWeight: FontWeight.w600,
            color: palette.textSecondary,
          ),
        ),
      ],
    );
  }
}

/// Top 5 calorie or protein contributors over the active history range.
class _TopFoodsCard extends StatefulWidget {
  const _TopFoodsCard({required this.summary});

  final HistorySummary summary;

  @override
  State<_TopFoodsCard> createState() => _TopFoodsCardState();
}

class _TopFoodsCardState extends State<_TopFoodsCard> {
  _TopFoodMetric _metric = _TopFoodMetric.kcal;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final items = _metric == _TopFoodMetric.kcal
        ? widget.summary.topByKcal
        : widget.summary.topByProtein;
    final total = _metric == _TopFoodMetric.kcal
        ? widget.summary.totalKcal
        : widget.summary.totalProtein;
    final barColor = _metric == _TopFoodMetric.kcal
        ? palette.accent
        : palette.protein;

    return NeoSurface(
      key: const Key('history-top-foods-card'),
      padding: const EdgeInsets.all(AppSpacing.lg),
      borderWidth: AppBorderWidth.regular,
      shadowOffset: AppElevation.md,
      radius: AppRadius.lg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ChoiceChip(
                key: const Key('history-top-mode-kcal'),
                label: const Text('Kalori'),
                selected: _metric == _TopFoodMetric.kcal,
                onSelected: (_) => setState(() => _metric = _TopFoodMetric.kcal),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                key: const Key('history-top-mode-protein'),
                label: const Text('Protein'),
                selected: _metric == _TopFoodMetric.protein,
                onSelected: (_) =>
                    setState(() => _metric = _TopFoodMetric.protein),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          if (items.isEmpty)
            Text(
              'Belum ada data untuk kategori ini.',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: 13,
                color: palette.textSecondary,
              ),
            )
          else
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) const SizedBox(height: 12),
              _TopFoodRow(
                rank: i + 1,
                item: items[i],
                metric: _metric,
                total: total,
                barColor: barColor,
              ),
            ],
        ],
      ),
    );
  }
}

class _TopFoodRow extends StatelessWidget {
  const _TopFoodRow({
    required this.rank,
    required this.item,
    required this.metric,
    required this.total,
    required this.barColor,
  });

  final int rank;
  final TopFoodContributor item;
  final _TopFoodMetric metric;
  final double total;
  final Color barColor;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final value = metric == _TopFoodMetric.kcal
        ? item.totalKcal
        : item.totalProtein;
    final share = total <= 0 ? 0.0 : (value / total).clamp(0.0, 1.0).toDouble();
    final pct = (share * 100).round();
    final valueLabel = metric == _TopFoodMetric.kcal
        ? formatKcal(value)
        : '${formatQuantity(value)} g';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            SizedBox(
              width: 22,
              child: Text(
                '$rank.',
                style: TextStyle(
                  fontFamily: AppTypography.displayFontFamily,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: palette.textSecondary,
                  fontFeatures: AppTypography.tabularFigures,
                ),
              ),
            ),
            Expanded(
              child: Text(
                item.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: 14,
                  height: 18 / 14,
                  fontWeight: FontWeight.w700,
                  color: palette.textPrimary,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '${item.count}× · $valueLabel ($pct%)',
              style: TextStyle(
                fontFamily: AppTypography.displayFontFamily,
                fontSize: 12,
                height: 16 / 12,
                fontWeight: FontWeight.w700,
                color: palette.textSecondary,
                fontFeatures: AppTypography.tabularFigures,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Container(
          height: 8,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: palette.background,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: palette.border, width: 1),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) => Align(
              alignment: Alignment.centerLeft,
              child: AnimatedContainer(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : AppDuration.normal,
                curve: Curves.easeOutCubic,
                height: 8,
                width: constraints.maxWidth * share,
                color: barColor,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
