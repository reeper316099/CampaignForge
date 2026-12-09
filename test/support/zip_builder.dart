/// Writes zip files byte by byte, so tests can make ones that lie.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:campaign_forge/domain/importing/zip_safe.dart';

/// One entry to write; the optional values override the truthful ones.
class ZipItem {
  /// Creates an entry.
  ZipItem(
    this.name,
    List<int> content, {
    this.deflate = true,
    this.symlink = false,
    this.encrypted = false,
    this.declaredSize,
  }) : content = Uint8List.fromList(content);

  /// Entry for a text file.
  ZipItem.text(
    String name,
    String text, {
    bool symlink = false,
    bool encrypted = false,
  }) : this(name, utf8.encode(text), symlink: symlink, encrypted: encrypted);

  final String name;
  final Uint8List content;
  final bool deflate;
  final bool symlink;
  final bool encrypted;
  final int? declaredSize;
}

/// The bytes of a zip holding [items].
Uint8List buildZip(List<ZipItem> items) {
  final out = BytesBuilder();
  final directory = BytesBuilder();
  List<int> le(int value, int bytes) => [
    for (var i = 0; i < bytes; i++) (value >> (8 * i)) & 0xff,
  ];
  for (final item in items) {
    final name = utf8.encode(item.name);
    final packed = item.deflate
        ? ZLibCodec(raw: true).encode(item.content)
        : item.content;
    final offset = out.length;
    final shared = [
      ...le(item.encrypted ? 1 : 0, 2),
      ...le(item.deflate ? 8 : 0, 2),
      ...le(0, 4),
      ...le(crc32(item.content), 4),
      ...le(packed.length, 4),
      ...le(item.declaredSize ?? item.content.length, 4),
      ...le(name.length, 2),
      ...le(0, 2),
    ];
    out
      ..add([...le(0x04034b50, 4), ...le(20, 2), ...shared])
      ..add(name)
      ..add(packed);
    directory
      ..add([
        ...le(0x02014b50, 4),
        ...le(0x0314, 2), // made on Unix
        ...le(20, 2),
        ...shared,
        ...le(0, 2), // comment
        ...le(0, 2), // disk
        ...le(0, 2), // internal attributes
        ...le((item.symlink ? 0xa1ff : 0x81a4) << 16, 4),
        ...le(offset, 4),
      ])
      ..add(name);
  }
  final start = out.length;
  final size = directory.length;
  out
    ..add(directory.takeBytes())
    ..add([
      ...le(0x06054b50, 4),
      ...le(0, 4),
      ...le(items.length, 2),
      ...le(items.length, 2),
      ...le(size, 4),
      ...le(start, 4),
      ...le(0, 2),
    ]);
  return out.takeBytes();
}
