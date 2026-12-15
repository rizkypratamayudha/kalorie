import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../core/theme/app_typography.dart';

class _LegalLinkEntry {
  const _LegalLinkEntry({
    required this.id,
    required this.route,
    required this.title,
    required this.subtitle,
    required this.icon,
  });

  final String id;
  final String route;
  final String title;
  final String subtitle;
  final IconData icon;
}

const List<_LegalLinkEntry> _entries = <_LegalLinkEntry>[
  _LegalLinkEntry(
    id: 'privacy',
    route: '/legal/privacy',
    title: 'Kebijakan Privasi',
    subtitle: 'Data yang dikumpulkan, prosesor, dan hakmu',
    icon: Icons.privacy_tip_outlined,
  ),
  _LegalLinkEntry(
    id: 'terms',
    route: '/legal/terms',
    title: 'Ketentuan Layanan',
    subtitle: 'Aturan penggunaan aplikasi Kaloriku',
    icon: Icons.description_outlined,
  ),
  _LegalLinkEntry(
    id: 'disclaimer',
    route: '/legal/disclaimer',
    title: 'Disclaimer',
    subtitle: 'Bukan nasihat medis dan batas akurasi',
    icon: Icons.health_and_safety_outlined,
  ),
  _LegalLinkEntry(
    id: 'licenses',
    route: '/legal/licenses',
    title: 'Lisensi & Atribusi',
    subtitle: 'TKPI, Open Food Facts, font, dan Flutter',
    icon: Icons.workspace_premium_outlined,
  ),
];

/// Fuel-styled list of the four legal documents.
///
/// Tapping a row pushes the matching `/legal/...` route. Reusable from the
/// account screen and the design component gallery.
class LegalLinks extends StatelessWidget {
  const LegalLinks({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Container(
      key: const Key('legal-links'),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.outline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (var i = 0; i < _entries.length; i++) ...<Widget>[
            if (i > 0) Divider(height: 1, color: palette.outline),
            _LegalLinkRow(entry: _entries[i]),
          ],
        ],
      ),
    );
  }
}

class _LegalLinkRow extends StatelessWidget {
  const _LegalLinkRow({required this.entry});

  final _LegalLinkEntry entry;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: Key('legal-link-${entry.id}'),
        onTap: () => context.push(entry.route),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: palette.background,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: palette.outline),
                ),
                child: Icon(entry.icon, size: 20, color: palette.primaryText),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      entry.title,
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: 14,
                        height: 20 / 14,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      entry.subtitle,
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
              Icon(
                Icons.chevron_right_rounded,
                size: 22,
                color: palette.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
