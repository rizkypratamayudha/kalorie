import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import 'motion.dart';

/// Fuel calorie gauge: 10px rounded track in the palette outline, lime fill,
/// tick marks and a caption row. The fill animates once on load unless reduced
/// motion is requested.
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
      fontFamily: 'PlusJakartaSans',
      fontSize: 12,
      height: 16 / 12,
      fontWeight: FontWeight.w500,
      color: palette.textSecondary,
      fontFeatures: const [FontFeature.tabularFigures()],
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
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      height: 8,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: palette.outline,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor: value,
                          heightFactor: 1,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: palette.primary,
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (var i = 0; i <= 10; i++)
                          Container(
                            width: 1.5,
                            height: i % 5 == 0 ? 6 : 3,
                            color: palette.outline,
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
