import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/db/db_dates.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/ui/motion.dart';
import '../../../core/ui/primary_button.dart';
import '../../onboarding/onboarding_providers.dart';
import '../weight_format.dart';
import '../weight_providers.dart';
import '../weight_trend.dart';
import 'weight_chart.dart';
import 'weight_log_sheet.dart';

/// Berat badan (`/berat`): latest weight, 30-day change, line chart with a
/// 7-day moving average, recent logs and the "Catat berat hari ini" action.
///
/// Reads and writes only the local Drift database (writes go through
/// `SyncWriter.upsertWeight`), so the screen works fully offline. When there
/// is no signed-in user it renders a placeholder without touching the database.
class WeightPage extends ConsumerWidget {
  const WeightPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userId = ref.watch(currentUserIdProvider);
    if (userId == null) {
      return const _WeightPlaceholder();
    }
    return _WeightView(userId: userId);
  }
}

class _WeightPlaceholder extends StatelessWidget {
  const _WeightPlaceholder();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Scaffold(
      key: const Key('weight-page'),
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
                    'Berat badan',
                    style: AppTypography.h1Style(palette.textPrimary),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'Belum ada catatan berat badan.',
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

Future<void> _openLogSheet(
  BuildContext context,
  WidgetRef ref, {
  required String userId,
  required WeightTrend trend,
}) async {
  final today = dayOnly(DateTime.now());
  final todayPoint = trend.pointForDate(today);
  final saved = await showWeightLogSheet(
    context,
    userId: userId,
    today: today,
    currentKg: todayPoint?.weightKg,
  );
  if (saved != true || !context.mounted) return;
  ScaffoldMessenger.maybeOf(context)
      ?.showSnackBar(const SnackBar(content: Text('Berat tersimpan')));
}

class _WeightView extends ConsumerWidget {
  const _WeightView({required this.userId});

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final trendAsync = ref.watch(weightTrendProvider);
    final trend = trendAsync.value;

    final Widget body;
    if (trend == null) {
      body = trendAsync.hasError
          ? _WeightError(onRetry: () => ref.invalidate(weightTrendProvider))
          : const _WeightSkeleton();
    } else if (trend.isEmpty) {
      body = _WeightEmpty(
        onLog: () => unawaited(
          _openLogSheet(context, ref, userId: userId, trend: trend),
        ),
      );
    } else {
      body = _WeightContent(
        trend: trend,
        onLog: () => unawaited(
          _openLogSheet(context, ref, userId: userId, trend: trend),
        ),
      );
    }

    return Scaffold(
      key: const Key('weight-page'),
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
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                  child: Text(
                    'Berat badan',
                    style: AppTypography.h1Style(palette.textPrimary),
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

class _WeightEmpty extends StatelessWidget {
  const _WeightEmpty({required this.onLog});

  final VoidCallback onLog;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Center(
      key: const Key('weight-empty-state'),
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
                Icons.monitor_weight_outlined,
                size: 24,
                color: palette.primaryText,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              'Belum ada catatan berat badan',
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
              'Catat berat hari ini untuk mulai melihat tren.',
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
              key: const Key('weight-empty-cta'),
              label: 'Catat berat hari ini',
              icon: Icons.add,
              expand: false,
              onPressed: onLog,
            ),
          ],
        ),
      ),
    );
  }
}

class _WeightError extends StatelessWidget {
  const _WeightError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Center(
      key: const Key('weight-error-state'),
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
              'Berat badan belum bisa dimuat',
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
              key: const Key('weight-retry'),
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

class _WeightContent extends StatelessWidget {
  const _WeightContent({required this.trend, required this.onLog});

  final WeightTrend trend;
  final VoidCallback onLog;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final latest = trend.latest!;
    final today = dayOnly(DateTime.now());
    final hasToday = trend.pointForDate(today) != null;

    // Most recent logs first, capped to the latest five.
    final recent = trend.points.reversed.take(5).toList();
    final heroStyle = AppTypography.heroStyle(palette.textPrimary)
        .copyWith(fontSize: 60, height: 64 / 60);

    return ListView(
      key: const Key('weight-content'),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 64),
      children: [
        Text(
          'BERAT TERAKHIR',
          style: AppTypography.sectionLabelStyle(palette.textSecondary),
        ),
        const SizedBox(height: AppSpacing.xs),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: AnimatedCountText(
            value: latest.weightKg,
            format: (v) => formatWeightKg(v),
            textKey: const Key('weight-latest'),
            style: heroStyle,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Align(
          alignment: Alignment.centerLeft,
          child: _DeltaRow(delta: trend.delta30Days),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Dicatat ${formatWeightLongDate(latest.date)}',
          key: const Key('weight-latest-date'),
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: 13,
            height: 18 / 13,
            fontWeight: FontWeight.w500,
            color: palette.textSecondary,
          ),
        ),
        const SizedBox(height: 20),
        FadeSlideIn(
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: palette.outline),
            ),
            child: WeightChart(trend: trend),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        PrimaryButton(
          key: const Key('weight-log-button'),
          label: hasToday ? 'Perbarui berat hari ini' : 'Catat berat hari ini',
          icon: Icons.add,
          onPressed: onLog,
        ),
        const SizedBox(height: 24),
        Text(
          'CATATAN TERAKHIR',
          style: AppTypography.sectionLabelStyle(palette.textSecondary),
        ),
        const SizedBox(height: AppSpacing.sm),
        Container(
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: palette.outline),
          ),
          child: Column(
            children: [
              for (var i = 0; i < recent.length; i++) ...[
                if (i > 0) Container(height: 1, color: palette.outline),
                FadeSlideIn(
                  delay: Duration(milliseconds: (i * 35).clamp(0, 175)),
                  child: Padding(
                    key: Key('weight-history-${dayKey(recent[i].date)}'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                      vertical: 14,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            formatWeightLongDate(recent[i].date),
                            style: TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: 15,
                              height: 20 / 15,
                              fontWeight: FontWeight.w500,
                              color: palette.textPrimary,
                            ),
                          ),
                        ),
                        Text(
                          formatWeightKg(recent[i].weightKg),
                          style: TextStyle(
                            fontFamily: AppTypography.displayFontFamily,
                            fontSize: 16,
                            height: 20 / 16,
                            fontWeight: FontWeight.w700,
                            color: palette.textPrimary,
                            fontFeatures: AppTypography.tabularFigures,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _DeltaRow extends StatelessWidget {
  const _DeltaRow({required this.delta});

  final double? delta;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final value = delta;

    if (value == null) {
      return Text(
        'Catat beberapa hari lagi untuk melihat tren 30 hari.',
        key: const Key('weight-delta-empty'),
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: 13,
          height: 18 / 13,
          fontWeight: FontWeight.w500,
          color: palette.textSecondary,
        ),
      );
    }

    final labelStyle = TextStyle(
      fontFamily: AppTypography.fontFamily,
      fontSize: 13,
      height: 18 / 13,
      fontWeight: FontWeight.w700,
      fontFeatures: AppTypography.tabularFigures,
    );

    if (value.abs() < 0.05) {
      return Container(
        key: const Key('weight-delta'),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(color: palette.outline),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.remove, size: 16, color: palette.textSecondary),
            const SizedBox(width: AppSpacing.xs),
            Text(
              'Stabil dalam 30 hari',
              style: labelStyle.copyWith(color: palette.textSecondary),
            ),
          ],
        ),
      );
    }

    final down = value < 0;
    final color = down ? palette.success : palette.textSecondary;
    return Container(
      key: const Key('weight-delta'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            down ? Icons.arrow_downward : Icons.arrow_upward,
            size: 16,
            color: color,
          ),
          const SizedBox(width: AppSpacing.xs),
          Text(
            '${formatWeightNumber(value.abs())} kg dalam 30 hari',
            style: labelStyle.copyWith(color: color),
          ),
        ],
      ),
    );
  }
}

class _WeightSkeleton extends StatelessWidget {
  const _WeightSkeleton();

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
      key: const Key('weight-skeleton'),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      children: [
        card(height: 150),
        const SizedBox(height: AppSpacing.lg),
        card(height: 270),
      ],
    );
  }
}
