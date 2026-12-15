// Generates the Fuel PWA icon set (PNG) for `web/` and `web/icons/`.
//
// Run from `app/`:
//   dart run tool/generate_icons.dart
//
// Design: lime (#C6F24E) full-bleed background with a bold geometric ink
// (#12110D) "K" mark built from three rounded capsules. Maskable variants
// scale the mark down so every ink pixel stays inside the 80% safe-zone
// circle. Rendering is done with a signed-distance field so edges stay crisp
// and antialiased at 32px and 512px alike.
import 'dart:io';
import 'dart:math' as math;

import 'package:image/image.dart' as img;

const int _limeR = 0xC6;
const int _limeG = 0xF2;
const int _limeB = 0x4E;

const int _inkR = 0x12;
const int _inkG = 0x11;
const int _inkB = 0x0D;

/// Mark scale for any-purpose / apple-touch / favicon icons.
const double _standardScale = 1.06;

/// Mark scale for maskable icons: all ink stays inside the central 80%
/// safe-zone circle (radius 0.4 of the canvas).
const double _maskableScale = 0.94;

class _Capsule {
  const _Capsule(this.ax, this.ay, this.bx, this.by, this.radius);

  final double ax;
  final double ay;
  final double bx;
  final double by;
  final double radius;
}

/// Bold geometric "K": vertical stem, upper diagonal arm, lower diagonal arm.
const List<_Capsule> _mark = <_Capsule>[
  _Capsule(-0.150, -0.270, -0.150, 0.270, 0.068),
  _Capsule(-0.070, 0.030, 0.185, -0.245, 0.060),
  _Capsule(-0.070, -0.030, 0.185, 0.245, 0.060),
];

double _capsuleDistance(double px, double py, _Capsule capsule) {
  final dx = capsule.bx - capsule.ax;
  final dy = capsule.by - capsule.ay;
  final lengthSquared = dx * dx + dy * dy;
  final t = lengthSquared == 0
      ? 0.0
      : (((px - capsule.ax) * dx + (py - capsule.ay) * dy) / lengthSquared)
            .clamp(0.0, 1.0);
  final cx = capsule.ax + dx * t;
  final cy = capsule.ay + dy * t;
  return math.sqrt((px - cx) * (px - cx) + (py - cy) * (py - cy)) -
      capsule.radius;
}

/// Signed distance (in normalized icon units, negative inside) to the mark.
double _markDistance(double u, double v, double scale) {
  final px = u / scale;
  final py = v / scale;
  var distance = double.infinity;
  for (final capsule in _mark) {
    final candidate = _capsuleDistance(px, py, capsule);
    if (candidate < distance) distance = candidate;
  }
  return distance * scale;
}

img.Image _renderIcon(int size, {required double scale}) {
  final image = img.Image(width: size, height: size, numChannels: 4);
  for (var y = 0; y < size; y++) {
    for (var x = 0; x < size; x++) {
      final u = (x + 0.5) / size - 0.5;
      final v = (y + 0.5) / size - 0.5;
      final distancePx = _markDistance(u, v, scale) * size;
      final coverage = (0.5 - distancePx).clamp(0.0, 1.0);
      final r = (_limeR + (_inkR - _limeR) * coverage).round();
      final g = (_limeG + (_inkG - _limeG) * coverage).round();
      final b = (_limeB + (_inkB - _limeB) * coverage).round();
      image.setPixelRgba(x, y, r, g, b, 255);
    }
  }
  return image;
}

Directory _resolveAppRoot() {
  final cwd = Directory.current;
  if (File('${cwd.path}/pubspec.yaml').existsSync()) return cwd;
  final nested = Directory('${cwd.path}/app');
  if (File('${nested.path}/pubspec.yaml').existsSync()) return nested;
  final scriptRoot = File.fromUri(Platform.script).parent.parent;
  if (File('${scriptRoot.path}/pubspec.yaml').existsSync()) return scriptRoot;
  throw StateError(
    'Could not find app/pubspec.yaml. Run from the app/ directory: '
    'dart run tool/generate_icons.dart',
  );
}

void _writeIcon(
  Directory root,
  String relativePath,
  int size, {
  required double scale,
}) {
  final file = File('${root.path}/web/$relativePath');
  file.parent.createSync(recursive: true);
  final image = _renderIcon(size, scale: scale);
  final bytes = img.encodePng(image);
  file.writeAsBytesSync(bytes, flush: true);
  stdout.writeln(
    '  wrote web/$relativePath (${size}x$size, ${bytes.length} bytes)',
  );
}

void main() {
  final root = _resolveAppRoot();
  stdout.writeln('Generating Fuel icons in ${root.path}/web ...');

  _writeIcon(root, 'icons/Icon-192.png', 192, scale: _standardScale);
  _writeIcon(root, 'icons/Icon-512.png', 512, scale: _standardScale);
  _writeIcon(root, 'icons/Icon-maskable-192.png', 192, scale: _maskableScale);
  _writeIcon(root, 'icons/Icon-maskable-512.png', 512, scale: _maskableScale);
  _writeIcon(
    root,
    'icons/apple-touch-icon-180.png',
    180,
    scale: _standardScale,
  );
  _writeIcon(root, 'favicon.png', 48, scale: _standardScale);
  stdout.writeln('Done.');
}
