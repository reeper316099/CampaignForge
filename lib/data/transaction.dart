/// Changing several files so that either all of them change or none do.
///
/// Filesystems can't do this by themselves. The app backs the files up, notes
/// what it is about to do, does it, and removes the note. A note still there at
/// the next open means a crash, and the backup is put back.
library;

import 'dart:convert';

import '../domain/campaign/provenance.dart';
import '../domain/format/issue.dart';
import 'backups.dart';
import 'campaign_files.dart';

const String _journal = '.forge/pending.json';

/// Called before each file is written; tests throw here to simulate failure.
typedef FaultHook = Future<void> Function(String path);

/// Applies [changes] (path to new content, or null to delete) and returns the
/// id of the backup taken first.
Future<String> applyChanges(
  CampaignFiles files,
  Backups backups,
  String reason,
  Map<String, String?> changes, {
  FaultHook? fault,
  bool rollBackOnError = true,
}) async {
  final id = await backups.create(reason, changes.keys);
  await files.write(
    _journal,
    jsonEncode({
      'backup': id,
      'after': {
        for (final e in changes.entries)
          e.key: e.value == null ? null : contentHash(e.value ?? ''),
      },
    }),
  );
  try {
    // Write everything before deleting anything.
    final ordered = [
      ...changes.entries.where((e) => e.value != null),
      ...changes.entries.where((e) => e.value == null),
    ];
    for (final MapEntry(key: path, value: content) in ordered) {
      await fault?.call(path);
      if (content == null) {
        await files.delete(path);
      } else {
        await files.write(path, content);
      }
    }
  } catch (_) {
    // `rollBackOnError: false` lets tests act like the process died here.
    if (rollBackOnError) {
      await backups.restore(id, changes.keys);
      await files.delete(_journal);
    }
    rethrow;
  }
  await files.delete(_journal);
  await backups.prune();
  return id;
}

/// Undoes a change that was interrupted. Files someone has edited since are
/// left alone and reported.
Future<List<Issue>> recoverChanges(CampaignFiles files, Backups backups) async {
  final source = files.readSync(_journal);
  if (source == null) return const [];
  Object? json;
  try {
    json = jsonDecode(source);
  } on FormatException {
    json = null;
  }
  final issues = <Issue>[];
  if (json
      case {
        'backup': final String id,
        'after': final Map<String, Object?> after,
      }
      when backups.info(id) != null) {
    final restore = <String>[];
    for (final MapEntry(key: path, value: planned) in after.entries) {
      final current = files.readSync(path);
      final before = backups.read(id, path);
      final currentHash = current == null ? null : contentHash(current);
      final beforeHash = before == null ? null : contentHash(before);
      if (currentHash == beforeHash) continue;
      if (currentHash == planned) {
        restore.add(path);
      } else {
        issues.add(
          Issue.warning(
            'recovery.kept',
            '$path changed after an interrupted operation; it was not '
                'restored. The earlier copy is in .forge/backups/$id/',
          ),
        );
      }
    }
    await backups.restore(id, restore);
    issues.add(
      const Issue.warning(
        'recovery.done',
        'an interrupted operation was undone',
      ),
    );
  } else {
    issues.add(
      const Issue.warning(
        'recovery.failed',
        'an operation was interrupted and could not be undone automatically; '
            'check .forge/backups/',
      ),
    );
  }
  await files.delete(_journal);
  return issues;
}
