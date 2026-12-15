import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:kalori/features/ai_photo/image_compression.dart';

Uint8List _solidJpeg(int width, int height) {
  final image = img.Image(width: width, height: height);
  img.fill(image, color: img.ColorRgb8(10, 150, 90));
  return img.encodeJpg(image, quality: 90);
}

void main() {
  test('resizes landscape photos so the longest side is <= 1024 px', () {
    final input = _solidJpeg(2400, 1600);
    final result = compressFoodImage(input);

    expect(result.width, 1024);
    expect(result.height, 683);
    expect(result.quality, 80);
    expect(result.bytes.length, lessThanOrEqualTo(foodImageMaxBytes));
    // JPEG magic bytes.
    expect(result.bytes[0], 0xFF);
    expect(result.bytes[1], 0xD8);
    expect(result.bytes[2], 0xFF);

    final decoded = img.decodeJpg(result.bytes);
    expect(decoded, isNotNull);
    expect(decoded!.width, 1024);
    expect(decoded.height, 683);
  });

  test('resizes portrait photos preserving aspect ratio', () {
    final input = _solidJpeg(900, 2400);
    final result = compressFoodImage(input);

    expect(result.width, 384);
    expect(result.height, 1024);
    final decoded = img.decodeJpg(result.bytes);
    expect(decoded, isNotNull);
    expect(decoded!.width, 384);
    expect(decoded.height, 1024);
  });

  test('small PNG photos keep their size and become JPEG', () {
    final source = img.Image(width: 320, height: 200);
    img.fill(source, color: img.ColorRgb8(200, 100, 50));
    final png = img.encodePng(source);

    final result = compressFoodImage(png);
    expect(result.width, 320);
    expect(result.height, 200);
    expect(result.bytes[0], 0xFF);
    expect(result.bytes[1], 0xD8);

    final decoded = img.decodeJpg(result.bytes);
    expect(decoded, isNotNull);
    expect(decoded!.width, 320);
    expect(decoded.height, 200);
  });

  test('bakes EXIF orientation and strips EXIF/GPS metadata', () {
    final source = img.Image(width: 80, height: 40);
    img.fill(source, color: img.ColorRgb8(30, 60, 90));
    source.exif.imageIfd.make = 'SecretCam';
    source.exif.imageIfd.imageDescription = 'GPS -6.2,106.8';
    source.exif.imageIfd.orientation = 6;
    source.exif.gpsIfd.gpsLatitudeRef = 'S';
    source.exif.gpsIfd.gpsLatitude = -6.2;
    source.exif.gpsIfd.gpsLongitudeRef = 'E';
    source.exif.gpsIfd.gpsLongitude = 106.8;
    final input = img.encodeJpg(source, quality: 90);

    final inputText = String.fromCharCodes(input);
    expect(inputText.contains('SecretCam'), isTrue);

    final result = compressFoodImage(input);
    final outputText = String.fromCharCodes(result.bytes);
    expect(outputText.contains('SecretCam'), isFalse);
    expect(outputText.contains('Exif'), isFalse);

    // Orientation 6 rotates the stored landscape pixels to portrait.
    expect(result.width, 40);
    expect(result.height, 80);
    final decoded = img.decodeJpg(result.bytes);
    expect(decoded, isNotNull);
    expect(decoded!.exif.isEmpty, isTrue);
    expect(decoded.width, 40);
    expect(decoded.height, 80);
  });

  test('rejects undecodable input', () {
    expect(
      () => compressFoodImage(Uint8List.fromList([1, 2, 3, 4])),
      throwsA(
        isA<ImageCompressionException>().having(
          (e) => e.error,
          'error',
          ImageCompressionError.decodeFailed,
        ),
      ),
    );
    expect(
      () => compressFoodImage(Uint8List(0)),
      throwsA(
        isA<ImageCompressionException>().having(
          (e) => e.error,
          'error',
          ImageCompressionError.decodeFailed,
        ),
      ),
    );
  });

  test('rejects compressed output larger than the 2 MB limit', () {
    final png = makeSmallPng();
    expect(
      () => compressFoodImage(png, maxBytes: 10),
      throwsA(
        isA<ImageCompressionException>().having(
          (e) => e.error,
          'error',
          ImageCompressionError.tooLarge,
        ),
      ),
    );
  });
}

Uint8List makeSmallPng() {
  final image = img.Image(width: 64, height: 64);
  img.fill(image, color: img.ColorRgb8(1, 2, 3));
  return img.encodePng(image);
}
