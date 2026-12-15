import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Maximum length of the longest side of a processed food photo.
const int foodImageMaxDimension = 1024;

/// JPEG quality used for the client-side photo compression.
const int foodImageJpegQuality = 80;

/// Hard limit enforced on the compressed JPEG (matches the Edge Function).
const int foodImageMaxBytes = 2 * 1024 * 1024;

/// Why [compressFoodImage] rejected an input.
enum ImageCompressionError { decodeFailed, tooLarge }

/// Thrown when a picked photo cannot be decoded or compressed under the limit.
class ImageCompressionException implements Exception {
  const ImageCompressionException(this.error, this.message);

  final ImageCompressionError error;
  final String message;

  @override
  String toString() => 'ImageCompressionException(${error.name}): $message';
}

/// Result of [compressFoodImage].
class ProcessedFoodImage {
  const ProcessedFoodImage({
    required this.bytes,
    required this.width,
    required this.height,
    required this.quality,
  });

  final Uint8List bytes;
  final int width;
  final int height;
  final int quality;

  int get sizeBytes => bytes.length;
}

/// Decodes, resizes, strips metadata and re-encodes a photo as JPEG.
///
/// * The longest side is scaled down to at most [maxDimension] px (aspect ratio
///   preserved); smaller images keep their size.
/// * EXIF orientation is baked into the pixels first, then EXIF/GPS, ICC and
///   text metadata are removed from the output.
/// * The JPEG is encoded at [quality] (80 by default). If it still exceeds
///   [maxBytes], lower qualities are tried before giving up with
///   [ImageCompressionError.tooLarge].
///
/// Throws [ImageCompressionException] on undecodable input or when the output
/// cannot be brought under [maxBytes].
ProcessedFoodImage compressFoodImage(
  Uint8List input, {
  int maxDimension = foodImageMaxDimension,
  int quality = foodImageJpegQuality,
  int maxBytes = foodImageMaxBytes,
}) {
  if (input.isEmpty) {
    throw const ImageCompressionException(
      ImageCompressionError.decodeFailed,
      'The image is empty.',
    );
  }

  img.Image? decoded;
  try {
    decoded = img.decodeImage(input);
  } on Object {
    decoded = null;
  }
  if (decoded == null) {
    throw const ImageCompressionException(
      ImageCompressionError.decodeFailed,
      'Unsupported or corrupt image data.',
    );
  }

  var image = img.bakeOrientation(decoded);
  _stripMetadata(image);

  final longestSide = image.width > image.height ? image.width : image.height;
  if (longestSide > maxDimension && maxDimension > 0) {
    final scale = maxDimension / longestSide;
    var width = (image.width * scale).round();
    var height = (image.height * scale).round();
    if (width < 1) width = 1;
    if (height < 1) height = 1;
    if (width > maxDimension) width = maxDimension;
    if (height > maxDimension) height = maxDimension;
    image = img.copyResize(
      image,
      width: width,
      height: height,
      interpolation: img.Interpolation.linear,
    );
    _stripMetadata(image);
  }

  final baseQuality = quality < 1 ? 1 : (quality > 100 ? 100 : quality);
  final qualities = <int>[
    baseQuality,
    for (final fallback in const [60, 40, 20])
      if (fallback < baseQuality) fallback,
  ];

  var encodedQuality = qualities.first;
  var encoded = Uint8List(0);
  for (final candidateQuality in qualities) {
    encoded = img.encodeJpg(image, quality: candidateQuality);
    encodedQuality = candidateQuality;
    if (encoded.length <= maxBytes) break;
  }

  if (encoded.length > maxBytes) {
    throw ImageCompressionException(
      ImageCompressionError.tooLarge,
      'Compressed image is ${encoded.length} bytes (limit $maxBytes).',
    );
  }

  return ProcessedFoodImage(
    bytes: encoded,
    width: image.width,
    height: image.height,
    quality: encodedQuality,
  );
}

void _stripMetadata(img.Image image) {
  image.exif = img.ExifData();
  image.iccProfile = null;
  image.textData = null;
}
