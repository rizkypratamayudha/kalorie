import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import 'neo_widgets.dart';

class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.expand = true,
    this.labelWidget,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool expand;

  /// Optional animated label (e.g. [AnimatedCountText]) replacing the plain
  /// [Text] while keeping [label] as the static fallback/semantics text.
  final Widget? labelWidget;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final enabled = onPressed != null;
    final labelChild = labelWidget ?? Text(label);
    final child = icon == null
        ? labelChild
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 20),
              const SizedBox(width: AppSpacing.sm),
              labelChild,
            ],
          );

    final button = FilledButton(onPressed: onPressed, child: child);
    final framed = NeoPressable(
      enabled: enabled,
      pressDepth: 2,
      builder: (context, pressed) {
        final shadowOffset = enabled ? (pressed ? 1.0 : 3.0) : 0.0;
        final dx = pressed ? 2.0 : 0.0;
        return Transform.translate(
          offset: Offset(dx, dx),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              boxShadow: shadowOffset > 0
                  ? [
                      BoxShadow(
                        color: palette.shadow,
                        offset: Offset(shadowOffset, shadowOffset),
                        blurRadius: 0,
                      ),
                    ]
                  : null,
            ),
            child: button,
          ),
        );
      },
    );

    return expand ? SizedBox(width: double.infinity, child: framed) : framed;
  }
}
