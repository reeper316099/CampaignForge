/// Copies of files taken before risky writes, in `.forge/backups/`.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'campaign_files.dart';

/// How many backups are kept.
const int keptBackups = 20;

const String _folder = '.forge/backups';

/// A file name safe time stamp that sorts in time order.
String timeStamp(DateTime time) =>
    time.toUtc().toIso8601String().replaceAll(RegExp('[-:.]'), '');

/// One stored backup.
typedef BackupInfo = ({String id, List<String> saved, List<String> absent});

/// Creates, restores and prunes backups.
class Backups {
  /// Works inside [files].
  Backups(this.files, {DateTime Function()? now}) : now = now ?? DateTime.now;

  /// The campaign folder.
  final CampaignFiles files;

  /// Clock, replaceable in tests.
  final DateTime Function() now;

  /// Copies [paths] as they are now and returns the backup id. Paths with no
  /// file are remembered so restoring can remove them again.
  Future<String> create(String reason, Iterable<String> paths) async {
    final base = '${timeStamp(now())}-$reason';
    var id = base;
    for (var n = 2; files.directory('$_folder/$id').existsSync(); n++) {
      id = '$base-$n';
    }
    final saved = <String>[];
    final absent = <String>[];
    for (final path in paths) {
      final source = files.file(path);
      if (!source.existsSync()) {
        absent.add(path);
        continue;
      }
      final copy = files.file('$_folder/$id/files/$path');
      await copy.parent.create(recursive: true);
      await source.copy(copy.path);
      saved.add(path);
    }
    await files.write(
      '$_folder/$id/manifest.json',
      jsonEncode({'saved': saved, 'absent': absent}),
    );
    return id;
  }

  /// The manifest of [id], or null if missing or damaged.
  BackupInfo? info(String id) {
    try {
      final json = jsonDecode(
        files.readSync('$_folder/$id/manifest.json') ?? '',
      );
      if (json case {
        'saved': final List<Object?> saved,
        'absent': final List<Object?> absent,
      }) {
        return (
          id: id,
          saved: saved.whereType<String>().toList(),
          absent: absent.whereType<String>().toList(),
        );
      }
    } on FormatException {
      return null;
    }
    return null;
  }

  /// All backup ids, oldest first.
  List<String> list() {
    final folder = files.directory(_folder);
    if (!folder.existsSync()) return const [];
    return [
      for (final entry in folder.listSync(followLinks: false))
        if (entry is Directory) p.basename(entry.path),
    ]..sort();
  }

  /// The stored copy of [path] in backup [id], or null.
  String? read(String id, String path) =>
      files.readSync('$_folder/$id/files/$path');

  /// Puts [paths] back as they were in backup [id].
  Future<void> restore(String id, Iterable<String> paths) async {
    final backup = info(id);
    if (backup == null) throw RefusedFile('$_folder/$id', 'backup is damaged');
    for (final path in paths) {
      if (backup.absent.contains(path)) {
        await files.delete(path);
      } else if (backup.saved.contains(path)) {
        final copy = files.file('$_folder/$id/files/$path');
        final target = files.file(path);
        await target.parent.create(recursive: true);
        // Copy beside the target, then rename, so a crash can't half-write it.
        final temp = await copy.copy('${target.path}.restore.tmp');
        await temp.rename(target.path);
      }
    }
  }

  /// Deletes all but the newest [keptBackups].
  Future<void> prune() async {
    final ids = list();
    for (var i = 0; i < ids.length - keptBackups; i++) {
      await files.directory('$_folder/${ids[i]}').delete(recursive: true);
    }
  }
}
