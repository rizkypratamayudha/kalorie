import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_tokens.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/ui/fuel_gauge.dart';
import '../../../../core/ui/motion.dart';
import '../../../../core/ui/neo_widgets.dart';
import '../../../activity/activity_providers.dart';
import '../../../foods/food_format.dart';
import '../../diary_activity.dart';
import '../../diary_providers.dart';

/// Unified Neo-Brutalist Hero card combining the remaining calorie readout,
/// share button, and [FuelGauge] inside one crisp bordered block.
class DiaryHeroCard extends StatelessWidget {
  const DiaryHeroCard({
    super.key,
    required this.label,
    required this.value,
    required this.consumed,
    required this.targetKcal,
    required this.remainingCopy,
    required this.dayPct,
    required this.dayFraction,
    required this.overTarget,
    this.onShare,
  });

  final String label;
  final double value;
  final double consumed;
  final double targetKcal;
  final String remainingCopy;
  final int dayPct;
  final double dayFraction;
  final bool overTarget;
  final VoidCallback? onShare;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final sublineStyle = TextStyle(
      fontFamily: AppTypography.displayFontFamily,
      fontSize: 13,
      height: 18 / 13,
      fontWeight: FontWeight.w700,
      color: palette.textPrimary,
      fontFeatures: AppTypography.tabularFigures,
    );
    final unitStyle = TextStyle(
      fontFamily: AppTypography.fontFamily,
      fontSize: 16,
      height: 20 / 16,
      fontWeight: FontWeight.w700,
      color: palette.textSecondary,
    );

    return NeoSurface(
      borderColor: palette.borderStrong,
      borderWidth: AppBorderWidth.regular,
      shadowOffset: 5,
      radius: AppRadius.lg,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              NeoBadge(
                label: label,
                backgroundColor: overTarget
                    ? palette.danger.withValues(alpha: 0.14)
                    : palette.primary,
                foregroundColor: overTarget
                    ? palette.danger
                    : palette.onPrimary,
                borderColor: overTarget ? palette.danger : palette.borderStrong,
                dotColor: overTarget ? palette.danger : palette.accent,
              ),
              const Spacer(),
              if (onShare != null)
                NeoPressable(
                  pressDepth: 1.5,
                  child: Container(
                    decoration: BoxDecoration(
                      color: palette.background,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: palette.border,
                        width: AppBorderWidth.thin,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: palette.shadow,
                          offset: const Offset(2, 2),
                          blurRadius: 0,
                        ),
                      ],
                    ),
                    child: IconButton(
                      key: const Key('diary-share-day'),
                      tooltip: 'Bagikan ringkasan hari ini',
                      onPressed: onShare,
                      iconSize: 17,
                      padding: const EdgeInsets.all(5),
                      constraints: const BoxConstraints(
                        minWidth: 34,
                        minHeight: 34,
                      ),
                      visualDensity: VisualDensity.compact,
                      style: IconButton.styleFrom(
                        foregroundColor: palette.textPrimary,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: const Icon(Icons.ios_share_rounded),
                    ),
                  ),
                ),
            ],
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
                  value: value,
                  format: (v) => formatKcalNumber(v),
                  textKey: const Key('diary-remaining-value'),
                  style: AppTypography.heroStyle(palette.textPrimary),
                ),
                const SizedBox(width: 8),
                Text('kkal', style: unitStyle),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: palette.background,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(
                    color: palette.border,
                    width: AppBorderWidth.thin,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${formatKcalNumber(consumed)} / '
                      '${formatKcalNumber(targetKcal)}',
                      key: const Key('diary-consumed-target'),
                      style: sublineStyle,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'kkal',
                      style: sublineStyle.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                remainingCopy,
                key: const Key('diary-remaining-copy'),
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
          const SizedBox(height: 14),
          FuelGauge(
            key: const Key('diary-fuel-gauge'),
            fraction: dayFraction,
            leftCaption: '$dayPct% dari target',
            leftValue: dayPct.toDouble(),
            leftFormatter: (v) => '${v.round()}% dari target',
            rightCaption: 'Target ${formatKcal(targetKcal)}',
          ),
        ],
      ),
    );
  }
}

class DiaryMacroBento extends StatelessWidget {
  const DiaryMacroBento({
    super.key,
    required this.protein,
    required this.proteinTarget,
    required this.carb,
    required this.carbTarget,
    required this.fat,
    required this.fatTarget,
    required this.targetKcal,
    required this.dayPct,
    required this.dayFraction,
  });

  final double protein;
  final double proteinTarget;
  final double carb;
  final double carbTarget;
  final double fat;
  final double fatTarget;
  final double targetKcal;
  final int dayPct;
  final double dayFraction;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    String macroValue(double value, double target) =>
        '${formatQuantity(value)} / ${formatQuantity(target)} g';

    String macroCaption(double value, double target) {
      if (target <= 0) return 'tanpa target';
      final left = target - value;
      if (left <= 0) return 'tercapai';
      return 'kurang ${formatQuantity(left)} g';
    }

    double fraction(double value, double target) {
      if (target <= 0 || !value.isFinite) return 0;
      return (value / target).clamp(0.0, 1.0).toDouble();
    }

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _MacroStatTile(
                key: const Key('diary-stat-protein'),
                label: 'Protein',
                value: macroValue(protein, proteinTarget),
                caption: macroCaption(protein, proteinTarget),
                accent: palette.protein,
                fraction: fraction(protein, proteinTarget),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _MacroStatTile(
                key: const Key('diary-stat-carb'),
                label: 'Karbo',
                value: macroValue(carb, carbTarget),
                caption: macroCaption(carb, carbTarget),
                accent: palette.carb,
                fraction: fraction(carb, carbTarget),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _MacroStatTile(
                key: const Key('diary-stat-fat'),
                label: 'Lemak',
                value: macroValue(fat, fatTarget),
                caption: macroCaption(fat, fatTarget),
                accent: palette.fat,
                fraction: fraction(fat, fatTarget),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _MacroStatTile(
                key: const Key('diary-stat-target'),
                label: 'Target',
                value: formatKcal(targetKcal),
                caption: '$dayPct% terpakai',
                accent: palette.primary,
                fraction: dayFraction,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _MacroStatTile extends StatelessWidget {
  const _MacroStatTile({
    super.key,
    required this.label,
    required this.value,
    required this.caption,
    required this.accent,
    required this.fraction,
  });

  final String label;
  final String value;
  final String caption;
  final Color accent;
  final double fraction;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fill = fraction.isFinite ? fraction.clamp(0.0, 1.0).toDouble() : 0.0;
    return Semantics(
      container: true,
      label: '$label $value, $caption',
      child: ExcludeSemantics(
        child: NeoSurface(
          padding: const EdgeInsets.all(12),
          radius: AppRadius.md,
          borderWidth: AppBorderWidth.regular,
          shadowOffset: 3,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    width: 24,
                    height: 6,
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: BorderRadius.circular(3),
                      border: Border.all(
                        color: palette.border,
                        width: 1,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: 12,
                        height: 16 / 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                        color: palette.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 28,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    style: AppTypography.statValueStyle(palette.textPrimary),
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                caption,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: 11,
                  height: 14 / 11,
                  fontWeight: FontWeight.w600,
                  color: palette.textSecondary,
                  fontFeatures: AppTypography.tabularFigures,
                ),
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
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: fill,
                    heightFactor: 1,
                    child: ColoredBox(color: accent),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Compact Neo-Brutalist strip showing estimated daily dietary fiber.
class DiaryFiberStrip extends StatelessWidget {
  const DiaryFiberStrip({super.key, required this.fiberG});

  final double fiberG;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fraction = (fiberG / recommendedDailyFiberG).clamp(0.0, 1.0).toDouble();
    final targetMet = fiberG >= recommendedDailyFiberG;
    return NeoSurface(
      key: const Key('diary-fiber-summary'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      borderWidth: AppBorderWidth.thin,
      shadowOffset: AppElevation.sm,
      radius: AppRadius.md,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: palette.success,
                  borderRadius: BorderRadius.circular(2),
                  border: Border.all(color: palette.border, width: 1),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Serat harian',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: 12,
                  height: 16 / 12,
                  fontWeight: FontWeight.w700,
                  color: palette.textPrimary,
                ),
              ),
              const Spacer(),
              Text(
                '${formatQuantity(fiberG)} / ${recommendedDailyFiberG.round()} g',
                key: const Key('diary-fiber-value'),
                style: TextStyle(
                  fontFamily: AppTypography.displayFontFamily,
                  fontSize: 12,
                  height: 16 / 12,
                  fontWeight: FontWeight.w700,
                  color: targetMet ? palette.success : palette.textPrimary,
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
                  width: constraints.maxWidth * fraction,
                  color: palette.success,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact Neo-Brutalist surface with the rolling 7-day recap.
class DiaryWeeklySummaryStrip extends StatelessWidget {
  const DiaryWeeklySummaryStrip({super.key, required this.summary});

  final WeeklySummary summary;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final copy = summary.isEmpty
        ? 'Belum ada catatan minggu ini'
        : '7 hari terakhir · rata-rata ${formatKcal(summary.averageKcal)} · '
              '${summary.daysLogged} hari tercatat';
    return NeoSurface(
      key: const Key('diary-weekly-summary'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      borderWidth: AppBorderWidth.thin,
      shadowOffset: AppElevation.sm,
      radius: AppRadius.md,
      child: Row(
        children: [
          Icon(
            Icons.calendar_view_week_rounded,
            size: 16,
            color: palette.textSecondary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              copy,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: 12,
                height: 16 / 12,
                fontWeight: FontWeight.w600,
                color: palette.textSecondary,
                fontFeatures: AppTypography.tabularFigures,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact Neo-Brutalist surface with today's estimated calories out.
class DiaryCaloriesOutCard extends StatelessWidget {
  const DiaryCaloriesOutCard({
    super.key,
    required this.summary,
    required this.consumed,
    required this.onAddActivity,
  });

  final CaloriesOutSummary summary;
  final double consumed;
  final VoidCallback onAddActivity;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final totalOut = summary.totalOutKcal;
    final hasOut = totalOut != null;

    final valueText = hasOut
        ? formatKcal(totalOut)
        : summary.activityKcal > 0
        ? formatKcal(summary.activityKcal)
        : '—';
    final breakdown = hasOut
        ? 'TDEE ${formatKcal(summary.tdee!)} + aktivitas '
              '${formatKcal(summary.activityKcal)}'
        : summary.activityKcal > 0
        ? 'Aktivitas ${formatKcal(summary.activityKcal)} · TDEE belum '
              'tersedia'
        : 'TDEE belum tersedia — catat berat badan';

    String? balance;
    if (hasOut) {
      if (consumed <= 0) {
        balance = 'Belum ada makanan tercatat';
      } else {
        final net = consumed - totalOut;
        if (net.abs() < 1) {
          balance = 'Energi masuk dan keluar seimbang';
        } else if (net < 0) {
          balance = 'Defisit ${formatKcal(net.abs())} hari ini';
        } else {
          balance = 'Surplus ${formatKcal(net)} hari ini';
        }
      }
    }

    final labelStyle = TextStyle(
      fontFamily: AppTypography.fontFamily,
      fontSize: 12,
      height: 16 / 12,
      fontWeight: FontWeight.w500,
      color: palette.textSecondary,
      fontFeatures: AppTypography.tabularFigures,
    );

    return NeoSurface(
      key: const Key('diary-calories-out'),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      borderWidth: AppBorderWidth.regular,
      shadowOffset: 3,
      radius: AppRadius.md,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: NeoSectionHeader(
                  title: 'KALORI KELUAR',
                  markerColor: palette.accent,
                  textColor: palette.textSecondary,
                  markerSize: 8,
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                key: const Key('diary-activity-add'),
                onPressed: onAddActivity,
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  side: BorderSide(
                    color: palette.border,
                    width: AppBorderWidth.thin,
                  ),
                  textStyle: const TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                icon: const Icon(Icons.add_rounded, size: 15),
                label: const Text('Catat aktivitas'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            valueText,
            key: const Key('diary-calories-out-total'),
            style: TextStyle(
              fontFamily: AppTypography.displayFontFamily,
              fontSize: 22,
              height: 26 / 22,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.4,
              color: palette.textPrimary,
              fontFeatures: AppTypography.tabularFigures,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            breakdown,
            key: const Key('diary-calories-out-breakdown'),
            style: labelStyle,
          ),
          if (balance != null) ...[
            const SizedBox(height: 6),
            Text(
              balance,
              key: const Key('diary-energy-balance'),
              style: labelStyle.copyWith(
                fontWeight: FontWeight.w700,
                color: palette.textPrimary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
