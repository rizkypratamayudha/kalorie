import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/ui/motion.dart';

/// Info line shown when the camera scanner cannot be used.
class BarcodeCameraUnavailable extends StatelessWidget {
  const BarcodeCameraUnavailable({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.outline),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.no_photography_outlined,
            size: 20,
            color: palette.textSecondary,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              'Kamera belum didukung di browser ini. Masukkan kode barcode '
              'secara manual.',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: 13,
                height: 18 / 13,
                fontWeight: FontWeight.w500,
                color: palette.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Live barcode scanner with a simple scan-frame overlay.
///
/// Used only on web and native mobile; desktop/unsupported hosts never build
/// this widget (see `barcodeCameraSupportedProvider`).
class BarcodeCameraView extends StatefulWidget {
  const BarcodeCameraView({super.key, required this.onDetected});

  /// Called with the first 8–14 digit barcode found in a frame.
  final ValueChanged<String> onDetected;

  @override
  State<BarcodeCameraView> createState() => _BarcodeCameraViewState();
}

class _BarcodeCameraViewState extends State<BarcodeCameraView>
    with SingleTickerProviderStateMixin {
  static final RegExp _barcodePattern = RegExp(r'^[0-9]{8,14}$');

  late final MobileScannerController _controller = MobileScannerController(
    formats: const [
      BarcodeFormat.ean13,
      BarcodeFormat.ean8,
      BarcodeFormat.upcA,
      BarcodeFormat.upcE,
      BarcodeFormat.code128,
    ],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );

  /// Sweeps the lime scan line and pulses the corner brackets while the
  /// camera view is mounted. Only runs in this live-camera widget, never in
  /// manual/unsupported hosts or VM tests.
  late final AnimationController _scanController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );
  bool _scanStarted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_scanStarted) return;
    _scanStarted = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _scanController.value = 0.5;
    } else {
      _scanController.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _scanController.dispose();
    unawaited(_controller.dispose());
    super.dispose();
  }

  void _handleDetection(BarcodeCapture capture) {
    for (final barcode in capture.barcodes) {
      final value = barcode.rawValue?.trim();
      if (value != null && _barcodePattern.hasMatch(value)) {
        widget.onDetected(value);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      height: 204,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.outline),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: _handleDetection,
            fit: BoxFit.cover,
            errorBuilder: (context, error) => const BarcodeCameraUnavailable(
              key: Key('barcode-camera-unavailable'),
            ),
            placeholderBuilder: (context) => ColoredBox(
              color: palette.outline,
              child: Center(
                child: CircularProgressIndicator(color: palette.primaryText),
              ),
            ),
          ),
          IgnorePointer(
            child: Center(
              child: SizedBox(
                width: 240,
                height: 110,
                child: AnimatedBuilder(
                  animation: _scanController,
                  builder: (context, _) {
                    final t = _scanController.value;
                    final bracketOpacity =
                        MediaQuery.disableAnimationsOf(context)
                        ? 0.85
                        : pulseOpacity(t);
                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        // Dim frame border + pulsing lime corner brackets.
                        DecoratedBox(
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: palette.textPrimary.withValues(
                                alpha: 0.45,
                              ),
                              width: 1.5,
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        Opacity(
                          opacity: bracketOpacity,
                          child: Stack(
                            children: [
                              _bracket(
                                top: true,
                                left: true,
                                color: palette.primary,
                              ),
                              _bracket(
                                top: true,
                                left: false,
                                color: palette.primary,
                              ),
                              _bracket(
                                top: false,
                                left: true,
                                color: palette.primary,
                              ),
                              _bracket(
                                top: false,
                                left: false,
                                color: palette.primary,
                              ),
                            ],
                          ),
                        ),
                        // Lime scan line sweeping vertically inside the frame.
                        Align(
                          alignment: Alignment(0, t * 2 - 1),
                          child: Container(
                            width: 204,
                            height: 2.5,
                            decoration: BoxDecoration(
                              color: palette.primary,
                              borderRadius: BorderRadius.circular(999),
                              boxShadow: [
                                BoxShadow(
                                  color: palette.primary.withValues(alpha: 0.6),
                                  blurRadius: 8,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _bracket({
    required bool top,
    required bool left,
    required Color color,
  }) {
    const length = 18.0;
    const side = BorderSide.none;
    return Positioned(
      top: top ? 0 : null,
      bottom: top ? null : 0,
      left: left ? 0 : null,
      right: left ? null : 0,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            top: top ? BorderSide(color: color, width: 3) : side,
            bottom: top ? side : BorderSide(color: color, width: 3),
            left: left ? BorderSide(color: color, width: 3) : side,
            right: left ? side : BorderSide(color: color, width: 3),
          ),
          borderRadius: BorderRadius.only(
            topLeft: top && left ? const Radius.circular(10) : Radius.zero,
            topRight: top && !left ? const Radius.circular(10) : Radius.zero,
            bottomLeft: !top && left ? const Radius.circular(10) : Radius.zero,
            bottomRight: !top && !left
                ? const Radius.circular(10)
                : Radius.zero,
          ),
        ),
        child: const SizedBox(width: length, height: length),
      ),
    );
  }
}
