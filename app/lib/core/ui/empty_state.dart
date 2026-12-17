import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import 'neo_widgets.dart';

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: NeoSurface(
          padding: const EdgeInsets.all(AppSpacing.xl),
          radius: AppRadius.lg,
          shadowOffset: AppElevation.md,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NeoSurface(
                backgroundColor: palette.primary,
                borderColor: palette.borderStrong,
                shadowOffset: 3,
                radius: AppRadius.md,
                padding: const EdgeInsets.all(12),
                child: Icon(icon, size: 26, color: palette.onPrimary),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                title,
                style: textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                message,
                style: textTheme.bodyMedium?.copyWith(
                  color: palette.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
              if (action != null) ...[
                const SizedBox(height: AppSpacing.lg),
                action!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
