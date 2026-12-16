import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

Directory _webDir() {
  final cwd = Directory.current;
  if (Directory('${cwd.path}/web').existsSync()) {
    return Directory('${cwd.path}/web');
  }
  final parent = cwd.parent;
  if (Directory('${parent.path}/web').existsSync()) {
    return Directory('${parent.path}/web');
  }
  fail('Could not locate app/web from ${cwd.path}');
}

img.Image _decodePng(String relativePath) {
  final file = File('${_webDir().path}/$relativePath');
  expect(file.existsSync(), isTrue, reason: '$relativePath must exist');
  final bytes = file.readAsBytesSync();
  final decoded = img.decodePng(bytes);
  expect(decoded, isNotNull, reason: '$relativePath must be a valid PNG');
  return decoded!;
}

bool _isLime(img.Pixel pixel) =>
    pixel.r == 0xC6 && pixel.g == 0xF2 && pixel.b == 0x4E;

bool _isInk(img.Pixel pixel) =>
    pixel.r == 0x12 && pixel.g == 0x11 && pixel.b == 0x0D;

void main() {
  late Map<String, dynamic> manifest;
  late String indexHtml;

  setUpAll(() {
    final manifestFile = File('${_webDir().path}/manifest.json');
    manifest =
        jsonDecode(manifestFile.readAsStringSync()) as Map<String, dynamic>;
    indexHtml = File('${_webDir().path}/index.html').readAsStringSync();
  });

  test('manifest carries the Fuel PWA metadata', () {
    expect(manifest['name'], contains('Kaloriku'));
    expect(manifest['short_name'], 'Kaloriku');
    expect(manifest['description'], isA<String>());
    expect((manifest['description']! as String).trim(), isNotEmpty);
    expect(manifest['lang'], 'id-ID');
    expect(manifest['start_url'], './');
    expect(manifest['scope'], './');
    expect(manifest['display'], 'standalone');
    expect(manifest['orientation'], 'portrait');
    expect(manifest['background_color'], '#F3F0E8');
    expect(manifest['theme_color'], '#C6F24E');
    expect(manifest['categories'], isA<List<dynamic>>());
    expect(manifest['categories'], containsAll(['health', 'fitness']));
  });

  test('manifest icons point to existing PNGs with matching sizes', () {
    final icons = (manifest['icons'] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    expect(icons, hasLength(4));

    final bySize = <String, Map<String, dynamic>>{
      for (final icon in icons) '${icon['src']}|${icon['purpose']}': icon,
    };

    for (final (src, size, purpose) in <(String, int, String)>[
      ('icons/Icon-192.png', 192, 'any'),
      ('icons/Icon-512.png', 512, 'any'),
      ('icons/Icon-maskable-192.png', 192, 'maskable'),
      ('icons/Icon-maskable-512.png', 512, 'maskable'),
    ]) {
      final entry = bySize['$src|$purpose'];
      expect(entry, isNotNull, reason: 'missing manifest icon $src ($purpose)');
      expect(entry!['sizes'], '${size}x$size');
      expect(entry['type'], 'image/png');

      final image = _decodePng(src);
      expect(image.width, size, reason: '$src width');
      expect(image.height, size, reason: '$src height');
      expect(_isLime(image.getPixel(0, 0)), isTrue, reason: '$src corner');
      expect(_isInk(image.getPixel(0, 0)), isFalse);
    }
  });

  test('any-purpose icons are opaque and contain the ink mark', () {
    for (final src in <String>[
      'icons/Icon-192.png',
      'icons/Icon-512.png',
      'icons/apple-touch-icon-180.png',
      'favicon.png',
    ]) {
      final image = _decodePng(src);
      expect(image.width, image.height, reason: '$src is square');
      var inkPixels = 0;
      for (var y = 0; y < image.height; y++) {
        for (var x = 0; x < image.width; x++) {
          final pixel = image.getPixel(x, y);
          expect(pixel.a, 255, reason: '$src must be opaque at $x,$y');
          if (pixel.r < 80) inkPixels++;
        }
      }
      expect(inkPixels, greaterThan(image.width), reason: '$src has the mark');
      expect(_isLime(image.getPixel(0, 0)), isTrue, reason: '$src bg');
    }
  });

  test('apple touch icon is 180px and favicon is 32 or 48px', () {
    final apple = _decodePng('icons/apple-touch-icon-180.png');
    expect(apple.width, 180);
    expect(apple.height, 180);
    final favicon = _decodePng('favicon.png');
    expect(favicon.width, favicon.height);
    expect([32, 48], contains(favicon.width));
  });

  test('maskable icons keep every ink pixel inside the 80% safe zone', () {
    for (final (src, size) in <(String, int)>[
      ('icons/Icon-maskable-192.png', 192),
      ('icons/Icon-maskable-512.png', 512),
    ]) {
      final image = _decodePng(src);
      expect(image.width, size);
      expect(image.height, size);

      var inkPixels = 0;
      for (var y = 0; y < image.height; y++) {
        for (var x = 0; x < image.width; x++) {
          final pixel = image.getPixel(x, y);
          expect(pixel.a, 255, reason: '$src must be opaque');
          if (pixel.r >= 80) continue;
          inkPixels++;
          final dx = (x + 0.5) / size - 0.5;
          final dy = (y + 0.5) / size - 0.5;
          final squaredRadius = dx * dx + dy * dy;
          expect(
            squaredRadius,
            lessThan(0.4 * 0.4),
            reason: '$src ink pixel ($x,$y) escapes the 80% safe circle',
          );
        }
      }
      expect(inkPixels, greaterThan(size), reason: '$src has the mark');
      expect(_isLime(image.getPixel(0, 0)), isTrue);
    }
  });

  test('index.html wires the Fuel theme, title, icons and viewport', () {
    expect(indexHtml, contains('Kaloriku — Penghitung Kalori Indonesia'));
    expect(indexHtml, contains('id="app-loading"'));
    expect(indexHtml, contains('Memuat Kaloriku'));
    expect(indexHtml, contains('name="theme-color" content="#C6F24E"'));
    expect(indexHtml, contains('name="description"'));
    expect(indexHtml, contains('name="apple-mobile-web-app-capable"'));
    expect(indexHtml, contains('name="apple-mobile-web-app-title"'));
    expect(
      indexHtml,
      contains(
        'rel="apple-touch-icon" sizes="180x180" '
        'href="icons/apple-touch-icon-180.png"',
      ),
    );
    expect(indexHtml, contains('rel="icon"'));
    expect(indexHtml, contains('href="favicon.png"'));
    expect(indexHtml, contains('viewport-fit=cover'));
    expect(indexHtml, contains('rel="manifest" href="manifest.json"'));
    expect(indexHtml, isNot(contains('href="icons/Icon-192.png"')));
  });

  test('_headers keeps COOP/COEP and wasm MIME settings', () {
    final headers = File('${_webDir().path}/_headers').readAsStringSync();
    expect(headers, contains('Cross-Origin-Opener-Policy: same-origin'));
    expect(headers, contains('Cross-Origin-Embedder-Policy: require-corp'));
    expect(headers, contains('Content-Type: application/wasm'));
  });
}
