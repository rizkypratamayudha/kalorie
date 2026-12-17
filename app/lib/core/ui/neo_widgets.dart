import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import '../theme/app_typography.dart';

/// Neo-Brutalist surface container: warm/solid fill, crisp ink border, and
/// zero-blur hard offset shadow.
class NeoSurface extends StatelessWidget {
  const NeoSurface({
    super.key,
    required this.child,
    this.backgroundColor,
    this.borderColor,
    this.borderWidth = AppBorderWidth.regular,
    this.shadowOffset = AppElevation.md,
    this.shadowColor,
    this.radius = AppRadius.md,
    this.padding,
    this.margin,
    this.width,
    this.height,
    this.clipBehavior = Clip.none,
  });

  final Widget child;
  final Color? backgroundColor;
  final Color? borderColor;
  final double borderWidth;
  final double shadowOffset;
  final Color? shadowColor;
  final double radius;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double? width;
  final double? height;
  final Clip clipBehavior;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final bg = backgroundColor ?? palette.surface;
    final border = borderColor ?? palette.border;
    final shadow = shadowColor ?? palette.shadow;

    return Container(
      width: width,
      height: height,
      margin: margin,
      padding: padding,
      clipBehavior: clipBehavior,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(radius),
        border: borderWidth > 0
            ? Border.all(color: border, width: borderWidth)
            : null,
        boxShadow: shadowOffset > 0
            ? [
                BoxShadow(
                  color: shadow,
                  offset: Offset(shadowOffset, shadowOffset),
                  blurRadius: 0,
                ),
              ]
            : null,
      ),
      child: child,
    );
  }
}

/// Tactile Neo-Brutalist press wrapper: translates down-right by [pressDepth]
/// while shrinking any hard shadow inside [builder] (or translating [child]).
///
/// Uses a translucent [Listener] so inner [InkWell] / button controls retain
/// tap ownership. Automatically bypassed when disabled or under reduced motion.
class NeoPressable extends StatefulWidget {
  const NeoPressable({
    super.key,
    this.child,
    this.builder,
    this.enabled = true,
    this.pressDepth = 2.0,
  }) : assert(child != null || builder != null);

  final Widget? child;
  final Widget Function(BuildContext context, bool pressed)? builder;
  final bool enabled;
  final double pressDepth;

  @override
  State<NeoPressable> createState() => _NeoPressableState();
}

class _NeoPressableState extends State<NeoPressable> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final active = _pressed && widget.enabled && !reduceMotion;

    final Widget content;
    if (widget.builder != null) {
      content = widget.builder!(context, active);
    } else {
      final target = active ? widget.pressDepth : 0.0;
      content = TweenAnimationBuilder<double>(
        tween: Tween<double>(end: target),
        duration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 80),
        curve: Curves.easeOut,
        builder: (context, delta, child) =>
            Transform.translate(offset: Offset(delta, delta), child: child),
        child: widget.child,
      );
    }

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: widget.enabled ? (_) => _setPressed(true) : null,
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: content,
    );
  }
}

/// Crisp bordered uppercase pill/tag with optional leading dot or icon.
class NeoBadge extends StatelessWidget {
  const NeoBadge({
    super.key,
    required this.label,
    this.backgroundColor,
    this.foregroundColor,
    this.borderColor,
    this.dotColor,
    this.icon,
    this.shadowOffset = AppElevation.none,
    this.shadowColor,
    this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    this.uppercase = true,
  });

  final String label;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final Color? borderColor;
  final Color? dotColor;
  final IconData? icon;
  final double shadowOffset;
  final Color? shadowColor;
  final EdgeInsetsGeometry padding;
  final bool uppercase;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final bg = backgroundColor ?? palette.primaryContainer;
    final fg = foregroundColor ?? palette.textPrimary;
    final border = borderColor ?? palette.borderStrong;
    final shadow = shadowColor ?? palette.shadow;

    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: border, width: AppBorderWidth.thin),
        boxShadow: shadowOffset > 0
            ? [
                BoxShadow(
                  color: shadow,
                  offset: Offset(shadowOffset, shadowOffset),
                  blurRadius: 0,
                ),
              ]
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dotColor != null) ...[
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: dotColor,
                border: Border.all(color: border, width: 1),
              ),
            ),
            const SizedBox(width: 6),
          ] else if (icon != null) ...[
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              uppercase ? label.toUpperCase() : label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: 11,
                height: 14 / 11,
                fontWeight: FontWeight.w700,
                letterSpacing: uppercase ? 0.6 : 0.1,
                color: fg,
                fontFeatures: AppTypography.tabularFigures,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Section label preceded by a bordered Neo-Brutalist square marker.
class NeoSectionHeader extends StatelessWidget {
  const NeoSectionHeader({
    super.key,
    required this.title,
    this.markerColor,
    this.textColor,
    this.trailing,
    this.markerSize = 10,
    this.uppercase = true,
  });

  final String title;
  final Color? markerColor;
  final Color? textColor;
  final Widget? trailing;
  final double markerSize;
  final bool uppercase;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Row(
      children: [
        Container(
          width: markerSize,
          height: markerSize,
          decoration: BoxDecoration(
            color: markerColor ?? palette.primary,
            borderRadius: BorderRadius.circular(3),
            border: Border.all(
              color: palette.borderStrong,
              width: AppBorderWidth.thin,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            uppercase ? title.toUpperCase() : title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.sectionLabelStyle(
              textColor ?? palette.textPrimary,
            ),
          ),
        ),
        ?trailing,
      ],
    );
  }
}

/// Responsive layout switching cleanly between a compact single-column mobile
/// stream and a balanced 2-column Bento layout on tablet/desktop.
class NeoAdaptiveTwoColumn extends StatelessWidget {
  const NeoAdaptiveTwoColumn({
    super.key,
    required this.left,
    required this.right,
    required this.mobileChildren,
    this.header,
    this.breakpoint = 820,
    this.maxDesktopWidth = 1120,
    this.maxMobileWidth = 560,
    this.leftFlex = 5,
    this.rightFlex = 6,
    this.columnGap = 24,
    this.headerGap = 16,
  });

  final Widget? header;
  final Widget left;
  final Widget right;
  final List<Widget> mobileChildren;
  final double breakpoint;
  final double maxDesktopWidth;
  final double maxMobileWidth;
  final int leftFlex;
  final int rightFlex;
  final double columnGap;
  final double headerGap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= breakpoint;
        if (isWide) {
          return Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxDesktopWidth),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (header != null) ...[
                    header!,
                    SizedBox(height: headerGap),
                  ],
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: leftFlex, child: left),
                      SizedBox(width: columnGap),
                      Expanded(flex: rightFlex, child: right),
                    ],
                  ),
                ],
              ),
            ),
          );
        }

        return Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxMobileWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (header != null) ...[
                  header!,
                  SizedBox(height: headerGap),
                ],
                ...mobileChildren,
              ],
            ),
          ),
        );
      },
    );
  }
}
