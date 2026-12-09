/// Decides whether some bytes are a picture the app is willing to open.
///
/// Images are hostile input like everything else: the type comes from the first
/// bytes (never the file name), and the size is read from the header before any
/// pixels are decoded, so a tiny file can't claim billions of them.
library;

import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Largest accepted image file.
const int maxImageBytes = 20 * 1024 * 1024;

/// Largest accepted picture, in pixels.
const int maxImagePixels = 40 * 1000 * 1000;

/// Longest side of a thumbnail.
const int thumbnailSide = 400;

/// The formats the app accepts. SVG is left out because it can hold scripts.
enum ImageType {
  /// PNG.
  png('png'),

  /// JPEG.
  jpeg('jpg'),

  /// GIF.
  gif('gif'),

  /// WebP.
  webp('webp');

  const ImageType(this.extension);

  /// File name ending to use.
  final String extension;
}

/// Reads the "magic bytes" that start each format, or null for anything else.
ImageType? sniffImage(Uint8List bytes) {
  bool starts(List<int> magic, [int at = 0]) {
    if (bytes.length < at + magic.length) return false;
    for (var i = 0; i < magic.length; i++) {
      if (bytes[at + i] != magic[i]) return false;
    }
    return true;
  }

  if (starts(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) {
    return ImageType.png;
  }
  if (starts(const [0xFF, 0xD8, 0xFF])) return ImageType.jpeg;
  if (starts('GIF87a'.codeUnits) || starts('GIF89a'.codeUnits)) {
    return ImageType.gif;
  }
  if (starts('RIFF'.codeUnits) && starts('WEBP'.codeUnits, 8)) {
    return ImageType.webp;
  }
  return null;
}

/// The outcome of checking an image.
sealed class ImageCheck {
  const ImageCheck();
}

/// Safe to decode.
final class GoodImage extends ImageCheck {
  /// Describes it.
  const GoodImage(this.type, this.width, this.height);

  /// Format.
  final ImageType type;

  /// Pixels across.
  final int width;

  /// Pixels down.
  final int height;
}

/// Refused.
final class BadImage extends ImageCheck {
  /// Says why.
  const BadImage(this.reason);

  /// Explanation for the user.
  final String reason;
}

img.Decoder _decoder(ImageType type) => switch (type) {
  ImageType.png => img.PngDecoder(),
  ImageType.jpeg => img.JpegDecoder(),
  ImageType.gif => img.GifDecoder(),
  ImageType.webp => img.WebPDecoder(),
};

const String _damaged = 'the file is damaged or not really an image';

/// Checks size and header. Does not decode pixels.
ImageCheck checkImage(Uint8List bytes) {
  if (bytes.length > maxImageBytes) {
    return const BadImage('it is larger than 20 MB');
  }
  final type = sniffImage(bytes);
  if (type == null) {
    return const BadImage('only PNG, JPEG, WebP and GIF images are accepted');
  }
  try {
    final info = _decoder(type).startDecode(bytes);
    if (info == null || info.width <= 0 || info.height <= 0) {
      return const BadImage(_damaged);
    }
    // Animated GIF frames carry their own sizes.
    final sizes = [
      (info.width, info.height),
      if (info is img.GifInfo)
        for (final frame in info.frames) (frame.width, frame.height),
    ];
    for (final (width, height) in sizes) {
      if (width * height > maxImagePixels || width > 30000 || height > 30000) {
        return const BadImage('it has more than 40 million pixels');
      }
    }
    return GoodImage(type, info.width, info.height);
  } on Object {
    // Decoders can throw anything at all on broken input.
    return const BadImage(_damaged);
  }
}

/// Decodes the first frame and returns a small PNG without the original's
/// metadata, or null if the pixels can't be read. Slow: run off the UI thread.
Uint8List? makeThumbnail(Uint8List bytes) {
  final check = checkImage(bytes);
  if (check is! GoodImage) return null;
  try {
    final full = _decoder(check.type).decode(bytes, frame: 0);
    if (full == null) return null;
    // Phone photos store their rotation separately; apply it.
    final upright = img.bakeOrientation(full);
    final longest = upright.width > upright.height
        ? upright.width
        : upright.height;
    final small = longest <= thumbnailSide
        ? upright
        : img.copyResize(
            upright,
            width: upright.width >= upright.height ? thumbnailSide : null,
            height: upright.width >= upright.height ? null : thumbnailSide,
            interpolation: img.Interpolation.average,
          );
    small
      ..exif = img.ExifData()
      ..textData = null
      ..iccProfile = null;
    return img.encodePng(small, singleFrame: true);
  } on Object {
    return null;
  }
}
