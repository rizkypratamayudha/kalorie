import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/pwa/install_prompt_banner.dart';
import '../core/theme/app_tokens.dart';
import '../core/theme/app_typography.dart';
import '../core/ui/neo_widgets.dart';

/// Shell around the four tab branches.
///
/// Mobile/tablet portrait (`< 900px`): Neo-Brutalist Fuel bottom navigation
/// (Hari Ini · Riwayat · lime `+` (56px) · Berat · Akun).
/// Desktop / wide landscape (`>= 900px`): Neo-Brutalist Fuel left navigation
/// rail with the same destinations and lime `+` action.
/// Logging flows are pushed on the root navigator above this shell, so the
/// chrome is hidden there automatically.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.navigationShell});

  static const double desktopBreakpoint = 900;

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
    final isDesktop = MediaQuery.sizeOf(context).width >= desktopBreakpoint;

    final content = Column(
      children: [
        Expanded(child: navigationShell),
        // Hide on the Account tab so it never duplicates `InstallAppTile`.
        if (currentIndex != 3) const InstallPromptBanner(),
      ],
    );

    if (isDesktop) {
      return Scaffold(
        body: Row(
          children: [
            _DesktopRail(
              currentIndex: currentIndex,
              onSelect: _onDestinationSelected,
              onAdd: () => context.push('/catat/cari?chooser=1'),
            ),
            Expanded(child: content),
          ],
        ),
      );
    }

    return Scaffold(
      body: content,
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          color: palette.surface,
          border: Border(
            top: BorderSide(
              color: palette.borderStrong,
              width: AppBorderWidth.regular,
            ),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: SizedBox(
                height: 70,
                child: Row(
                  children: [
                    _NavLabel(
                      key: const Key('app-shell-nav-home'),
                      label: 'Hari Ini',
                      icon: Icons.today_outlined,
                      activeIcon: Icons.today_rounded,
                      active: currentIndex == 0,
                      onTap: () => _onDestinationSelected(0),
                    ),
                    _NavLabel(
                      key: const Key('app-shell-nav-history'),
                      label: 'Riwayat',
                      icon: Icons.bar_chart_outlined,
                      activeIcon: Icons.bar_chart_rounded,
                      active: currentIndex == 1,
                      onTap: () => _onDestinationSelected(1),
                    ),
                    _NavAddButton(
                      onTap: () => context.push('/catat/cari?chooser=1'),
                    ),
                    _NavLabel(
                      key: const Key('app-shell-nav-weight'),
                      label: 'Berat',
                      icon: Icons.monitor_weight_outlined,
                      activeIcon: Icons.monitor_weight_rounded,
                      active: currentIndex == 2,
                      onTap: () => _onDestinationSelected(2),
                    ),
                    _NavLabel(
                      key: const Key('app-shell-nav-account'),
                      label: 'Akun',
                      icon: Icons.person_outline_rounded,
                      activeIcon: Icons.person_rounded,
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

class _DesktopRail extends StatelessWidget {
  const _DesktopRail({
    required this.currentIndex,
    required this.onSelect,
    required this.onAdd,
  });

  final int currentIndex;
  final ValueChanged<int> onSelect;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return DecoratedBox(
      key: const Key('app-shell-rail'),
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border(
          right: BorderSide(
            color: palette.borderStrong,
            width: AppBorderWidth.regular,
          ),
        ),
      ),
      child: SafeArea(
        right: false,
        child: SizedBox(
          width: 232,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    NeoSurface(
                      backgroundColor: palette.primary,
                      borderColor: palette.borderStrong,
                      borderWidth: AppBorderWidth.regular,
                      shadowOffset: AppElevation.sm,
                      radius: 9,
                      padding: EdgeInsets.zero,
                      child: SizedBox(
                        width: 30,
                        height: 30,
                        child: Center(
                          child: Text(
                            'K',
                            style: TextStyle(
                              fontFamily: AppTypography.displayFontFamily,
                              fontSize: 16,
                              height: 1,
                              fontWeight: FontWeight.w700,
                              color: palette.onPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Kaloriku',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AppTypography.displayFontFamily,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.5,
                          color: palette.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                Row(
                  children: [
                    _CircularAddFab(onTap: onAdd),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Catat cepat',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: palette.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                _RailItem(
                  key: const Key('app-shell-nav-home'),
                  label: 'Hari Ini',
                  icon: Icons.today_outlined,
                  activeIcon: Icons.today_rounded,
                  active: currentIndex == 0,
                  onTap: () => onSelect(0),
                ),
                const SizedBox(height: 8),
                _RailItem(
                  key: const Key('app-shell-nav-history'),
                  label: 'Riwayat',
                  icon: Icons.bar_chart_outlined,
                  activeIcon: Icons.bar_chart_rounded,
                  active: currentIndex == 1,
                  onTap: () => onSelect(1),
                ),
                const SizedBox(height: 8),
                _RailItem(
                  key: const Key('app-shell-nav-weight'),
                  label: 'Berat',
                  icon: Icons.monitor_weight_outlined,
                  activeIcon: Icons.monitor_weight_rounded,
                  active: currentIndex == 2,
                  onTap: () => onSelect(2),
                ),
                const SizedBox(height: 8),
                _RailItem(
                  key: const Key('app-shell-nav-account'),
                  label: 'Akun',
                  icon: Icons.person_outline_rounded,
                  activeIcon: Icons.person_rounded,
                  active: currentIndex == 3,
                  onTap: () => onSelect(3),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RailItem extends StatelessWidget {
  const _RailItem({
    super.key,
    required this.label,
    required this.icon,
    required this.activeIcon,
    required this.active,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final IconData activeIcon;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final bg = active ? palette.primary : Colors.transparent;
    final fg = active ? palette.onPrimary : palette.textSecondary;
    final labelColor = active ? palette.onPrimary : palette.textPrimary;

    return Semantics(
      button: true,
      selected: active,
      child: NeoPressable(
        pressDepth: active ? 1 : 0,
        child: Container(
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(12),
            border: active
                ? Border.all(
                    color: palette.borderStrong,
                    width: AppBorderWidth.regular,
                  )
                : Border.all(color: Colors.transparent, width: AppBorderWidth.regular),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: palette.shadow,
                      offset: const Offset(3, 3),
                      blurRadius: 0,
                    ),
                  ]
                : null,
          ),
          clipBehavior: Clip.antiAlias,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 11,
                ),
                child: Row(
                  children: [
                    Icon(active ? activeIcon : icon, size: 20, color: fg),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: 14,
                          height: 18 / 14,
                          fontWeight: FontWeight.w700,
                          color: labelColor,
                        ),
                      ),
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

class _CircularAddFab extends StatelessWidget {
  const _CircularAddFab({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return NeoPressable(
      pressDepth: 2,
      builder: (context, pressed) {
        final shadow = pressed ? 1.0 : 3.0;
        final offset = pressed ? 2.0 : 0.0;
        return Transform.translate(
          offset: Offset(offset, offset),
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: palette.shadow,
                  offset: Offset(shadow, shadow),
                  blurRadius: 0,
                ),
              ],
            ),
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: palette.borderStrong,
                  width: AppBorderWidth.regular,
                ),
              ),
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
      },
    );
  }
}

class _NavLabel extends StatelessWidget {
  const _NavLabel({
    super.key,
    required this.label,
    required this.icon,
    required this.activeIcon,
    required this.active,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final IconData activeIcon;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final foreground = active ? palette.textPrimary : palette.textSecondary;
    final iconColor = active ? palette.onPrimary : palette.textSecondary;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return Expanded(
      child: Semantics(
        button: true,
        selected: active,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 70,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AnimatedContainer(
                  duration: reduceMotion ? Duration.zero : AppDuration.fast,
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: active ? palette.primary : Colors.transparent,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    border: active
                        ? Border.all(
                            color: palette.borderStrong,
                            width: AppBorderWidth.thin,
                          )
                        : null,
                  ),
                  child: Icon(
                    active ? activeIcon : icon,
                    size: 19,
                    color: iconColor,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: 11,
                    height: 14 / 11,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                    color: foreground,
                    letterSpacing: -0.05,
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
    return Expanded(
      child: Center(child: _CircularAddFab(onTap: onTap)),
    );
  }
}
