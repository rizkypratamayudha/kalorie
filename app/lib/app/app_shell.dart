import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme/app_tokens.dart';
import '../core/theme/app_typography.dart';
import '../core/ui/motion.dart';

/// Shell around the four tab branches.
///
/// Fuel bottom navigation: Hari Ini · Riwayat · lime `+` (56px) · Berat · Akun.
/// Top hairline, surface background, text-only labels with a 4px lime dot
/// under the active tab. Logging flows are pushed on the root navigator above
/// this shell, so the bar is hidden there automatically.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  void _onDestinationSelected(int index) {
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final currentIndex = navigationShell.currentIndex;

    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          color: palette.surface,
          border: Border(top: BorderSide(color: palette.outline)),
        ),
        child: SafeArea(
          top: false,
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: SizedBox(
                height: 68,
                child: Row(
                  children: [
                    _NavLabel(
                      key: const Key('app-shell-nav-home'),
                      label: 'Hari Ini',
                      active: currentIndex == 0,
                      onTap: () => _onDestinationSelected(0),
                    ),
                    _NavLabel(
                      key: const Key('app-shell-nav-history'),
                      label: 'Riwayat',
                      active: currentIndex == 1,
                      onTap: () => _onDestinationSelected(1),
                    ),
                    _NavAddButton(
                      onTap: () => context.push('/catat/cari?chooser=1'),
                    ),
                    _NavLabel(
                      key: const Key('app-shell-nav-weight'),
                      label: 'Berat',
                      active: currentIndex == 2,
                      onTap: () => _onDestinationSelected(2),
                    ),
                    _NavLabel(
                      key: const Key('app-shell-nav-account'),
                      label: 'Akun',
                      active: currentIndex == 3,
                      onTap: () => _onDestinationSelected(3),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavLabel extends StatelessWidget {
  const _NavLabel({
    super.key,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Expanded(
      child: Semantics(
        button: true,
        selected: active,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 68,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: 12,
                    height: 16 / 12,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                    color: active ? palette.textPrimary : palette.textSecondary,
                    letterSpacing: -0.05,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  width: 4,
                  height: 4,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: active ? palette.primary : Colors.transparent,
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

class _NavAddButton extends StatelessWidget {
  const _NavAddButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Expanded(
      child: Center(
        child: PressableScale(
          child: Semantics(
            button: true,
            label: 'Catat makanan',
            child: Material(
              key: const Key('app-shell-catat-fab'),
              color: palette.primary,
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onTap,
                customBorder: const CircleBorder(),
                overlayColor: WidgetStatePropertyAll(
                  palette.onPrimary.withValues(alpha: 0.12),
                ),
                child: SizedBox(
                  width: 56,
                  height: 56,
                  child: Icon(
                    Icons.add_rounded,
                    size: 28,
                    color: palette.onPrimary,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
