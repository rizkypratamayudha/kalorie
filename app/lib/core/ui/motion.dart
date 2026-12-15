import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import '../theme/app_typography.dart';

/// Shared Fuel motion primitives.
///
/// Every animation here checks [MediaQuery.disableAnimationsOf] and degrades
/// to the final/static state when the platform asks for reduced motion.
/// Repeating animations ([Shimmer]) are only ever mounted in transient states
/// (loading skeletons, scanning/analyzing overlays) so `pumpAndSettle` in
/// widget tests never waits on an always-on ticker.

/// Tap-down scale feedback for buttons, list rows and the quick-add control.
///
/// Uses a [Listener] so the wrapped button/InkWell keeps owning the gesture;
/// the scale resets on pointer up/cancel and is a no-op under reduced motion.
class PressableScale extends StatefulWidget {
  const PressableScale({
    super.key,
    required this.child,
    this.enabled = true,
    this.pressedScale = 0.97,
  });

  final Widget child;
  final bool enabled;
  final double pressedScale;

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final pressed = _pressed && widget.enabled && !reduceMotion;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: widget.enabled ? (_) => _setPressed(true) : null,
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: pressed ? widget.pressedScale : 1.0,
        duration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 130),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// Animated numeric text: tweens from the previous value to [value] over
/// ~350 ms with tabular figures. Renders the final text immediately (no
/// animation) when reduced motion is requested.
class AnimatedCountText extends StatelessWidget {
  const AnimatedCountText({
    super.key,
    required this.value,
    this.format,
    this.textKey,
    this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
    this.duration = const Duration(milliseconds: 350),
    this.curve = Curves.easeOutCubic,
  });

  final double value;

  /// Formats the (possibly intermediate) numeric value. Defaults to rounding.
  final String Function(double value)? format;

  /// Key applied to the inner [Text] so existing `find.byKey` + `widget<Text>`
  /// assertions keep working.
  final Key? textKey;

  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;
  final Duration duration;
  final Curve curve;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final formatter = format ?? (double v) => v.round().toString();
    final target = value.isFinite ? value : 0.0;
    final effectiveStyle = (style ?? const TextStyle()).copyWith(
      fontFeatures: AppTypography.tabularFigures,
    );

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: reduceMotion ? target : 0, end: target),
      duration: reduceMotion ? Duration.zero : duration,
      curve: curve,
      builder: (context, animated, _) => Text(
        formatter(animated),
        key: textKey,
        style: effectiveStyle,
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: overflow,
      ),
    );
  }
}

/// Fade + 12 px upward slide entrance for sections, list rows and cards.
///
/// [delay] staggers items in lists (the whole stagger is part of the finite
/// controller duration, so no orphaned timers remain).
class FadeSlideIn extends StatefulWidget {
  const FadeSlideIn({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.duration = const Duration(milliseconds: 250),
    this.offset = 12,
  });

  final Widget child;
  final Duration delay;
  final Duration duration;
  final double offset;

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn>
    with SingleTickerProviderStateMixin {
  late final Duration _total = widget.duration + widget.delay;
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _total,
  );
  late final CurvedAnimation _curve;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    final totalMs = _total.inMilliseconds;
    final delayMs = widget.delay.inMilliseconds;
    final start = totalMs <= 0 ? 0.0 : (delayMs / totalMs).clamp(0.0, 1.0);
    _curve = CurvedAnimation(
      parent: _controller,
      curve: Interval(start, 1.0, curve: Curves.easeOutCubic),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return AnimatedBuilder(
      animation: _curve,
      child: widget.child,
      builder: (context, child) {
        final t = _curve.value;
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, (1 - t) * widget.offset),
            child: child,
          ),
        );
      },
    );
  }
}

/// Sweeping highlight mask for loading skeletons and scan-progress bars.
///
/// Loops only while mounted; mount it only in transient loading states and
/// unmount it when loading finishes. Reduced motion renders [child] static.
class Shimmer extends StatefulWidget {
  const Shimmer({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 1200),
  });

  final Widget child;
  final Duration duration;

  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!MediaQuery.disableAnimationsOf(context)) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final slide = _controller.value * 2 - 1; // -1 .. 1
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) {
            return LinearGradient(
              colors: [
                Colors.white.withValues(alpha: 0),
                Colors.white.withValues(alpha: 0.55),
                Colors.white.withValues(alpha: 0),
              ],
              stops: const [0.35, 0.5, 0.65],
              begin: Alignment(-1 + slide, 0),
              end: Alignment(1 + slide, 0),
            ).createShader(bounds);
          },
          child: child,
        );
      },
    );
  }
}

/// Short 1 → [scale] → 1 pop whenever [trigger] changes. Finite controller,
/// no-op on first build and under reduced motion.
class BounceOnChange extends StatefulWidget {
  const BounceOnChange({
    super.key,
    required this.trigger,
    required this.child,
    this.scale = 1.25,
    this.duration = const Duration(milliseconds: 240),
  });

  final Object? trigger;
  final Widget child;
  final double scale;
  final Duration duration;

  @override
  State<BounceOnChange> createState() => _BounceOnChangeState();
}

class _BounceOnChangeState extends State<BounceOnChange>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  late final Animation<double> _scale = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween<double>(
        begin: 1,
        end: widget.scale,
      ).chain(CurveTween(curve: Curves.easeOut)),
      weight: 40,
    ),
    TweenSequenceItem(
      tween: Tween<double>(
        begin: widget.scale,
        end: 1,
      ).chain(CurveTween(curve: Curves.easeInOut)),
      weight: 60,
    ),
  ]).animate(_controller);

  @override
  void didUpdateWidget(covariant BounceOnChange oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.trigger != widget.trigger &&
        !MediaQuery.disableAnimationsOf(context)) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return ScaleTransition(scale: _scale, child: widget.child);
  }
}

/// Star toggle with the Fuel accent fill, outline↔filled icon switch and a
/// 1 → 1.25 → 1 pop on toggle.
///
/// [buttonKey] is applied to the inner [IconButton] so existing keys and
/// `find.descendant(of: key, matching: icon)` assertions keep matching.
class FavoriteStarButton extends StatelessWidget {
  const FavoriteStarButton({
    super.key,
    required this.buttonKey,
    required this.isFavorite,
    required this.onPressed,
  });

  final Key? buttonKey;
  final bool isFavorite;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return PressableScale(
      child: BounceOnChange(
        trigger: isFavorite,
        scale: 1.25,
        child: IconButton(
          key: buttonKey,
          tooltip: isFavorite ? 'Hapus dari favorit' : 'Tambah ke favorit',
          onPressed: onPressed,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
          visualDensity: VisualDensity.compact,
          icon: Icon(
            isFavorite ? Icons.star_rounded : Icons.star_border_rounded,
            color: isFavorite ? palette.accent : palette.textSecondary,
          ),
        ),
      ),
    );
  }
}

/// Rotating scan-band progress used by transient loading states. Unlike
/// [Shimmer] this is a tiny moving bar; it only animates while mounted.
class ScanSweepBar extends StatefulWidget {
  const ScanSweepBar({
    super.key,
    required this.color,
    this.width = 56,
    this.height = 8,
  });

  final Color color;
  final double width;
  final double height;

  @override
  State<ScanSweepBar> createState() => _ScanSweepBarState();
}

class _ScanSweepBarState extends State<ScanSweepBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!MediaQuery.disableAnimationsOf(context)) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: SizedBox(
        width: widget.width,
        height: widget.height,
        child: ColoredBox(
          color: widget.color.withValues(alpha: 0.18),
          child: reduceMotion
              ? FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: 0.45,
                  heightFactor: 1,
                  child: ColoredBox(color: widget.color),
                )
              : AnimatedBuilder(
                  animation: _controller,
                  builder: (context, _) {
                    // Ping-pong the bright segment from the left to the right.
                    final position = _controller.value * 2 - 1;
                    return Align(
                      alignment: Alignment(position, 0),
                      child: FractionallySizedBox(
                        widthFactor: 0.45,
                        heightFactor: 1,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                widget.color.withValues(alpha: 0),
                                widget.color,
                                widget.color.withValues(alpha: 0),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }
}

/// Sine pulse helper for custom overlay animations (0..1 → 0.5..1 opacity).
double pulseOpacity(double t) =>
    0.55 + 0.45 * (0.5 + 0.5 * math.sin(t * 2 * math.pi));
