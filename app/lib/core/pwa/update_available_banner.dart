import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import '../theme/app_typography.dart';
import 'app_update_service.dart';

/// Small reusable banner shown when a newer app shell is waiting.
///
/// Hidden while [AppUpdateService.updateAvailable] is false (and always on
/// non-web platforms). Tapping "Muat ulang" posts SKIP_WAITING and reloads.
class UpdateAvailableBanner extends ConsumerWidget {
  const UpdateAvailableBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final service = ref.watch(appUpdateServiceProvider);
    return ListenableBuilder(
      listenable: service,
      builder: (context, _) {
        if (!service.updateAvailable) return const SizedBox.shrink();
        final palette = context.palette;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Material(
            key: const Key('update-available-banner'),
            color: palette.textPrimary,
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 4, 6),
              child: Row(
                children: [
                  Icon(
                    Icons.system_update_alt_rounded,
                    size: 18,
                    color: palette.background,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      'Versi baru Kaloriku tersedia.',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: 12,
                        height: 16 / 12,
                        fontWeight: FontWeight.w600,
                        color: palette.background,
                      ),
                    ),
                  ),
                  TextButton(
                    key: const Key('update-reload-button'),
                    onPressed: () => unawaited(service.applyUpdate()),
                    style: TextButton.styleFrom(
                      foregroundColor: palette.primary,
                      minimumSize: const Size(48, 36),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      textStyle: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: 12,
                        height: 16 / 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    child: const Text('Muat ulang'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
