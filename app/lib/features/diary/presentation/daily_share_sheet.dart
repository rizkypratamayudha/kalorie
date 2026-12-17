import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/ui/primary_button.dart';
import '../../foods/food_format.dart';
import '../../water/presentation/water_card.dart';
import '../../water/water_providers.dart';
import '../diary_providers.dart';

/// Pure text formatter for sharing a daily nutrition recap to WhatsApp/notes.
String formatDailyShareText({
  required String dateLabel,
  required double consumedKcal,
  required double targetKcal,
  required double proteinG,
  required double carbG,
  required double fatG,
  required double fiberG,
  required WaterDayState water,
  int activityKcal = 0,
  int streak = 0,
}) {
  final pct = targetKcal <= 0 ? 0 : ((consumedKcal / targetKcal) * 100).round();
  final lines = <String>[
    'Ringkasan Kaloriku — $dateLabel',
    targetKcal > 0
        ? 'Kalori: ${formatKcalNumber(consumedKcal)} / ${formatKcal(targetKcal)} ($pct%)'
        : 'Kalori: ${formatKcal(consumedKcal)}',
    'Makro: P ${formatQuantity(proteinG)} g · K ${formatQuantity(carbG)} g · L ${formatQuantity(fatG)} g',
    if (fiberG > 0)
      'Serat: ${formatQuantity(fiberG)} / ${recommendedDailyFiberG.round()} g',
    if (water.intakeMl > 0)
      'Air minum: ${formatWaterMl(water.intakeMl)} / ${formatWaterMl(water.targetMl)}',
    if (activityKcal > 0) 'Aktivitas: ${formatKcal(activityKcal)} terbakar',
    if (streak >= 1) 'Streak: $streak hari beruntun',
    '— kaloriku.my.id',
  ];
  return lines.join('\n');
}

/// Opens a Fuel-styled shareable daily summary card sheet with 1-tap clipboard
/// copy.
Future<void> showDailyShareSheet(
  BuildContext context, {
  required String dateLabel,
  required double consumedKcal,
  required double targetKcal,
  required double proteinG,
  required double carbG,
  required double fatG,
  required double fiberG,
  required WaterDayState water,
  int activityKcal = 0,
  int streak = 0,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: context.palette.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) => _DailyShareSheet(
      dateLabel: dateLabel,
      consumedKcal: consumedKcal,
      targetKcal: targetKcal,
      proteinG: proteinG,
      carbG: carbG,
      fatG: fatG,
      fiberG: fiberG,
      water: water,
      activityKcal: activityKcal,
      streak: streak,
    ),
  );
}

class _DailyShareSheet extends StatefulWidget {
  const _DailyShareSheet({
    required this.dateLabel,
    required this.consumedKcal,
    required this.targetKcal,
    required this.proteinG,
    required this.carbG,
    required this.fatG,
    required this.fiberG,
    required this.water,
    required this.activityKcal,
    required this.streak,
  });

  final String dateLabel;
  final double consumedKcal;
  final double targetKcal;
  final double proteinG;
  final double carbG;
  final double fatG;
  final double fiberG;
  final WaterDayState water;
  final int activityKcal;
  final int streak;

  @override
  State<_DailyShareSheet> createState() => _DailyShareSheetState();
}

class _DailyShareSheetState extends State<_DailyShareSheet> {
  bool _copied = false;

  Future<void> _copySummary() async {
    final text = formatDailyShareText(
      dateLabel: widget.dateLabel,
      consumedKcal: widget.consumedKcal,
      targetKcal: widget.targetKcal,
      proteinG: widget.proteinG,
      carbG: widget.carbG,
      fatG: widget.fatG,
      fiberG: widget.fiberG,
      water: widget.water,
      activityKcal: widget.activityKcal,
      streak: widget.streak,
    );
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final pct = widget.targetKcal <= 0
        ? 0
        : ((widget.consumedKcal / widget.targetKcal) * 100).round();
    final fraction = widget.targetKcal <= 0
        ? 0.0
        : (widget.consumedKcal / widget.targetKcal).clamp(0.0, 1.0).toDouble();

    // High-contrast Fuel dark poster card so it looks crisp both in light/dark
    // themes and when screenshotted for IG Story / WhatsApp.
    const cardBg = Color(0xFF12110D);
    const cardSurface = Color(0xFF1C1A13);
    const cardInk = Color(0xFFF5F1E6);
    const cardMuted = Color(0xFF9B9688);
    const cardLine = Color(0xFF2D2A21);
    const lime = Color(0xFFC6F24E);

    return SafeArea(
      top: false,
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: SingleChildScrollView(
            key: const Key('daily-share-sheet'),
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
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Bagikan ringkasan',
                        style: AppTypography.h1Style(palette.textPrimary),
                      ),
                    ),
                    IconButton(
                      key: const Key('daily-share-close'),
                      tooltip: 'Tutup',
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                Container(
                  key: const Key('daily-share-poster'),
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: cardLine),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: lime,
                              borderRadius: BorderRadius.circular(
                                AppRadius.pill,
                              ),
                            ),
                            child: const Text(
                              'KALORIKU',
                              style: TextStyle(
                                fontFamily: AppTypography.displayFontFamily,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.0,
                                color: cardBg,
                              ),
                            ),
                          ),
                          const Spacer(),
                          Text(
                            widget.dateLabel,
                            style: const TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: cardMuted,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            formatKcalNumber(widget.consumedKcal),
                            style: const TextStyle(
                              fontFamily: AppTypography.displayFontFamily,
                              fontSize: 44,
                              height: 48 / 44,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -1.4,
                              color: cardInk,
                              fontFeatures: AppTypography.tabularFigures,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            widget.targetKcal > 0
                                ? '/ ${formatKcal(widget.targetKcal)}'
                                : 'kkal',
                            style: const TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: cardMuted,
                              fontFeatures: AppTypography.tabularFigures,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        child: LayoutBuilder(
                          builder: (context, constraints) => Stack(
                            children: [
                              Container(
                                height: 7,
                                width: constraints.maxWidth,
                                color: cardLine,
                              ),
                              Container(
                                height: 7,
                                width: constraints.maxWidth * fraction,
                                color: lime,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '$pct% dari target harian',
                        style: const TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: lime,
                          fontFeatures: AppTypography.tabularFigures,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: _PosterStat(
                              label: 'Protein',
                              value: '${formatQuantity(widget.proteinG)} g',
                              dot: AppPalette.dark.protein,
                              surface: cardSurface,
                              line: cardLine,
                              ink: cardInk,
                              muted: cardMuted,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _PosterStat(
                              label: 'Karbo',
                              value: '${formatQuantity(widget.carbG)} g',
                              dot: AppPalette.dark.carb,
                              surface: cardSurface,
                              line: cardLine,
                              ink: cardInk,
                              muted: cardMuted,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _PosterStat(
                              label: 'Lemak',
                              value: '${formatQuantity(widget.fatG)} g',
                              dot: AppPalette.dark.fat,
                              surface: cardSurface,
                              line: cardLine,
                              ink: cardInk,
                              muted: cardMuted,
                            ),
                          ),
                        ],
                      ),
                      if (widget.fiberG > 0 ||
                          widget.water.intakeMl > 0 ||
                          widget.activityKcal > 0 ||
                          widget.streak >= 1) ...[
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            if (widget.fiberG > 0)
                              _PosterChip(
                                text: 'Serat ${formatQuantity(widget.fiberG)} g',
                                surface: cardSurface,
                                line: cardLine,
                                ink: cardInk,
                              ),
                            if (widget.water.intakeMl > 0)
                              _PosterChip(
                                text: 'Air ${formatWaterMl(widget.water.intakeMl)}',
                                surface: cardSurface,
                                line: cardLine,
                                ink: cardInk,
                              ),
                            if (widget.activityKcal > 0)
                              _PosterChip(
                                text:
                                    'Aktivitas ${formatKcal(widget.activityKcal)}',
                                surface: cardSurface,
                                line: cardLine,
                                ink: cardInk,
                              ),
                            if (widget.streak >= 1)
                              _PosterChip(
                                text: '${widget.streak} hari beruntun',
                                surface: cardSurface,
                                line: cardLine,
                                ink: lime,
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                PrimaryButton(
                  key: const Key('daily-share-copy'),
                  label: _copied ? 'Ringkasan disalin!' : 'Salin ringkasan teks',
                  icon: _copied ? Icons.check_rounded : Icons.copy_rounded,
                  onPressed: () => unawaited(_copySummary()),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PosterStat extends StatelessWidget {
  const _PosterStat({
    required this.label,
    required this.value,
    required this.dot,
    required this.surface,
    required this.line,
    required this.ink,
    required this.muted,
  });

  final String label;
  final String value;
  final Color dot;
  final Color surface;
  final Color line;
  final Color ink;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(shape: BoxShape.circle, color: dot),
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: muted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontFamily: AppTypography.displayFontFamily,
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: ink,
              fontFeatures: AppTypography.tabularFigures,
            ),
          ),
        ],
      ),
    );
  }
}

class _PosterChip extends StatelessWidget {
  const _PosterChip({
    required this.text,
    required this.surface,
    required this.line,
    required this.ink,
  });

  final String text;
  final Color surface;
  final Color line;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: line),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: ink,
          fontFeatures: AppTypography.tabularFigures,
        ),
      ),
    );
  }
}
