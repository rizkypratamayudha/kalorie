import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/auth/auth_providers.dart';
import '../../../core/auth/auth_repository.dart';
import '../../../core/db/enums.dart';
import '../../../core/pwa/install_app_tile.dart';
import '../../../core/pwa/install_service.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/theme_mode_provider.dart';
import '../../../core/ui/app_card.dart';
import '../../../core/ui/neo_widgets.dart';
import '../../foods/food_format.dart';
import '../../legal/legal_links.dart';
import '../../onboarding/onboarding_providers.dart';
import '../delete_account/delete_account_tile.dart';
import '../export/export_data.dart';
import '../export/export_service.dart';
import 'edit_profile_page.dart';

class AccountPage extends ConsumerStatefulWidget {
  const AccountPage({super.key});

  @override
  ConsumerState<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends ConsumerState<AccountPage> {
  /// Format currently being exported, or `null` when idle.
  ExportFormat? _exporting;

  void _openEditProfile() {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      unawaited(router.push('/akun/profil'));
      return;
    }
    unawaited(
      Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => const EditProfilePage())),
    );
  }

  Future<void> _signOut() async {
    try {
      await ref.read(authRepositoryProvider).signOut();
    } on AuthFailure catch (failure) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(failure.message)));
    }
  }

  Future<void> _export(String userId, ExportFormat format) async {
    if (_exporting != null) return;

    setState(() => _exporting = format);
    final messenger = ScaffoldMessenger.maybeOf(context);

    ExportResult result;
    try {
      result = await ref
          .read(dataExporterProvider)
          .export(userId: userId, format: format);
    } catch (error) {
      debugPrint('Account: export failed: $error');
      result = const ExportResult.failure(LocalDataExporter.failureMessage);
    }

    if (!mounted) return;
    setState(() => _exporting = null);

    if (result.ok) {
      messenger?.showSnackBar(
        SnackBar(
          content: Text('Data diekspor: ${result.fileNames.join(', ')}'),
        ),
      );
    } else {
      messenger?.showSnackBar(
        SnackBar(
          content: Text(result.message ?? LocalDataExporter.failureMessage),
        ),
      );
    }
  }

  Widget _buildExportButton({
    required Key key,
    required String label,
    required IconData icon,
    required bool exporting,
    required VoidCallback? onPressed,
  }) {
    final palette = context.palette;

    return OutlinedButton.icon(
      key: key,
      onPressed: onPressed,
      icon: exporting
          ? SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: palette.primaryText,
              ),
            )
          : Icon(icon, size: 20),
      label: Text(exporting ? 'Menyiapkan…' : label),
    );
  }

  String _avatarInitial(String? email) {
    final trimmed = (email ?? '').trim();
    if (trimmed.isEmpty) return '?';
    return trimmed.substring(0, 1).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final sessionNotifier = ref.watch(sessionNotifierProvider);
    final palette = context.palette;

    return Scaffold(
      key: const Key('account-page'),
      backgroundColor: palette.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 820;
                return Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: isWide ? 1040 : 560,
                      ),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Akun',
                          style: AppTypography.h1Style(palette.textPrimary),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
            Expanded(
              child: ValueListenableBuilder<Session?>(
                valueListenable: sessionNotifier,
                builder: (context, session, _) {
                  if (session == null) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: NeoSurface(
                          padding: const EdgeInsets.all(AppSpacing.xl),
                          radius: AppRadius.lg,
                          child: Text(
                            'Belum masuk.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: 15,
                              height: 22 / 15,
                              fontWeight: FontWeight.w500,
                              color: palette.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    );
                  }

                  final userId = session.user.id;
                  final email = session.user.email;

                  final identityCard = NeoSurface(
                    borderColor: palette.borderStrong,
                    borderWidth: AppBorderWidth.regular,
                    shadowOffset: AppElevation.md,
                    radius: AppRadius.lg,
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Row(
                      children: [
                        NeoSurface(
                          backgroundColor: palette.primary,
                          borderColor: palette.borderStrong,
                          shadowOffset: 3,
                          radius: 14,
                          padding: EdgeInsets.zero,
                          child: SizedBox(
                            width: 52,
                            height: 52,
                            child: Center(
                              child: Text(
                                _avatarInitial(email),
                                style: TextStyle(
                                  fontFamily: AppTypography.displayFontFamily,
                                  fontSize: 22,
                                  height: 26 / 22,
                                  fontWeight: FontWeight.w700,
                                  color: palette.onPrimary,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Masuk sebagai',
                                style: AppTypography.sectionLabelStyle(
                                  palette.textSecondary,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                email ?? 'Tanpa email',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: AppTypography.displayFontFamily,
                                  fontSize: 20,
                                  height: 24 / 20,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.4,
                                  color: palette.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );

                  final profileSection = Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      NeoSectionHeader(
                        title: 'Profil',
                        uppercase: false,
                        markerColor: palette.primary,
                        textColor: palette.textSecondary,
                        markerSize: 8,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      const _ProfileTargetSummary(),
                      AppCard(
                        inkKey: const Key('edit-profile-button'),
                        onTap: _openEditProfile,
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        borderWidth: AppBorderWidth.regular,
                        shadowOffset: 3,
                        radius: AppRadius.lg,
                        child: Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                color: palette.primaryContainer,
                                border: Border.all(
                                  color: palette.border,
                                  width: AppBorderWidth.thin,
                                ),
                              ),
                              child: Icon(
                                Icons.tune_rounded,
                                size: 20,
                                color: palette.primaryText,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Ubah profil',
                                    style: TextStyle(
                                      fontFamily:
                                          AppTypography.displayFontFamily,
                                      fontSize: 16,
                                      height: 20 / 16,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.2,
                                      color: palette.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Atur ulang data dan target harianmu',
                                    style: TextStyle(
                                      fontFamily: AppTypography.fontFamily,
                                      fontSize: 13,
                                      height: 18 / 13,
                                      fontWeight: FontWeight.w500,
                                      color: palette.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 20,
                              color: palette.textPrimary,
                            ),
                          ],
                        ),
                      ),
                    ],
                  );

                  final dataSection = Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      NeoSectionHeader(
                        title: 'Data & privasi',
                        uppercase: false,
                        markerColor: palette.protein,
                        textColor: palette.textSecondary,
                        markerSize: 8,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      NeoSurface(
                        key: const Key('account-data-section'),
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        borderWidth: AppBorderWidth.regular,
                        shadowOffset: AppElevation.md,
                        radius: AppRadius.lg,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Ekspor data',
                              style: TextStyle(
                                fontFamily: AppTypography.displayFontFamily,
                                fontSize: 18,
                                height: 22 / 18,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.3,
                                color: palette.textPrimary,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              'Unduh salinan profil, catatan makanan, '
                              'berat badan, aktivitas, dan makanan '
                              'custom-mu. JSON berisi semuanya dalam satu '
                              'file; CSV berisi file entri, berat, '
                              'aktivitas, dan profil.',
                              style: TextStyle(
                                fontFamily: AppTypography.fontFamily,
                                fontSize: 13,
                                height: 18 / 13,
                                fontWeight: FontWeight.w500,
                                color: palette.textSecondary,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.md),
                            _buildExportButton(
                              key: const Key('export-json-button'),
                              label: 'Ekspor JSON',
                              icon: Icons.data_object,
                              exporting: _exporting == ExportFormat.json,
                              onPressed: _exporting == null
                                  ? () => unawaited(
                                      _export(userId, ExportFormat.json),
                                    )
                                  : null,
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            _buildExportButton(
                              key: const Key('export-csv-button'),
                              label: 'Ekspor CSV',
                              icon: Icons.table_chart_outlined,
                              exporting: _exporting == ExportFormat.csv,
                              onPressed: _exporting == null
                                  ? () => unawaited(
                                      _export(userId, ExportFormat.csv),
                                    )
                                  : null,
                            ),
                          ],
                        ),
                      ),
                    ],
                  );

                  final legalSection = Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      NeoSectionHeader(
                        title: 'Legal',
                        uppercase: false,
                        markerColor: palette.carb,
                        textColor: palette.textSecondary,
                        markerSize: 8,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      const LegalLinks(),
                    ],
                  );

                  final signOutButton = NeoPressable(
                    pressDepth: 2,
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(
                            color: palette.shadow,
                            offset: const Offset(3, 3),
                            blurRadius: 0,
                          ),
                        ],
                      ),
                      child: FilledButton(
                        onPressed: () => unawaited(_signOut()),
                        style: FilledButton.styleFrom(
                          backgroundColor: palette.textPrimary,
                          foregroundColor: palette.background,
                          side: BorderSide(
                            color: palette.borderStrong,
                            width: AppBorderWidth.regular,
                          ),
                          minimumSize: const Size(double.infinity, 52),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.logout, size: 20),
                            SizedBox(width: AppSpacing.sm),
                            Text('Keluar'),
                          ],
                        ),
                      ),
                    ),
                  );

                  return SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 64),
                    child: NeoAdaptiveTwoColumn(
                      maxDesktopWidth: 1040,
                      maxMobileWidth: 560,
                      leftFlex: 5,
                      rightFlex: 5,
                      left: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          identityCard,
                          const SizedBox(height: AppSpacing.xl),
                          profileSection,
                          const SizedBox(height: AppSpacing.xl),
                          const _ThemeSection(),
                        ],
                      ),
                      right: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const _InstallSection(),
                          dataSection,
                          const SizedBox(height: AppSpacing.xl),
                          legalSection,
                          const SizedBox(height: AppSpacing.xl),
                          signOutButton,
                          const SizedBox(height: AppSpacing.xl),
                          const DeleteAccountTile(),
                        ],
                      ),
                      mobileChildren: [
                        identityCard,
                        const SizedBox(height: AppSpacing.xl),
                        profileSection,
                        const SizedBox(height: AppSpacing.xl),
                        const _InstallSection(),
                        dataSection,
                        const SizedBox(height: AppSpacing.xl),
                        const _ThemeSection(),
                        const SizedBox(height: AppSpacing.xl),
                        legalSection,
                        const SizedBox(height: AppSpacing.xl),
                        signOutButton,
                        const SizedBox(height: AppSpacing.xl),
                        const DeleteAccountTile(),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Tema" section: compact icon + "Mode gelap" switch, persisted locally in
/// `meta`. A small "Ikuti tema sistem" reset appears only when the user has
/// overridden the system theme.
class _ThemeSection extends ConsumerWidget {
  const _ThemeSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final mode = ref.watch(themeModeProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NeoSectionHeader(
          title: 'Tema',
          uppercase: false,
          markerColor: palette.fat,
          textColor: palette.textSecondary,
          markerSize: 8,
        ),
        const SizedBox(height: AppSpacing.sm),
        NeoSurface(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.sm,
          ),
          borderWidth: AppBorderWidth.regular,
          shadowOffset: 3,
          radius: AppRadius.lg,
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  color: palette.primaryContainer,
                  border: Border.all(
                    color: palette.border,
                    width: AppBorderWidth.thin,
                  ),
                ),
                child: Icon(
                  isDark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
                  size: 20,
                  color: palette.primaryText,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Mode gelap',
                      style: TextStyle(
                        fontFamily: AppTypography.displayFontFamily,
                        fontSize: 16,
                        height: 20 / 16,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        color: palette.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      mode == ThemeMode.system
                          ? 'Mengikuti tema sistem'
                          : (isDark ? 'Aktif' : 'Nonaktif'),
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: 13,
                        height: 18 / 13,
                        fontWeight: FontWeight.w500,
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                key: const Key('theme-mode-switch'),
                value: isDark,
                onChanged: (value) => unawaited(
                  ref
                      .read(themeModeProvider.notifier)
                      .setMode(value ? ThemeMode.dark : ThemeMode.light),
                ),
              ),
            ],
          ),
        ),
        if (mode != ThemeMode.system) ...[
          const SizedBox(height: AppSpacing.xs),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const Key('theme-mode-system'),
              onPressed: () => unawaited(
                ref.read(themeModeProvider.notifier).setMode(ThemeMode.system),
              ),
              icon: const Icon(Icons.brightness_auto_outlined, size: 18),
              label: const Text('Ikuti tema sistem'),
            ),
          ),
        ],
      ],
    );
  }
}

/// "Aplikasi" section with the PWA install entry. The heading and tile are
/// hidden together when installing is not offered (standalone or unsupported
/// desktop browser) so no empty section is left behind.
class _InstallSection extends ConsumerWidget {
  const _InstallSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final service = ref.watch(installServiceProvider);
    return ListenableBuilder(
      listenable: service,
      builder: (context, _) {
        if (!service.showInstallOffer) return const SizedBox.shrink();
        return Column(
          key: const Key('account-app-section'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            NeoSectionHeader(
              title: 'Aplikasi',
              uppercase: false,
              markerColor: palette.primary,
              textColor: palette.textSecondary,
              markerSize: 8,
            ),
            const SizedBox(height: AppSpacing.sm),
            const InstallAppTile(),
            const SizedBox(height: AppSpacing.xl),
          ],
        );
      },
    );
  }
}

/// Compact summary of the signed-in user's daily calorie & macro targets,
/// shown inside the Profil section when a local profile exists.
class _ProfileTargetSummary extends ConsumerWidget {
  const _ProfileTargetSummary();

  static String _goalLabel(GoalType goal) => switch (goal) {
    GoalType.lose => 'Turun berat',
    GoalType.maintain => 'Jaga berat',
    GoalType.gain => 'Naik berat',
  };

  static String _activityLabel(ActivityLevel level) => switch (level) {
    ActivityLevel.sedentary => 'Sedentari',
    ActivityLevel.light => 'Aktivitas ringan',
    ActivityLevel.moderate => 'Aktivitas sedang',
    ActivityLevel.active => 'Aktif',
    ActivityLevel.very_active => 'Sangat aktif',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider).value;
    if (profile == null) return const SizedBox.shrink();

    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: NeoSurface(
        key: const Key('account-target-summary'),
        padding: const EdgeInsets.all(AppSpacing.lg),
        borderWidth: AppBorderWidth.regular,
        shadowOffset: AppElevation.md,
        radius: AppRadius.lg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'TARGET HARIAN',
                        style: AppTypography.sectionLabelStyle(
                          palette.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${formatKcal(profile.targetKcal)} / hari',
                        key: const Key('account-target-kcal'),
                        style: TextStyle(
                          fontFamily: AppTypography.displayFontFamily,
                          fontSize: 24,
                          height: 28 / 24,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.5,
                          color: palette.textPrimary,
                          fontFeatures: AppTypography.tabularFigures,
                        ),
                      ),
                    ],
                  ),
                ),
                NeoBadge(
                  label: _goalLabel(profile.goalType),
                  uppercase: false,
                  backgroundColor: palette.primary,
                  foregroundColor: palette.onPrimary,
                  borderColor: palette.borderStrong,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Expanded(
                  child: _MacroTargetChip(
                    label: 'Protein',
                    value: '${profile.proteinG} g',
                    dotColor: palette.protein,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: _MacroTargetChip(
                    label: 'Karbo',
                    value: '${profile.carbG} g',
                    dotColor: palette.carb,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: _MacroTargetChip(
                    label: 'Lemak',
                    value: '${profile.fatG} g',
                    dotColor: palette.fat,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              '${profile.heightCm} cm · ${_activityLabel(profile.activityLevel)}',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: 12,
                height: 16 / 12,
                fontWeight: FontWeight.w600,
                color: palette.textSecondary,
                fontFeatures: AppTypography.tabularFigures,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MacroTargetChip extends StatelessWidget {
  const _MacroTargetChip({
    required this.label,
    required this.value,
    required this.dotColor,
  });

  final String label;
  final String value;
  final Color dotColor;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(
          color: palette.border,
          width: AppBorderWidth.thin,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: dotColor,
                  border: Border.all(color: palette.border, width: 1),
                ),
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: 11,
                    height: 14 / 11,
                    fontWeight: FontWeight.w700,
                    color: palette.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontFamily: AppTypography.displayFontFamily,
              fontSize: 15,
              height: 19 / 15,
              fontWeight: FontWeight.w700,
              color: palette.textPrimary,
              fontFeatures: AppTypography.tabularFigures,
            ),
          ),
        ],
      ),
    );
  }
}
