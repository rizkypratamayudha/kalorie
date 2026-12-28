import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../db/db_providers.dart';
import '../theme/app_tokens.dart';
import '../theme/app_typography.dart';
import '../ui/neo_widgets.dart';
import 'install_app_tile.dart';
import 'install_service.dart';

/// Local-only `meta` key recording that the user dismissed the bottom install
/// banner. Survives sign-out and account switches while leaving
/// `Akun → Aplikasi → Pasang aplikasi` permanently accessible.
const String installBannerDismissedMetaKey = 'install_banner_dismissed';

/// Tracks whether the user dismissed the bottom PWA install banner.
///
/// Defaults to `false` without touching the database during `build()`, so
/// widget tests that mount `KaloriApp` or `InstallPromptBanner` directly never
/// require a database override. The persisted value is loaded once at startup
/// by `AppBootstrap` and written when the user taps the close button.
final installBannerDismissedProvider =
    NotifierProvider<InstallBannerDismissedController, bool>(
      InstallBannerDismissedController.new,
    );

class InstallBannerDismissedController extends Notifier<bool> {
  @override
  bool build() => false;

  /// Restores the saved dismissal state from the local `meta` table.
  Future<void> loadFromDb() async {
    try {
      final db = ref.read(appDatabaseProvider);
      state = await db.syncDao.getMeta(installBannerDismissedMetaKey) == '1';
    } catch (_) {
      // Keep the default when storage is unavailable.
    }
  }

  /// Hides the banner immediately and persists the choice across launches.
  Future<void> dismiss() async {
    state = true;
    try {
      final db = ref.read(appDatabaseProvider);
      await db.syncDao.setMeta(installBannerDismissedMetaKey, '1');
    } catch (_) {
      // The banner stays hidden for this session even if storage fails.
    }
  }
}

/// Compact Neo-Brutalist Fuel install banner docked inside `AppShell` above
/// the mobile bottom navigation bar (and bottom-center on desktop).
///
/// Hidden when:
/// * already running standalone,
/// * neither `beforeinstallprompt` nor iOS manual install applies, or
/// * the user previously tapped close.
class InstallPromptBanner extends ConsumerWidget {
  const InstallPromptBanner({super.key});

  Future<void> _onInstallPressed(BuildContext context, WidgetRef ref) async {
    final service = ref.read(installServiceProvider);
    if (!service.canInstall) {
      await showIosInstallSheet(context);
      return;
    }

    // Capture the messenger before awaiting because `promptInstall()` clears
    // the deferred prompt event synchronously, which may unmount this banner.
    final messenger = ScaffoldMessenger.maybeOf(context);
    final outcome = await service.promptInstall();
    if (outcome == InstallPromptOutcome.accepted) {
      messenger?.showSnackBar(
        const SnackBar(content: Text('Kaloriku siap dipasang di layar utama.')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dismissed = ref.watch(installBannerDismissedProvider);
    if (dismissed) return const SizedBox.shrink();

    final service = ref.watch(installServiceProvider);
    return ListenableBuilder(
      listenable: service,
      builder: (context, _) {
        if (!service.showInstallOffer) return const SizedBox.shrink();
        final palette = context.palette;

        return Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                6,
                AppSpacing.md,
                10,
              ),
              child: NeoSurface(
                key: const Key('install-prompt-banner'),
                backgroundColor: palette.surface,
                borderColor: palette.borderStrong,
                borderWidth: AppBorderWidth.regular,
                shadowOffset: AppElevation.sm,
                radius: 18,
                padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
                child: Row(
                  children: [
                    NeoSurface(
                      backgroundColor: palette.primary,
                      borderColor: palette.borderStrong,
                      borderWidth: AppBorderWidth.regular,
                      shadowOffset: AppElevation.none,
                      radius: 11,
                      width: 40,
                      height: 40,
                      padding: EdgeInsets.zero,
                      child: Center(
                        child: Text(
                          'K',
                          style: TextStyle(
                            fontFamily: AppTypography.displayFontFamily,
                            fontSize: 19,
                            height: 1,
                            fontWeight: FontWeight.w700,
                            color: palette.onPrimary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Pasang aplikasi?',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AppTypography.displayFontFamily,
                              fontSize: 14,
                              height: 18 / 14,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                              color: palette.textPrimary,
                            ),
                          ),
                          Text(
                            'Aplikasi Kaloriku',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: 12,
                              height: 16 / 12,
                              fontWeight: FontWeight.w500,
                              color: palette.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    FilledButton(
                      key: const Key('install-prompt-banner-button'),
                      onPressed: () => unawaited(_onInstallPressed(context, ref)),
                      style: FilledButton.styleFrom(
                        backgroundColor: palette.primary,
                        foregroundColor: palette.onPrimary,
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(
                            color: palette.borderStrong,
                            width: AppBorderWidth.thin,
                          ),
                        ),
                        textStyle: TextStyle(
                          fontFamily: AppTypography.displayFontFamily,
                          fontSize: 13,
                          height: 16 / 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      child: const Text('Pasang'),
                    ),
                    IconButton(
                      key: const Key('install-prompt-banner-dismiss'),
                      onPressed: () => unawaited(
                        ref
                            .read(installBannerDismissedProvider.notifier)
                            .dismiss(),
                      ),
                      tooltip: 'Tutup',
                      icon: Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: palette.textSecondary,
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 36,
                        minHeight: 36,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
