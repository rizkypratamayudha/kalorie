import 'package:material_ui/material_ui.dart';

import 'fuel_tokens.dart';

/// Shows the shared prototype feedback toast. Every non-wired action in the
/// lab calls this so the screen stays honest about being a prototype.
void showFuelPrototypeSnack(BuildContext context) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      const SnackBar(
        content: Text('Prototype', textAlign: TextAlign.center),
        duration: Duration(milliseconds: 1200),
      ),
    );
}

/// 1px divider in the palette line color.
class FuelHairline extends StatelessWidget {
  const FuelHairline({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(height: 1, color: context.fuel.line);
  }
}

/// 12px uppercase section label with 1.0 tracking, muted.
class FuelSectionLabel extends StatelessWidget {
  const FuelSectionLabel(this.text, {super.key, this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: FuelType.sectionLabel(color ?? context.fuel.muted),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

/// Calorie fuel gauge: 10px rounded track, lime fill, small tick marks and a
/// caption row. The fill animates once on load unless reduced motion is on.
class FuelGauge extends StatelessWidget {
  const FuelGauge({
    super.key,
    required this.fraction,
    required this.leftCaption,
    required this.rightCaption,
  });

  final double fraction;
  final String leftCaption;
  final String rightCaption;

  @override
  Widget build(BuildContext context) {
    final p = context.fuel;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final target = fraction.clamp(0.0, 1.0);

    return Semantics(
      container: true,
      label: 'Grafik kalori harian: $leftCaption, $rightCaption',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween<double>(
                begin: reduceMotion ? target : 0,
                end: target,
              ),
              duration: reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 800),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      height: 10,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: p.line,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor: value,
                          heightFactor: 1,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: p.lime,
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (var i = 0; i <= 10; i++)
                          Container(
                            width: 1.5,
                            height: i % 5 == 0 ? 7 : 4,
                            color: p.line,
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    leftCaption,
                    style: FuelType.micro(p.muted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 12),
                Text(rightCaption, style: FuelType.micro(p.muted), maxLines: 1),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Outlined / filled pill used for categories, units and meal times.
///
/// 48px tall so every pill is a comfortable touch target. Selected state uses
/// the palette's active pill pair (ink + lime in light, lime + dark in dark).
class FuelChoiceChip extends StatelessWidget {
  const FuelChoiceChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.horizontalPadding = 14,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    final p = context.fuel;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? p.activePillBg : Colors.transparent,
        shape: StadiumBorder(
          side: selected
              ? BorderSide.none
              : BorderSide(color: p.line, width: 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          overlayColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.pressed)) {
              return (selected ? p.activePillFg : p.ink).withValues(
                alpha: 0.12,
              );
            }
            return null;
          }),
          child: SizedBox(
            height: 48,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
              // widthFactor: 1 keeps the pill as wide as its label inside a
              // Wrap (Container.alignment would stretch it to full width).
              child: Center(
                widthFactor: 1,
                child: Text(
                  label,
                  style: FuelType.pill(selected ? p.activePillFg : p.ink),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Circular 48px icon button (back, close) with a tooltip and ink ripple.
class FuelIconButton extends StatelessWidget {
  const FuelIconButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    required this.onTap,
    this.color,
    this.iconSize = 24,
  });

  final IconData icon;
  final String semanticLabel;
  final VoidCallback? onTap;
  final Color? color;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final p = context.fuel;
    return Tooltip(
      message: semanticLabel,
      child: Semantics(
        button: true,
        label: semanticLabel,
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            customBorder: const CircleBorder(),
            child: SizedBox(
              width: 48,
              height: 48,
              child: Icon(icon, size: iconSize, color: color ?? p.ink),
            ),
          ),
        ),
      ),
    );
  }
}

/// Custom bottom navigation (not Material `NavigationBar`):
/// Hari Ini · Riwayat · lime `+` (56px) · Berat · Akun.
///
/// Top hairline, labels only, and a 4px lime dot under the active item.
/// The centre `+` is wired by the lab shell; inactive tabs are visual-only.
class FuelBottomNav extends StatelessWidget {
  const FuelBottomNav({
    super.key,
    required this.onAdd,
    required this.onInactiveTap,
  });

  final VoidCallback onAdd;
  final VoidCallback onInactiveTap;

  @override
  Widget build(BuildContext context) {
    final p = context.fuel;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.bg,
        border: Border(top: BorderSide(color: p.line)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 64,
          child: Row(
            children: [
              const _NavLabel(
                key: Key('fuel-nav-home'),
                label: 'Hari Ini',
                active: true,
              ),
              _NavLabel(
                key: const Key('fuel-nav-history'),
                label: 'Riwayat',
                active: false,
                onTap: onInactiveTap,
              ),
              _NavAddButton(key: const Key('fuel-nav-add'), onTap: onAdd),
              _NavLabel(
                key: const Key('fuel-nav-weight'),
                label: 'Berat',
                active: false,
                onTap: onInactiveTap,
              ),
              _NavLabel(
                key: const Key('fuel-nav-account'),
                label: 'Akun',
                active: false,
                onTap: onInactiveTap,
              ),
            ],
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
    this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.fuel;
    return Expanded(
      child: Semantics(
        button: true,
        selected: active,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 64,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: FuelType.body,
                    fontSize: 12,
                    height: 16 / 12,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                    color: active ? p.ink : p.muted,
                    letterSpacing: -0.05,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  width: 4,
                  height: 4,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: active ? p.lime : Colors.transparent,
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
  const _NavAddButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.fuel;
    return Expanded(
      child: Center(
        child: Semantics(
          button: true,
          label: 'Catat makanan',
          child: Material(
            color: p.lime,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              customBorder: const CircleBorder(),
              overlayColor: WidgetStatePropertyAll(
                p.onLime.withValues(alpha: 0.12),
              ),
              child: SizedBox(
                width: 56,
                height: 56,
                child: Icon(Icons.add_rounded, size: 28, color: p.onLime),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
