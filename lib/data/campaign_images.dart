/// Adding and reading a campaign's pictures.
///
/// EXIF and other metadata in the original file are kept as they are (see
/// docs/SECURITY.md). Thumbnails are re-encoded and carry none.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../domain/campaign/image_check.dart';
import '../domain/format/paths.dart';
import '../domain/format/slug.dart';
import 'campaign_files.dart';
import 'network_block.dart';

/// Reads a file the user picked or dropped. Links and oversized files are
/// refused before anything is read.
Future<({Uint8List? bytes, String? problem})> readSourceImage(
  String path,
) async {
  try {
    if (await FileSystemEntity.type(path, followLinks: false) !=
        FileSystemEntityType.file) {
      return (bytes: null, problem: 'only ordinary files can be added');
    }
    final file = File(path);
    if (await file.length() > maxImageBytes) {
      return (bytes: null, problem: 'it is larger than 20 MB');
    }
    return (bytes: await file.readAsBytes(), problem: null);
  } on FileSystemException catch (e) {
    return (bytes: null, problem: e.message);
  }
}

/// What happened when adding a picture.
sealed class ImageImport {
  const ImageImport();
}

/// It is now in the campaign.
final class ImageAdded extends ImageImport {
  /// Says where.
  const ImageAdded(this.path);

  /// Path inside the campaign.
  final String path;
}

/// Nothing was written.
final class ImageRefused extends ImageImport {
  /// Says why.
  const ImageRefused(this.reason);

  /// Explanation for the user.
  final String reason;
}

/// Where the thumbnail of [path] is cached.
String thumbnailPath(String path) =>
    '.forge/thumbs/${sha1.convert(utf8.encode(path))}.png';

/// True for a safe path to a file under `assets/`.
bool isAssetPath(String path) {
  final check = checkRelativePath(path);
  return check is SafePath &&
      check.segments.length >= 2 &&
      check.segments.first == 'assets';
}

/// Checks [bytes], then stores them as `assets/<folder>/<name>.<type>`.
/// Existing files are never overwritten.
Future<ImageImport> importImage(
  CampaignFiles files, {
  required Uint8List bytes,
  required String folder,
  required String name,
}) async {
  if (bytes.length > maxImageBytes) {
    return const ImageRefused('it is larger than 20 MB');
  }
  // Decoding happens on a background thread, which has the same network block.
  final (check, thumbnail) = await runBlockedIsolate(() {
    final check = checkImage(bytes);
    return (check, check is GoodImage ? makeThumbnail(bytes) : null);
  });
  if (check is BadImage) return ImageRefused(check.reason);
  if (check is! GoodImage || thumbnail == null) {
    return const ImageRefused('its pixels could not be read');
  }
  try {
    final directory = files.directory('assets/$folder');
    await directory.create(recursive: true);
    final taken = {
      await for (final entry in directory.list(followLinks: false))
        p.basenameWithoutExtension(entry.path).toLowerCase(),
    };
    final slug = uniqueSlug(slugify(name), taken.contains);
    final path = 'assets/$folder/$slug.${check.type.extension}';
    await files.writeBytes(path, bytes);
    await files.writeBytes(thumbnailPath(path), thumbnail);
    return ImageAdded(path);
  } on RefusedFile catch (e) {
    return ImageRefused(e.reason);
  } on FileSystemException catch (e) {
    return ImageRefused(e.message);
  }
}

/// The picture at [path] if it is safe to show, otherwise null.
///
/// The folder can be edited by other programs, so every read is checked again.
Uint8List? readImage(CampaignFiles files, String path) {
  if (!isAssetPath(path)) return null;
  try {
    final bytes = files.readBytes(path, limit: maxImageBytes);
    return bytes != null && checkImage(bytes) is GoodImage ? bytes : null;
  } on RefusedFile {
    return null;
  } on FileSystemException {
    return null;
  }
}

/// A small version of the picture at [path], made and cached if needed.
Future<Uint8List?> readThumbnail(CampaignFiles files, String path) async {
  if (!isAssetPath(path)) return null;
  try {
    final source = files.file(path);
    if (!source.existsSync()) return null;
    final cache = files.file(thumbnailPath(path));
    if (cache.existsSync() &&
        !cache.lastModifiedSync().isBefore(source.lastModifiedSync())) {
      return files.readBytes(thumbnailPath(path), limit: maxImageBytes);
    }
    final bytes = readImage(files, path);
    if (bytes == null) return null;
    final thumbnail = await runBlockedIsolate(() => makeThumbnail(bytes));
    if (thumbnail != null) {
      await files.writeBytes(thumbnailPath(path), thumbnail);
    }
    return thumbnail;
  } on RefusedFile {
    return null;
  } on FileSystemException {
    return null;
  }
}
