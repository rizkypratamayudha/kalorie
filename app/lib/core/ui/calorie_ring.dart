import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

final _numberFormat = NumberFormat.decimalPattern('id_ID');

class CalorieRing extends StatelessWidget {
  const CalorieRing({
    super.key,
    required this.consumed,
    required this.target,
    this.size = 200,
    this.child,
  });

  final double consumed;
  final double target;
  final double size;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final progress = target <= 0 ? 0.0 : (consumed / target).clamp(0.0, 1.0);
    final remaining = _numberFormat.format((target - consumed).round());
    final targetRounded = _numberFormat.format(target.round());
    final consumedRounded = _numberFormat.format(consumed.round());

    return Semantics(
      label: 'Kalori tersisa $remaining dari $targetRounded kkal',
      child: SizedBox(
        width: size,
        height: size,
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0, end: progress),
          duration: AppDuration.normal,
          curve: Curves.easeOutCubic,
          builder: (context, value, _) {
            return CustomPaint(
              painter: _RingPainter(
                progress: value,
                trackColor: palette.primaryContainer,
                progressColor: palette.primary,
                strokeWidth: size * 0.08,
              ),
              child: Center(
                child:
                    child ??
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          remaining,
                          style: TextStyle(
                            fontSize: size * 0.18,
                            height: 1,
                            fontWeight: FontWeight.w700,
                            color: palette.textPrimary,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text('kkal sisa', style: Theme.of(context).textTheme.labelMedium),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          '$consumedRounded / $targetRounded',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.progress,
    required this.trackColor,
    required this.progressColor,
    required this.strokeWidth,
  });

  final double progress;
  final Color trackColor;
  final Color progressColor;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = (size.shortestSide - strokeWidth) / 2;

    final track = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    final bar = Paint()
      ..color = progressColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, track);

    if (progress > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * progress,
        false,
        bar,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.progressColor != progressColor ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}
