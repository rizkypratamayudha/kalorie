import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../core/theme/app_typography.dart';
import 'legal_content.dart';

/// Scrollable Fuel-styled page that renders one [LegalDocument].
class LegalPage extends StatelessWidget {
  const LegalPage({super.key, required this.document});

  final LegalDocument document;

  void _handleBack(BuildContext context) {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      if (router.canPop()) {
        router.pop();
      } else {
        router.go('/');
      }
      return;
    }
    final navigator = Navigator.maybeOf(context);
    if (navigator != null && navigator.canPop()) {
      navigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final bodyStyle = TextStyle(
      fontFamily: AppTypography.fontFamily,
      fontSize: 15,
      height: 24 / 15,
      fontWeight: FontWeight.w500,
      color: palette.textSecondary,
    );
    final headingStyle = TextStyle(
      fontFamily: AppTypography.displayFontFamily,
      fontSize: 20,
      height: 24 / 20,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.3,
      color: palette.textPrimary,
    );

    return Scaffold(
      key: Key(document.pageKeyName),
      backgroundColor: palette.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 64),
              children: <Widget>[
                Row(
                  children: <Widget>[
                    IconButton(
                      key: const Key('legal-back'),
                      onPressed: () => _handleBack(context),
                      icon: const Icon(Icons.arrow_back_rounded),
                      tooltip: 'Kembali',
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      'LEGAL',
                      style: AppTypography.sectionLabelStyle(
                        palette.textSecondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  document.title,
                  style: AppTypography.h1Style(palette.textPrimary),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  document.updatedLabel,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: 12,
                    height: 16 / 12,
                    fontWeight: FontWeight.w600,
                    color: palette.textSecondary,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Container(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  decoration: BoxDecoration(
                    color: palette.surface,
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    border: Border.all(color: palette.outline),
                  ),
                  child: Text(
                    document.intro,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: 14,
                      height: 22 / 14,
                      fontWeight: FontWeight.w500,
                      color: palette.textSecondary,
                    ),
                  ),
                ),
                for (final section in document.sections) ...<Widget>[
                  const SizedBox(height: AppSpacing.xl),
                  Text(section.heading, style: headingStyle),
                  const SizedBox(height: AppSpacing.sm),
                  for (final paragraph in section.paragraphs) ...<Widget>[
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: Text(paragraph, style: bodyStyle),
                    ),
                  ],
                  for (final bullet in section.bullets)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Padding(
                            padding: const EdgeInsets.only(top: 9),
                            child: Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: palette.primaryText,
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(child: Text(bullet, style: bodyStyle)),
                        ],
                      ),
                    ),
                ],
                const SizedBox(height: AppSpacing.xl),
                Text(
                  'Dokumen ini tersedia di dalam aplikasi Kaloriku. Untuk '
                  'pertanyaan, hubungi $kLegalContactEmail.',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: 12,
                    height: 18 / 12,
                    fontWeight: FontWeight.w500,
                    color: palette.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
