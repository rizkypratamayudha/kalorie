import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import '../theme/app_typography.dart';
import 'motion.dart';

/// Neo-Brutalist Fuel calorie gauge: 14px crisp bordered track, acid-lime fill
/// with an ink right-edge cap, ruler ticks, and tabular caption row.
class FuelGauge extends StatelessWidget {
  const FuelGauge({
    super.key,
    required this.fraction,
    required this.leftCaption,
    required this.rightCaption,
    this.leftValue,
    this.leftFormatter,
  });

  final double fraction;
  final String leftCaption;
  final String rightCaption;

  /// Optional numeric value for [leftCaption] rendered with
  /// [AnimatedCountText] using [leftFormatter]; when null the caption is plain.
  final double? leftValue;
  final String Function(double value)? leftFormatter;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final target = fraction.isFinite ? fraction.clamp(0.0, 1.0) : 0.0;

    final captionStyle = TextStyle(
      fontFamily: AppTypography.fontFamily,
      fontSize: 12,
      height: 16 / 12,
      fontWeight: FontWeight.w700,
      color: palette.textSecondary,
      fontFeatures: AppTypography.tabularFigures,
    );

    return Semantics(
      container: true,
      label: 'Grafik kalori harian: $leftCaption, $rightCaption',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween<double>(
                begin: reduceMotion ? target : 0,
                end: target,
              ),
              duration: reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 800),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) {
                final clamped = value.clamp(0.0, 1.0);
                final showRightCap = clamped > 0.02 && clamped < 0.99;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      height: 14,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: palette.background,
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                        border: Border.all(
                          color: palette.borderStrong,
                          width: AppBorderWidth.regular,
                        ),
                      ),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor: clamped,
                          heightFactor: 1,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: palette.primary,
                              border: showRightCap
                                  ? Border(
                                      right: BorderSide(
                                        color: palette.borderStrong,
                                        width: AppBorderWidth.regular,
                                      ),
                                    )
                                  : null,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (var i = 0; i <= 10; i++)
                          Container(
                            width: i % 5 == 0 ? 2 : 1.5,
                            height: i % 5 == 0 ? 6 : 3,
                            color: i % 5 == 0
                                ? palette.borderStrong
                                : palette.border.withValues(alpha: 0.45),
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: leftValue != null && leftFormatter != null
                      ? AnimatedCountText(
                          value: leftValue!,
                          format: leftFormatter,
                          style: captionStyle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        )
                      : Text(
                          leftCaption,
                          style: captionStyle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                ),
                const SizedBox(width: 12),
                Text(rightCaption, style: captionStyle, maxLines: 1),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
