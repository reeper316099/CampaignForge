/// One open campaign: the only code that writes campaign files.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../domain/campaign/campaign_model.dart';
import '../domain/campaign/image_check.dart';
import '../domain/campaign/index.dart';
import '../domain/campaign/links.dart';
import '../domain/campaign/provenance.dart';
import '../domain/format/entity_ref.dart';
import '../domain/format/front_matter.dart';
import '../domain/format/issue.dart';
import '../domain/format/slug.dart';
import '../domain/format/yaml_writer.dart';
import '../domain/importing/import_session.dart';
import '../domain/importing/plan.dart';
import '../domain/pack/entity_file.dart';
import '../domain/pack/pack_model.dart';
import 'backups.dart';
import 'campaign_files.dart';
import 'indexer.dart';
import 'network_block.dart';
import 'transaction.dart';
import 'watcher.dart';

part 'campaign_repo_imports.dart';
part 'campaign_repo_operations.dart';

const String _infoPath = 'campaign.yaml';
const String _provenancePath = '.forge/provenance.json';

/// An entity as read from disk. Pass [hash] back when saving.
class EntityDocument {
  /// Creates a document.
  const EntityDocument(this.parsed, this.hash);

  /// Front matter, body and problems.
  final ParsedEntity parsed;

  /// Hash of the file at the time of reading.
  final String hash;
}

/// What happened when saving. `sealed`, so callers must handle every case.
sealed class SaveResult {
  const SaveResult();
}

/// The file now holds the new content.
final class Saved extends SaveResult {
  /// Carries the new hash for the next save.
  const Saved(this.hash);

  /// Hash to pass to the next save.
  final String hash;
}

/// Someone else changed the file; nothing was written.
final class SaveConflict extends SaveResult {
  /// Carries what is on disk now.
  const SaveConflict(this.diskContent, this.diskHash);

  /// Current file text.
  final String diskContent;

  /// Its hash, to pass if the user chooses to overwrite.
  final String diskHash;
}

/// The file no longer exists; nothing was written.
final class SaveMissing extends SaveResult {
  /// Creates the result.
  const SaveMissing();
}

/// The content can't be saved.
final class SaveRefused extends SaveResult {
  /// Says why.
  const SaveRefused(this.reason);

  /// Explanation for the user.
  final String reason;
}

/// What happened when opening a folder.
sealed class OpenResult {
  const OpenResult();
}

/// The campaign is ready.
final class Opened extends OpenResult {
  /// Carries the repository.
  const Opened(this.repo);

  /// The open campaign.
  final CampaignRepo repo;
}

/// The folder can't be opened as a campaign.
final class OpenFailed extends OpenResult {
  /// Says why.
  const OpenFailed(this.issues);

  /// What was wrong.
  final List<Issue> issues;
}

/// The user cancelled while indexing.
final class OpenCancelled extends OpenResult {
  /// Creates the result.
  const OpenCancelled();
}

/// An open campaign with its index and provenance.
class CampaignRepo {
  CampaignRepo._(
    this.files,
    this.pack,
    this._info,
    this._infoHash,
    this._now,
    this._fault,
  ) : backups = Backups(files, now: _now);

  /// The folder.
  final CampaignFiles files;

  /// The system pack.
  final PackDefinition pack;

  /// Backups of this campaign.
  final Backups backups;

  final DateTime Function() _now;
  final FaultHook? _fault;
  CampaignInfo _info;
  String _infoHash;
  CampaignIndex _index = CampaignIndex();
  Map<EntityRef, ProvenanceRecord> _provenance = {};
  final StreamController<void> _changes = StreamController.broadcast();
  CampaignWatcher? _watcher;
  StreamSubscription<Set<String>>? _watching;
  Future<void> _queue = Future.value();

  /// Problems with the campaign as a whole.
  final List<Issue> notices = [];

  /// Contents of `campaign.yaml`.
  CampaignInfo get info => _info;

  /// The current index.
  CampaignIndex get index => _index;

  /// Fires after anything changes.
  Stream<void> get changes => _changes.stream;

  /// Creates a new campaign folder inside [parent] and opens it.
  static Future<CampaignRepo> create({
    required Directory parent,
    required PackDefinition pack,
    required String title,
    String description = '',
    DateTime Function()? now,
  }) async {
    final clock = now ?? DateTime.now;
    await parent.create(recursive: true);
    final taken = {
      await for (final entry in parent.list(followLinks: false))
        p.basename(entry.path).toLowerCase(),
    };
    final name = uniqueSlug(slugify(title), taken.contains);
    final files = CampaignFiles(p.join(parent.path, name));
    await Directory(files.root).create();
    for (final folder in ['entities', 'assets', '.forge']) {
      await files.directory(folder).create();
    }
    final info = CampaignInfo(
      id: newUuid(),
      title: title.trim(),
      packId: pack.id,
      packVersion: pack.version,
      created: clock().toUtc().toIso8601String(),
      description: description,
    );
    final yaml = writeCampaignYaml(info);
    await files.write(_infoPath, yaml);
    return CampaignRepo._(files, pack, info, contentHash(yaml), clock, null)
      .._addLongPathNotice();
  }

  /// Opens [folder]. [packFor] finds the pack named in `campaign.yaml`.
  static Future<OpenResult> open(
    String folder,
    PackDefinition? Function(String id) packFor, {
    DateTime Function()? now,
    FaultHook? fault,
    void Function(IndexProgress)? onProgress,
    CancelToken? cancel,
  }) async {
    OpenFailed fail(String code, String message) =>
        OpenFailed([Issue.error(code, message)]);
    final clock = now ?? DateTime.now;
    final files = CampaignFiles(folder);
    try {
      if (!await Directory(files.root).exists()) {
        return fail('open.missing', 'the folder was not found');
      }
      // Undo anything half done before reading a single file.
      final recovered = await recoverChanges(files, Backups(files, now: clock));
      final source = files.readSync(_infoPath);
      if (source == null) {
        return fail('open.not-campaign', 'there is no campaign.yaml here');
      }
      final (:info, :issues) = parseCampaignYaml(source);
      if (info == null) return OpenFailed(issues);
      final pack = packFor(info.packId);
      if (pack == null) {
        return fail(
          'open.pack',
          'this campaign needs the system pack "${info.packId}", which is not '
              'installed',
        );
      }
      final repo = CampaignRepo._(
        files,
        pack,
        info,
        contentHash(source),
        clock,
        fault,
      );
      repo.notices.addAll(recovered);
      if (info.packVersion > pack.version) {
        repo.notices.add(
          const Issue.warning(
            'open.pack-version',
            'this campaign was made with a newer version of its system pack',
          ),
        );
      }
      await repo._loadProvenance();
      final scan = await scanInBackground(
        files.root,
        pack,
        onProgress: onProgress,
        cancel: cancel,
      );
      if (scan == null) return const OpenCancelled();
      repo
        .._index = CampaignIndex(scan.entries, scan.broken)
        ..notices.addAll(scan.notices)
        .._addLongPathNotice();
      return Opened(repo);
    } on RefusedFile catch (e) {
      return fail('open.refused', '$e');
    } on FileSystemException catch (e) {
      return fail('open.io', e.message);
    }
  }

  /// Windows limits most paths to 260 characters.
  void _addLongPathNotice() {
    if (Platform.isWindows && files.root.length > 160) {
      notices.add(
        const Issue.warning(
          'open.long-path',
          'this folder path is long; Windows may fail to save some files. '
              'Consider moving the campaign closer to the drive root.',
        ),
      );
    }
  }

  Future<void> _loadProvenance() async {
    final source = files.readSync(_provenancePath);
    if (source == null) return;
    final records = decodeProvenance(source);
    if (records != null) {
      _provenance = records;
      return;
    }
    await files.write('$_provenancePath.damaged', source);
    notices.add(
      const Issue.warning(
        'open.provenance',
        'the provenance file was damaged, so AI labels are missing. A copy was '
            'saved as .forge/provenance.json.damaged',
      ),
    );
  }

  /// Runs writes one at a time so a check and its write can't interleave.
  Future<T> _locked<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  /// Where an entity of [ref] lives, or null for an unknown type.
  String? pathFor(EntityRef ref) {
    final type = pack.type(ref.type);
    return type == null ? null : 'entities/${type.plural}/${ref.slug}.md';
  }

  /// The label to show for an entity.
  Origin originOf(EntityRef ref) {
    final record = _provenance[ref];
    final entry = _index[ref];
    if (record == null) return Origin.human;
    return entry == null ? record.origin : record.effective(entry.contentHash);
  }

  /// The raw record, if any.
  ProvenanceRecord? provenanceOf(EntityRef ref) => _provenance[ref];

  /// Reads one entity fresh from disk, or null if it isn't there.
  EntityDocument? read(EntityRef ref) {
    final path = pathFor(ref);
    final content = path == null ? null : files.readSync(path);
    if (path == null || content == null) return null;
    return EntityDocument(
      parseEntity(pack: pack, path: path, content: content),
      contentHash(content),
    );
  }

  /// Updates the index for one path. Returns true if anything differed.
  bool _reindex(String path) {
    final before = _index.entries.where((e) => e.path == path).firstOrNull;
    final wasBroken = _index.broken.any((b) => b.path == path);
    final (:entry, :broken) = readEntityFile(files, pack, path);
    if (entry != null) {
      _index.put(entry);
      return before?.contentHash != entry.contentHash;
    }
    _index.removePath(path);
    if (broken != null) {
      _index.putBroken(broken);
      return true;
    }
    return before != null || wasBroken;
  }

  void _notify() {
    if (!_changes.isClosed) _changes.add(null);
  }

  Future<void> _saveProvenance() =>
      files.write(_provenancePath, encodeProvenance(_provenance));

  /// Re-reads files changed outside the app. Returns true if anything differed.
  Future<bool> refresh(Iterable<String> paths) => _locked(() async {
    var changed = false;
    // A big batch (say, a folder sync) is re-read off the UI thread instead.
    final batch = paths.length > 50 ? const ['entities', _infoPath] : paths;
    for (final path in batch) {
      if (path == _infoPath) {
        changed = _reloadInfo() || changed;
      } else if (path.endsWith('.md') && path.split('/').length == 3) {
        changed = _reindex(path) || changed;
      } else {
        // A folder was added, moved or removed.
        changed = await _rescan() || changed;
      }
    }
    if (changed) _notify();
    return changed;
  });

  /// Re-reads everything; used on window focus and by a Refresh button.
  Future<void> rescan() => _locked(() async {
    final infoChanged = _reloadInfo();
    if (await _rescan() || infoChanged) _notify();
  });

  Future<bool> _rescan() async {
    final scan = await scanInBackground(files.root, pack);
    if (scan == null) return false;
    Set<String> state(CampaignIndex index) => {
      for (final e in index.entries) '${e.path} ${e.contentHash}',
      for (final b in index.broken) '${b.path} broken',
    };
    final next = CampaignIndex(scan.entries, scan.broken);
    final before = state(_index);
    final after = state(next);
    _index = next;
    return before.length != after.length || !before.containsAll(after);
  }

  bool _reloadInfo() {
    final String? source;
    try {
      source = files.readSync(_infoPath);
    } on Exception {
      return false;
    }
    if (source == null || contentHash(source) == _infoHash) return false;
    final info = parseCampaignYaml(source).info;
    // A half-typed or foreign file is ignored until it makes sense.
    if (info == null || info.packId != _info.packId) return false;
    _info = info;
    _infoHash = contentHash(source);
    return true;
  }

  /// Starts watching for outside edits. Returns false if unavailable.
  Future<bool> watch() async {
    final watcher = CampaignWatcher(files.root);
    _watcher = watcher;
    _watching = watcher.batches.listen((paths) => unawaited(refresh(paths)));
    return watcher.start();
  }

  /// Stops watching and finishes pending writes.
  Future<void> close() async {
    await _watching?.cancel();
    await _watcher?.stop();
    await _queue;
    await _changes.close();
  }
}
