/// Crash-safe file writing.
library;

import 'dart:io';

import 'package:path/path.dart' as p;

int _counter = 0;

/// Replaces [target] with [contents] so readers see the old file or the new
/// one, never half of each.
///
/// Writes a temp file in the same folder, flushes it to disk, then renames it
/// over the target. [beforeRename] exists so tests can simulate a crash.
Future<void> atomicWriteString(
  File target,
  String contents, {
  Future<void> Function()? beforeRename,
}) => _atomically(
  target,
  (temp) => temp.writeAsString(contents, flush: true),
  beforeRename,
);

/// [atomicWriteString] for binary files such as images.
Future<void> atomicWriteBytes(File target, List<int> bytes) =>
    _atomically(target, (temp) => temp.writeAsBytes(bytes, flush: true), null);

Future<void> _atomically(
  File target,
  Future<File> Function(File temp) write,
  Future<void> Function()? beforeRename,
) async {
  await target.parent.create(recursive: true);
  final temp = File(
    p.join(
      target.parent.path,
      '.${p.basename(target.path)}.$pid.${_counter++}.tmp',
    ),
  );
  try {
    await write(temp);
    await beforeRename?.call();
    await temp.rename(target.path);
  } finally {
    // After a successful rename the temp path no longer exists.
    if (await temp.exists()) await temp.delete();
  }
}
