import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import '../theme/app_typography.dart';
import 'install_service.dart';

/// Opens the manual iOS "Add to Home Screen" share-sheet instructions modal.
Future<void> showIosInstallSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => const _IosInstallSheet(),
  );
}

/// Fuel-styled "install app" entry for the account screen.
///
/// * standalone → nothing;
/// * install prompt captured → lime "Pasang aplikasi" button;
/// * iOS browser → button opens manual share-sheet instructions;
/// * unsupported desktop browsers → nothing.
class InstallAppTile extends ConsumerWidget {
  const InstallAppTile({super.key});

  Future<void> _promptInstall(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final outcome = await ref.read(installServiceProvider).promptInstall();
    if (outcome == InstallPromptOutcome.accepted) {
      messenger?.showSnackBar(
        const SnackBar(content: Text('Kaloriku siap dipasang di layar utama.')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final service = ref.watch(installServiceProvider);
    return ListenableBuilder(
      listenable: service,
      builder: (context, _) {
        if (!service.showInstallOffer) return const SizedBox.shrink();
        final palette = context.palette;
        return Container(
          key: const Key('install-app-tile'),
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: palette.outline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: palette.primaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.add_to_home_screen_rounded,
                      size: 22,
                      color: palette.primaryText,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Pasang aplikasi',
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: 15,
                            height: 20 / 15,
                            fontWeight: FontWeight.w700,
                            color: palette.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Buka Kaloriku langsung dari layar utama dan tetap '
                          'jalan saat offline.',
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
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              FilledButton.icon(
                key: const Key('install-app-button'),
                onPressed: () {
                  if (service.canInstall) {
                    unawaited(_promptInstall(context, ref));
                  } else {
                    unawaited(showIosInstallSheet(context));
                  }
                },
                style: FilledButton.styleFrom(
                  minimumSize: const Size(double.infinity, 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                    vertical: 12,
                  ),
                ),
                icon: const Icon(Icons.download_rounded, size: 18),
                label: const Text('Pasang aplikasi'),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _IosInstallSheet extends StatelessWidget {
  const _IosInstallSheet();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final bottomInset = MediaQuery.of(context).viewPadding.bottom;
    return Container(
      key: const Key('ios-install-sheet'),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: palette.outline)),
      ),
      padding: EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.xl,
        AppSpacing.xl,
        AppSpacing.xl + bottomInset,
      ),
      child: SafeArea(
        top: false,
        bottom: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: palette.primary,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.add_to_home_screen_rounded,
                    size: 22,
                    color: palette.onPrimary,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    'Pasang di Layar Utama',
                    style: TextStyle(
                      fontFamily: AppTypography.displayFontFamily,
                      fontSize: 22,
                      height: 26 / 22,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.4,
                      color: palette.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Tambahkan Kaloriku ke layar utama lewat menu Bagikan.',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: 13,
                height: 18 / 13,
                fontWeight: FontWeight.w500,
                color: palette.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            const _IosStep(
              number: '1',
              icon: Icons.ios_share_rounded,
              text: 'Ketuk ikon Bagikan di Safari atau Chrome.',
            ),
            const SizedBox(height: AppSpacing.md),
            const _IosStep(
              number: '2',
              icon: Icons.add_box_outlined,
              text: 'Pilih Tambahkan ke Layar Utama.',
            ),
            const SizedBox(height: AppSpacing.md),
            const _IosStep(
              number: '3',
              icon: Icons.check_circle_outline_rounded,
              text: 'Ketuk Tambah. Ikon Kaloriku muncul di layar utama.',
            ),
            const SizedBox(height: AppSpacing.xl),
            FilledButton(
              key: const Key('ios-install-sheet-close'),
              onPressed: () => Navigator.of(context).pop(),
              style: FilledButton.styleFrom(
                minimumSize: const Size(double.infinity, 52),
              ),
              child: const Text('Mengerti'),
            ),
          ],
        ),
      ),
    );
  }
}

class _IosStep extends StatelessWidget {
  const _IosStep({
    required this.number,
    required this.icon,
    required this.text,
  });

  final String number;
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: palette.primaryContainer,
            shape: BoxShape.circle,
          ),
          child: Text(
            number,
            style: TextStyle(
              fontFamily: AppTypography.displayFontFamily,
              fontSize: 14,
              height: 18 / 14,
              fontWeight: FontWeight.w700,
              color: palette.primaryText,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(
              text,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: 14,
                height: 20 / 14,
                fontWeight: FontWeight.w600,
                color: palette.textPrimary,
              ),
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Icon(icon, size: 20, color: palette.textSecondary),
      ],
    );
  }
}
