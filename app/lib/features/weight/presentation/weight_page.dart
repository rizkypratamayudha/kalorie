import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/db/db_dates.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/ui/empty_state.dart';
import '../../../core/ui/motion.dart';
import '../../../core/ui/neo_widgets.dart';
import '../../../core/ui/primary_button.dart';
import '../../onboarding/onboarding_providers.dart';
import '../weight_format.dart';
import '../weight_input.dart';
import '../weight_providers.dart';
import '../weight_trend.dart';
import 'weight_chart.dart';
import 'weight_log_sheet.dart';

/// Berat badan (`/berat`): Neo-Brutalist latest weight, 30-day change,
/// interactive line chart with a 7-day moving average, target goal projection,
/// recent logs, and adaptive 2-column desktop layout.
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
            constraints: const BoxConstraints(maxWidth: 560),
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
                      child: NeoSurface(
                        padding: const EdgeInsets.all(AppSpacing.xl),
                        radius: AppRadius.lg,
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

Future<void> _openGoalDialog(
  BuildContext context,
  WidgetRef ref, {
  required String userId,
  double? currentGoalKg,
}) async {
  final result = await showDialog<_WeightGoalAction>(
    context: context,
    builder: (_) => _WeightGoalDialog(initialKg: currentGoalKg),
  );
  if (result == null) return;
  final repo = ref.read(weightGoalRepositoryProvider);
  if (result.cleared) {
    await repo.clearGoal(userId: userId);
  } else if (result.goalKg != null) {
    await repo.setGoalKg(userId: userId, kg: result.goalKg!);
  }
}

class _WeightView extends ConsumerWidget {
  const _WeightView({required this.userId});

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final trendAsync = ref.watch(weightTrendProvider);
    final goalKg = ref.watch(weightGoalProvider).value;
    final plannedRate = ref.watch(profileProvider).value?.goalRateKgWeek;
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
        goalKg: goalKg,
        plannedRateKgPerWeek: plannedRate,
        onLog: () => unawaited(
          _openLogSheet(context, ref, userId: userId, trend: trend),
        ),
        onEditGoal: () => unawaited(
          _openGoalDialog(
            context,
            ref,
            userId: userId,
            currentGoalKg: goalKg,
          ),
        ),
      );
    }

    return Scaffold(
      key: const Key('weight-page'),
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
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: isWide ? 1120 : 560,
                      ),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Berat badan',
                          style: AppTypography.h1Style(palette.textPrimary),
                        ),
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

class _WeightEmpty extends StatelessWidget {
  const _WeightEmpty({required this.onLog});

  final VoidCallback onLog;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      key: const Key('weight-empty-state'),
      constraints: const BoxConstraints(maxWidth: 560),
      child: EmptyState(
        icon: Icons.monitor_weight_outlined,
        title: 'Belum ada catatan berat badan',
        message: 'Catat berat hari ini untuk mulai melihat tren.',
        action: PrimaryButton(
          key: const Key('weight-empty-cta'),
          label: 'Catat berat hari ini',
          icon: Icons.add,
          expand: false,
          onPressed: onLog,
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
    return ConstrainedBox(
      key: const Key('weight-error-state'),
      constraints: const BoxConstraints(maxWidth: 560),
      child: EmptyState(
        icon: Icons.error_outline,
        title: 'Berat badan belum bisa dimuat',
        message: 'Data lokal belum bisa dibaca. Coba lagi.',
        action: PrimaryButton(
          key: const Key('weight-retry'),
          label: 'Coba lagi',
          expand: false,
          onPressed: onRetry,
        ),
      ),
    );
  }
}

class _WeightContent extends StatelessWidget {
  const _WeightContent({
    required this.trend,
    required this.onLog,
    required this.onEditGoal,
    this.goalKg,
    this.plannedRateKgPerWeek,
  });

  final WeightTrend trend;
  final double? goalKg;
  final double? plannedRateKgPerWeek;
  final VoidCallback onLog;
  final VoidCallback onEditGoal;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final latest = trend.latest!;
    final today = dayOnly(DateTime.now());
    final hasToday = trend.pointForDate(today) != null;

    // Most recent logs first, capped to the latest five.
    final recent = trend.points.reversed.take(5).toList();
    final heroStyle = AppTypography.heroStyle(palette.textPrimary)
        .copyWith(fontSize: 56, height: 60 / 56);

    final heroCard = NeoSurface(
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
              label: 'BERAT TERAKHIR',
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
              fontWeight: FontWeight.w600,
              color: palette.textSecondary,
            ),
          ),
        ],
      ),
    );

    final chartCard = FadeSlideIn(
      child: NeoSurface(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
        borderWidth: AppBorderWidth.regular,
        shadowOffset: AppElevation.md,
        radius: AppRadius.lg,
        child: WeightChart(trend: trend, goalKg: goalKg),
      ),
    );

    final goalCard = _WeightGoalCard(
      projection: goalKg == null
          ? null
          : trend.projectGoal(
              goalKg: goalKg!,
              plannedRateKgPerWeek: plannedRateKgPerWeek,
            ),
      onEdit: onEditGoal,
    );

    final logButton = PrimaryButton(
      key: const Key('weight-log-button'),
      label: hasToday ? 'Perbarui berat hari ini' : 'Catat berat hari ini',
      icon: Icons.add,
      onPressed: onLog,
    );

    final recentLogsSection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NeoSectionHeader(
          title: 'CATATAN TERAKHIR',
          markerColor: palette.primary,
          textColor: palette.textSecondary,
        ),
        const SizedBox(height: AppSpacing.sm),
        NeoSurface(
          borderWidth: AppBorderWidth.regular,
          shadowOffset: AppElevation.md,
          radius: AppRadius.lg,
          clipBehavior: Clip.antiAlias,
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

    return ListView(
      key: const Key('weight-content'),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 64),
      children: [
        NeoAdaptiveTwoColumn(
          leftFlex: 6,
          rightFlex: 5,
          left: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              heroCard,
              const SizedBox(height: 18),
              chartCard,
              const SizedBox(height: AppSpacing.md),
              goalCard,
            ],
          ),
          right: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              logButton,
              const SizedBox(height: 24),
              recentLogsSection,
            ],
          ),
          mobileChildren: [
            heroCard,
            const SizedBox(height: 18),
            chartCard,
            const SizedBox(height: AppSpacing.md),
            goalCard,
            const SizedBox(height: AppSpacing.lg),
            logButton,
            const SizedBox(height: 24),
            recentLogsSection,
          ],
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
          color: palette.background,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(color: palette.border, width: AppBorderWidth.thin),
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
        color: down ? color.withValues(alpha: 0.12) : palette.background,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(
          color: down ? color : palette.border,
          width: AppBorderWidth.thin,
        ),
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
    Widget card({double height = 88}) => NeoSurface(
      height: height,
      radius: AppRadius.lg,
      shadowOffset: 3,
      child: const SizedBox.shrink(),
    );

    return ListView(
      key: const Key('weight-skeleton'),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                card(height: 160),
                const SizedBox(height: AppSpacing.lg),
                card(height: 270),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _WeightGoalCard extends StatelessWidget {
  const _WeightGoalCard({
    required this.projection,
    required this.onEdit,
  });

  final WeightGoalProjection? projection;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final p = projection;

    if (p == null) {
      return NeoSurface(
        key: const Key('weight-goal-card'),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        borderWidth: AppBorderWidth.regular,
        shadowOffset: AppElevation.md,
        radius: AppRadius.lg,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  NeoSectionHeader(
                    title: 'TARGET BERAT',
                    markerColor: palette.accent,
                    textColor: palette.textSecondary,
                    markerSize: 8,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Atur target berat untuk melihat progres & perkiraan tanggal tercapai.',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: 12,
                      height: 16 / 12,
                      fontWeight: FontWeight.w500,
                      color: palette.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            OutlinedButton(
              key: const Key('weight-goal-set'),
              onPressed: onEdit,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 40),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
              ),
              child: const Text('Atur target'),
            ),
          ],
        ),
      );
    }

    final remainingAbs = formatWeightNumber(p.remainingKg.abs());
    final String remainingLabel;
    if (p.isReached) {
      remainingLabel = 'Target berat tercapai!';
    } else if (p.remainingKg < 0) {
      remainingLabel = 'Sisa turun $remainingAbs kg';
    } else {
      remainingLabel = 'Sisa naik $remainingAbs kg';
    }

    final String projectionCopy;
    if (p.isReached) {
      projectionCopy = 'Pertahankan pola makan dan aktivitasmu.';
    } else if (p.estimatedDate != null && p.estimatedWeeks != null) {
      final dateStr = formatWeightLongDate(p.estimatedDate!);
      projectionCopy = p.isActualRate
          ? 'Perkiraan tercapai dalam ~${p.estimatedWeeks} minggu ($dateStr) '
                'berdasarkan trenmu.'
          : 'Sekitar ~${p.estimatedWeeks} minggu lagi ($dateStr) sesuai '
                'laju target profil.';
    } else {
      projectionCopy =
          'Catat berat secara rutin untuk melihat perkiraan tanggal tercapai.';
    }

    final pct = (p.progress * 100).round();
    final barColor = p.isReached ? palette.success : palette.accent;

    return NeoSurface(
      key: const Key('weight-goal-card'),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      borderWidth: AppBorderWidth.regular,
      shadowOffset: AppElevation.md,
      radius: AppRadius.lg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: NeoSectionHeader(
                  title: 'TARGET BERAT',
                  markerColor: barColor,
                  textColor: palette.textSecondary,
                  markerSize: 8,
                ),
              ),
              TextButton(
                key: const Key('weight-goal-edit'),
                onPressed: onEdit,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  minimumSize: const Size(0, 32),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  foregroundColor: palette.textPrimary,
                  textStyle: const TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: const Text('Ubah'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                formatWeightKg(p.goalKg),
                key: const Key('weight-goal-value'),
                style: TextStyle(
                  fontFamily: AppTypography.displayFontFamily,
                  fontSize: 24,
                  height: 28 / 24,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.4,
                  color: palette.textPrimary,
                  fontFeatures: AppTypography.tabularFigures,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  remainingLabel,
                  key: const Key('weight-goal-remaining'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: 13,
                    height: 18 / 13,
                    fontWeight: FontWeight.w700,
                    color: p.isReached ? palette.success : palette.textSecondary,
                  ),
                ),
              ),
              Text(
                '$pct%',
                style: TextStyle(
                  fontFamily: AppTypography.displayFontFamily,
                  fontSize: 12,
                  height: 16 / 12,
                  fontWeight: FontWeight.w700,
                  color: palette.textPrimary,
                  fontFeatures: AppTypography.tabularFigures,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            height: 8,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: palette.background,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(
                color: palette.border,
                width: AppBorderWidth.thin,
              ),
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
                  width: constraints.maxWidth * p.progress,
                  color: barColor,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            projectionCopy,
            key: const Key('weight-goal-projection'),
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: 12,
              height: 17 / 12,
              fontWeight: FontWeight.w500,
              color: palette.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _WeightGoalAction {
  const _WeightGoalAction.save(this.goalKg) : cleared = false;
  const _WeightGoalAction.clear() : goalKg = null, cleared = true;

  final double? goalKg;
  final bool cleared;
}

class _WeightGoalDialog extends StatefulWidget {
  const _WeightGoalDialog({this.initialKg});

  final double? initialKg;

  @override
  State<_WeightGoalDialog> createState() => _WeightGoalDialogState();
}

class _WeightGoalDialogState extends State<_WeightGoalDialog> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.initialKg == null
          ? ''
          : formatWeightNumber(widget.initialKg!),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final err = validateWeightInput(_controller.text);
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    final parsed = parseWeightInput(_controller.text)!;
    Navigator.of(context).pop(_WeightGoalAction.save(parsed));
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return AlertDialog(
      title: const Text('Target berat badan'),
      content: TextField(
        key: const Key('weight-goal-input'),
        controller: _controller,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
        ],
        decoration: InputDecoration(
          labelText: 'Target berat (kg)',
          hintText: 'Contoh: 62,5',
          suffixText: 'kg',
          errorText: _error,
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        if (widget.initialKg != null)
          TextButton(
            key: const Key('weight-goal-clear'),
            onPressed: () =>
                Navigator.of(context).pop(const _WeightGoalAction.clear()),
            style: TextButton.styleFrom(foregroundColor: palette.danger),
            child: const Text('Hapus'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          key: const Key('weight-goal-save'),
          onPressed: _submit,
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}
