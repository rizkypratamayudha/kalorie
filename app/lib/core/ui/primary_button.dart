import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import 'motion.dart';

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
    final pressable = PressableScale(enabled: onPressed != null, child: button);

    return expand
        ? SizedBox(width: double.infinity, child: pressable)
        : pressable;
  }
}
