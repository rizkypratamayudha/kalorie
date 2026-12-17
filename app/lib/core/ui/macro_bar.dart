import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import '../theme/app_typography.dart';

class MacroBar extends StatelessWidget {
  const MacroBar({
    super.key,
    required this.label,
    required this.value,
    required this.target,
    required this.color,
  });

  final String label;
  final double value;
  final double target;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fraction = target <= 0 ? 0.0 : (value / target).clamp(0.0, 1.0);
    final textTheme = Theme.of(context).textTheme;
    final valueText = value.toStringAsFixed(0);
    final targetText = target.toStringAsFixed(0);

    return Semantics(
      label: '$label $valueText dari $targetText gram',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(2),
                      border: Border.all(color: palette.border, width: 1),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(label, style: textTheme.labelLarge),
                ],
              ),
              Text(
                '$valueText / $targetText g',
                style: textTheme.labelMedium?.copyWith(
                  fontFamily: AppTypography.displayFontFamily,
                  fontWeight: FontWeight.w700,
                  color: palette.textPrimary,
                  fontFeatures: AppTypography.tabularFigures,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          LayoutBuilder(
            builder: (context, constraints) {
              return Container(
                height: 10,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: palette.background,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: palette.border,
                    width: AppBorderWidth.thin,
                  ),
                ),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: SizedBox(
                    width: constraints.maxWidth * fraction,
                    height: double.infinity,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: color,
                        border: fraction > 0.02 && fraction < 0.99
                            ? Border(
                                right: BorderSide(
                                  color: palette.border,
                                  width: AppBorderWidth.thin,
                                ),
                              )
                            : null,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
