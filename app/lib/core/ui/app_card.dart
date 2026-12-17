import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import 'neo_widgets.dart';

/// Shared Neo-Brutalist card primitive backed by [NeoSurface].
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.lg),
    this.backgroundColor,
    this.borderColor,
    this.borderWidth = AppBorderWidth.regular,
    this.shadowOffset = AppElevation.md,
    this.shadowColor,
    this.radius = AppRadius.md,
    this.onTap,
    this.inkKey,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? backgroundColor;
  final Color? borderColor;
  final double borderWidth;
  final double shadowOffset;
  final Color? shadowColor;
  final double radius;
  final VoidCallback? onTap;
  final Key? inkKey;

  @override
  Widget build(BuildContext context) {
    if (onTap == null) {
      return NeoSurface(
        padding: padding,
        backgroundColor: backgroundColor,
        borderColor: borderColor,
        borderWidth: borderWidth,
        shadowOffset: shadowOffset,
        shadowColor: shadowColor,
        radius: radius,
        child: child,
      );
    }

    return NeoPressable(
      pressDepth: shadowOffset > 0 ? 2 : 0,
      builder: (context, pressed) {
        final effectiveShadow = pressed
            ? (shadowOffset - 2).clamp(0.0, shadowOffset)
            : shadowOffset;
        final offset = pressed ? 2.0 : 0.0;
        return Transform.translate(
          offset: Offset(offset, offset),
          child: NeoSurface(
            backgroundColor: backgroundColor,
            borderColor: borderColor,
            borderWidth: borderWidth,
            shadowOffset: effectiveShadow,
            shadowColor: shadowColor,
            radius: radius,
            clipBehavior: Clip.antiAlias,
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                key: inkKey,
                onTap: onTap,
                child: Padding(padding: padding, child: child),
              ),
            ),
          ),
        );
      },
    );
  }
}
