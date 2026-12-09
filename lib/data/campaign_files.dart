/// File access that stays inside one campaign folder and never follows links.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../domain/format/issue.dart';
import '../domain/format/paths.dart';
import 'atomic_write.dart';

/// Largest content file the app will read.
const int maxTextFileBytes = 1024 * 1024;

/// Limit for the app's own files in `.forge/`, which grow with the campaign.
const int maxAppFileBytes = 32 * 1024 * 1024;

/// A path or file the app refuses to touch.
class RefusedFile implements Exception {
  /// Says which file and why.
  RefusedFile(this.path, this.reason);

  /// Path inside the campaign.
  final String path;

  /// Explanation shown to the user.
  final String reason;

  @override
  String toString() => '$path: $reason';
}

/// One campaign folder. All paths are relative and `/`-separated.
class CampaignFiles {
  /// Wraps [root], which the user chose and may itself be a link.
  CampaignFiles(String root) : root = p.normalize(p.absolute(root));

  /// Absolute folder path.
  final String root;

  /// The absolute path for [relative], after safety checks.
  String resolve(String relative) {
    final full = resolveInside(root, relative);
    if (full == null) throw RefusedFile(relative, 'unsafe path');
    // A link anywhere on the way could lead outside the campaign.
    var current = root;
    for (final segment in relative.split('/')) {
      current = p.join(current, segment);
      if (FileSystemEntity.typeSync(current, followLinks: false) ==
          FileSystemEntityType.link) {
        throw RefusedFile(relative, 'is a symbolic link');
      }
    }
    return full;
  }

  /// The file at [relative].
  File file(String relative) => File(resolve(relative));

  /// True if a file is there.
  bool exists(String relative) => file(relative).existsSync();

  /// The text at [relative], or null if there is no file.
  String? readSync(String relative) {
    final target = file(relative);
    if (!target.existsSync()) return null;
    final limit = relative.startsWith('.forge/')
        ? maxAppFileBytes
        : maxTextFileBytes;
    if (target.lengthSync() > limit) {
      throw RefusedFile(
        relative,
        'is larger than ${limit ~/ (1024 * 1024)} MB',
      );
    }
    try {
      return utf8.decode(target.readAsBytesSync());
    } on FormatException {
      throw RefusedFile(relative, 'is not valid UTF-8');
    }
  }

  /// The bytes at [relative], or null if there is no file.
  Uint8List? readBytes(String relative, {required int limit}) {
    final target = file(relative);
    if (!target.existsSync()) return null;
    if (target.lengthSync() > limit) {
      throw RefusedFile(
        relative,
        'is larger than ${limit ~/ (1024 * 1024)} MB',
      );
    }
    return target.readAsBytesSync();
  }

  /// Atomically writes binary content.
  Future<void> writeBytes(String relative, List<int> bytes) =>
      atomicWriteBytes(file(relative), bytes);

  /// Atomically writes [content].
  Future<void> write(
    String relative,
    String content, {
    Future<void> Function()? beforeRename,
  }) => atomicWriteString(file(relative), content, beforeRename: beforeRename);

  /// Removes the file if present.
  Future<void> delete(String relative) async {
    final target = file(relative);
    if (await target.exists()) await target.delete();
  }

  /// The folder at [relative], after the same checks.
  Directory directory(String relative) => Directory(resolve(relative));

  /// Every `entities/<folder>/<name>.md`, plus notes about anything skipped.
  ({List<String> paths, List<Issue> skipped}) listEntities() {
    final paths = <String>[];
    final skipped = <Issue>[];
    final top = Directory(p.join(root, 'entities'));
    if (FileSystemEntity.typeSync(top.path, followLinks: false) !=
        FileSystemEntityType.directory) {
      return (paths: paths, skipped: skipped);
    }
    void skip(String path) => skipped.add(
      Issue.warning('file.symlink', '$path is a symbolic link and was skipped'),
    );
    for (final folder in top.listSync(followLinks: false)) {
      final folderName = p.basename(folder.path);
      if (folder is Link) skip('entities/$folderName');
      if (folder is! Directory) continue;
      for (final entry in folder.listSync(followLinks: false)) {
        final name = p.basename(entry.path);
        final relative = 'entities/$folderName/$name';
        // Hidden files include temp files and ".DS_Store".
        if (name.startsWith('.')) continue;
        if (entry is Link) skip(relative);
        if (entry is File && name.endsWith('.md')) paths.add(relative);
      }
    }
    paths.sort();
    return (paths: paths, skipped: skipped);
  }
}
