/// Reads zip files with hard limits. Written here, not taken from a library, so
/// nothing is ever unpacked before its size has been checked.
library;

import 'dart:convert';
import 'dart:typed_data';

import '../format/issue.dart';
import '../format/paths.dart';

/// Limits on one zip or folder.
class IntakeLimits {
  /// Creates limits; the defaults are the shipped ones.
  const IntakeLimits({
    this.entries = 5000,
    this.totalBytes = 200 * 1024 * 1024,
    this.imageBytes = 20 * 1024 * 1024,
    this.textBytes = 1024 * 1024,
    this.ratio = 100,
    this.ratioFloor = 64 * 1024,
  });

  /// Most entries.
  final int entries;

  /// Most bytes once unpacked.
  final int totalBytes;

  /// Largest image.
  final int imageBytes;

  /// Largest text file.
  final int textBytes;

  /// Most bytes out per byte in.
  final int ratio;

  /// Files smaller than this are exempt from [ratio]: tiny repetitive text can
  /// compress very well and still be harmless.
  final int ratioFloor;
}

/// What a path inside an import is for.
enum IntakeRole {
  /// An entity file.
  entity,

  /// A picture under `assets/`.
  image,

  /// A Markdown file outside the campaign layout; it is imported only if its
  /// front matter says where it belongs.
  loose,

  /// Not imported.
  ignored,
}

final RegExp _imageName = RegExp(
  r'\.(png|jpe?g|gif|webp)$',
  caseSensitive: false,
);

/// Sorts a checked path. [why] is set when it is not imported.
({IntakeRole role, String? why}) classifyPath(String path) {
  if (path == 'campaign.yaml' || path.startsWith('.forge/')) {
    return (role: IntakeRole.ignored, why: 'only the app writes this');
  }
  final parts = path.split('/');
  if (parts.length == 3 && parts[0] == 'entities' && path.endsWith('.md')) {
    return (role: IntakeRole.entity, why: null);
  }
  if (parts.length >= 2 && parts[0] == 'assets' && _imageName.hasMatch(path)) {
    return (role: IntakeRole.image, why: null);
  }
  if (path.toLowerCase().endsWith('.md')) {
    return (role: IntakeRole.loose, why: null);
  }
  return (role: IntakeRole.ignored, why: 'not an entity or an image');
}

/// Hidden files and the extra folder macOS adds to zips.
bool isClutter(String path) =>
    path.startsWith('__MACOSX/') ||
    path.split('/').any((s) => s.startsWith('.') && s != '.forge' && s != '..');

/// Many zips wrap everything in one folder; returns that prefix, or ''.
String wrappingFolder(Iterable<String> paths) {
  String? top;
  for (final path in paths) {
    if (isClutter(path)) continue;
    final slash = path.indexOf('/');
    if (slash < 0) return '';
    final first = path.substring(0, slash);
    if (first == 'entities' || first == 'assets' || (top ?? first) != first) {
      return '';
    }
    top = first;
  }
  return top == null ? '' : '$top/';
}

/// One entry listed in a zip, not yet unpacked.
class ZipEntry {
  /// Creates the record.
  const ZipEntry({
    required this.name,
    required this.method,
    required this.crc,
    required this.compressedSize,
    required this.size,
    required this.offset,
    required this.isSymlink,
    required this.isDirectory,
    required this.isEncrypted,
  });

  /// Path as written in the zip.
  final String name;

  /// 0 stored, 8 deflated.
  final int method;

  /// Expected checksum.
  final int crc;

  /// Bytes in the zip.
  final int compressedSize;

  /// Declared bytes once unpacked.
  final int size;

  /// Where the local header starts.
  final int offset;

  /// A Unix symbolic link.
  final bool isSymlink;

  /// A folder.
  final bool isDirectory;

  /// Password protected.
  final bool isEncrypted;
}

/// The zip cannot be imported.
class ZipRefused implements Exception {
  /// Says why.
  ZipRefused(this.reason);

  /// Explanation for the user.
  final String reason;

  @override
  String toString() => reason;
}

/// Reads the list of entries from the zip's central directory.
List<ZipEntry> readZipDirectory(
  Uint8List bytes, [
  IntakeLimits limits = const IntakeLimits(),
]) {
  final data = ByteData.sublistView(bytes);
  int u16(int at) => data.getUint16(at, Endian.little);
  int u32(int at) => data.getUint32(at, Endian.little);
  // The end record is last, followed only by a comment of up to 64 KB.
  var end = -1;
  for (var i = bytes.length - 22; i >= 0 && i >= bytes.length - 65557; i--) {
    if (u32(i) == 0x06054b50) {
      end = i;
      break;
    }
  }
  if (end < 0) throw ZipRefused('this is not a zip file');
  final count = u16(end + 10);
  final start = u32(end + 16);
  if (count == 0xffff || start == 0xffffffff) {
    throw ZipRefused('zip64 files are not supported; use a smaller zip');
  }
  if (count > limits.entries) {
    throw ZipRefused('the zip has more than ${limits.entries} entries');
  }
  final entries = <ZipEntry>[];
  var at = start;
  for (var i = 0; i < count; i++) {
    if (at + 46 > bytes.length || u32(at) != 0x02014b50) {
      throw ZipRefused('the zip is damaged');
    }
    final nameLength = u16(at + 28);
    final next = at + 46 + nameLength + u16(at + 30) + u16(at + 32);
    if (next > bytes.length) throw ZipRefused('the zip is damaged');
    final String name;
    try {
      name = utf8.decode(
        Uint8List.sublistView(bytes, at + 46, at + 46 + nameLength),
      );
    } on FormatException {
      throw ZipRefused('a file name in the zip is not valid UTF-8');
    }
    // Made on Unix: the top 16 bits of the attributes are the file mode.
    final mode = u16(at + 4) >> 8 == 3 ? u32(at + 38) >> 16 : 0;
    entries.add(
      ZipEntry(
        name: name,
        method: u16(at + 10),
        crc: u32(at + 16),
        compressedSize: u32(at + 20),
        size: u32(at + 24),
        offset: u32(at + 42),
        isSymlink: mode & 0xf000 == 0xa000,
        isDirectory: name.endsWith('/'),
        isEncrypted: u16(at + 8) & 1 != 0,
      ),
    );
    at = next;
  }
  return entries;
}

/// Unpacks raw deflate data, returning null as soon as it passes [cap] bytes.
typedef Inflate = Uint8List? Function(Uint8List compressed, int cap);

final List<int> _crcTable = List.generate(256, (n) {
  var c = n;
  for (var k = 0; k < 8; k++) {
    c = c.isOdd ? 0xedb88320 ^ (c >> 1) : c >> 1;
  }
  return c;
});

/// The checksum zip files use.
int crc32(Uint8List bytes) {
  var c = 0xffffffff;
  for (final b in bytes) {
    c = _crcTable[(c ^ b) & 0xff] ^ (c >> 8);
  }
  return c ^ 0xffffffff;
}

/// One unpacked file.
typedef UnpackedFile = ({String path, IntakeRole role, Uint8List bytes});

/// Unpacks only the entity and image files, checking every limit first. Throws
/// [ZipRefused] for anything that looks like an attack; harmless extras are
/// skipped and reported.
({List<UnpackedFile> files, List<Issue> issues}) unpackZip(
  Uint8List bytes, {
  required Inflate inflate,
  IntakeLimits limits = const IntakeLimits(),
  void Function(int done, int total)? onProgress,
}) {
  final entries = readZipDirectory(bytes, limits);
  final prefix = wrappingFolder([
    for (final e in entries)
      if (!e.isDirectory) e.name,
  ]);
  final issues = <Issue>[
    if (prefix.isNotEmpty)
      Issue.info(
        'zip.folder',
        'read from the folder "${prefix.substring(0, prefix.length - 1)}"',
      ),
  ];
  final files = <UnpackedFile>[];
  final seen = <String>{};
  var total = 0;
  var done = 0;
  for (final entry in entries) {
    onProgress?.call(++done, entries.length);
    if (entry.isDirectory || isClutter(entry.name)) continue;
    // The full name is checked before the wrapper is removed.
    final check = checkRelativePath(entry.name);
    if (check is UnsafePath) {
      issues.add(
        Issue.error('zip.path', 'rejected "${entry.name}": ${check.reason}'),
      );
      continue;
    }
    if (entry.isSymlink) {
      issues.add(
        Issue.warning(
          'zip.symlink',
          'skipped "${entry.name}": it is a symbolic link',
        ),
      );
      continue;
    }
    final path = entry.name.substring(prefix.length);
    final (:role, :why) = classifyPath(path);
    if (role == IntakeRole.ignored) {
      issues.add(Issue.info('zip.ignored', 'ignored "$path": $why'));
      continue;
    }
    if (!seen.add(path.toLowerCase())) {
      issues.add(
        Issue.error(
          'zip.duplicate',
          'skipped a second "$path" (case is ignored)',
        ),
      );
      continue;
    }
    if (entry.isEncrypted) throw ZipRefused('"$path" is password protected');
    final cap = role == IntakeRole.image ? limits.imageBytes : limits.textBytes;
    if (entry.size > cap) {
      issues.add(
        Issue.error(
          'zip.large',
          'skipped "$path": larger than ${cap ~/ (1024 * 1024)} MB',
        ),
      );
      continue;
    }
    total += entry.size;
    if (total > limits.totalBytes) {
      throw ZipRefused(
        'unpacked, the zip is larger than '
        '${limits.totalBytes ~/ (1024 * 1024)} MB',
      );
    }
    if (entry.size > limits.ratioFloor &&
        entry.size > entry.compressedSize * limits.ratio) {
      throw ZipRefused(
        '"$path" is compressed more than ${limits.ratio}:1, which is how zip '
        'bombs work',
      );
    }
    // The local header repeats the name and may have its own extra field.
    final at = entry.offset;
    final data = ByteData.sublistView(bytes);
    if (at + 30 > bytes.length ||
        data.getUint32(at, Endian.little) != 0x04034b50) {
      throw ZipRefused('the zip is damaged');
    }
    final from =
        at +
        30 +
        data.getUint16(at + 26, Endian.little) +
        data.getUint16(at + 28, Endian.little);
    if (from + entry.compressedSize > bytes.length) {
      throw ZipRefused('the zip is damaged');
    }
    final packed = Uint8List.sublistView(
      bytes,
      from,
      from + entry.compressedSize,
    );
    final Uint8List? content = switch (entry.method) {
      0 => packed.length == entry.size ? Uint8List.fromList(packed) : null,
      8 => inflate(packed, entry.size),
      _ => throw ZipRefused('"$path" uses an unsupported compression'),
    };
    // A size that differs from the header means the header lied.
    if (content == null ||
        content.length != entry.size ||
        crc32(content) != entry.crc) {
      throw ZipRefused('"$path" does not match what the zip says it holds');
    }
    files.add((path: path, role: role, bytes: content));
  }
  return (files: files, issues: issues);
}
