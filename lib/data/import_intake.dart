/// Receives zips and folders, and prepares any import for review. Nothing here
/// writes to a campaign.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../domain/format/entity_ref.dart';
import '../domain/format/issue.dart';
import '../domain/format/paths.dart';
import '../domain/format/yaml_subset.dart';
import '../domain/importing/import_session.dart';
import '../domain/importing/loose_files.dart';
import '../domain/importing/zip_safe.dart';
import '../domain/pack/pack_model.dart';
import 'campaign_files.dart';
import 'campaign_repo.dart';
import 'network_block.dart';

/// Unpacks raw deflate data a piece at a time and stops once past [cap].
Uint8List? inflateRaw(Uint8List compressed, int cap) {
  final filter = RawZLibFilter.inflateFilter(raw: true);
  final out = BytesBuilder(copy: false);
  const step = 16 * 1024;
  try {
    for (var at = 0; at < compressed.length; at += step) {
      final end = at + step < compressed.length ? at + step : compressed.length;
      filter.process(compressed, at, end);
      for (
        var chunk = filter.processed(flush: false);
        chunk != null;
        chunk = filter.processed(flush: false)
      ) {
        out.add(chunk);
        if (out.length > cap) return null;
      }
    }
    for (
      var chunk = filter.processed(end: true);
      chunk != null;
      chunk = filter.processed(end: true)
    ) {
      out.add(chunk);
      if (out.length > cap) return null;
    }
  } on FormatException {
    return null;
  }
  return out.takeBytes();
}

RawImport _refused(ImportSource source, String label, String reason) =>
    RawImport(
      source: source,
      label: label,
      files: const [],
      issues: [Issue.error('import.refused', reason)],
    );

RawImport _assemble(
  ImportSource source,
  String label,
  List<UnpackedFile> unpacked,
  List<Issue> issues,
  PackDefinition? pack,
) {
  final files = <RawFile>[];
  final images = <String, Uint8List>{};
  final input = StringBuffer();
  final taken = <String>{
    for (final f in unpacked)
      if (f.role == IntakeRole.entity) f.path.toLowerCase(),
  };
  for (final file in unpacked..sort((a, b) => a.path.compareTo(b.path))) {
    if (file.role == IntakeRole.image) {
      images[file.path] = file.bytes;
      continue;
    }
    try {
      final text = utf8.decode(file.bytes);
      var path = file.path;
      if (file.role == IntakeRole.loose) {
        final home = pack == null ? null : entityPathFor(pack, text);
        if (home == null) {
          issues.add(
            Issue.info(
              'import.loose',
              'ignored "${file.path}": its header has no known type and id',
            ),
          );
          continue;
        }
        if (!taken.add(home.toLowerCase())) {
          issues.add(
            Issue.error(
              'import.loose-duplicate',
              'skipped "${file.path}": "$home" is already in this import',
            ),
          );
          continue;
        }
        issues.add(
          Issue.info('import.loose', 'filed "${file.path}" as "$home"'),
        );
        path = home;
      }
      files.add(RawFile(path, text));
      input.write(
        '=====FORGE FILE: $path=====\n${text.trimRight()}\n'
        '=====END FORGE FILE=====\n\n',
      );
    } on FormatException {
      files.add(
        RawFile(
          file.path,
          null,
          issues: const [Issue.error('text.utf8', 'is not valid UTF-8')],
        ),
      );
    }
  }
  return RawImport(
    source: source,
    label: label,
    files: files,
    images: images,
    issues: issues,
    input: input.toString(),
  );
}

/// Reads a zip file. Runs on the calling isolate; see [readZipInBackground].
RawImport readZipImport(
  String path, {
  IntakeLimits limits = const IntakeLimits(),
  void Function(int done, int total)? onProgress,
  PackDefinition? pack,
}) {
  final label = p.basename(path);
  try {
    final file = File(path);
    if (file.lengthSync() > limits.totalBytes) {
      return _refused(ImportSource.zip, label, 'the zip is larger than 200 MB');
    }
    final (:files, :issues) = unpackZip(
      file.readAsBytesSync(),
      inflate: inflateRaw,
      limits: limits,
      onProgress: onProgress,
    );
    return _assemble(ImportSource.zip, label, files, issues, pack);
  } on ZipRefused catch (e) {
    return _refused(ImportSource.zip, label, e.reason);
  } on FileSystemException catch (e) {
    return _refused(ImportSource.zip, label, e.message);
  }
}

/// Reads a folder, never following links, with the same limits as a zip.
RawImport readFolderImport(
  String path, {
  IntakeLimits limits = const IntakeLimits(),
  PackDefinition? pack,
}) {
  final label = p.basename(path);
  RawImport refuse(String why) => _refused(ImportSource.folder, label, why);
  try {
    final issues = <Issue>[];
    final found = <String, File>{};
    var count = 0;
    final pending = [Directory(path)];
    while (pending.isNotEmpty) {
      for (final entry in pending.removeLast().listSync(followLinks: false)) {
        final relative = p.posix.joinAll(
          p.split(p.relative(entry.path, from: path)),
        );
        if (isClutter(relative)) continue;
        if (++count > limits.entries) {
          return refuse('the folder has more than ${limits.entries} entries');
        }
        switch (entry) {
          case Link():
            issues.add(
              Issue.warning(
                'folder.symlink',
                'skipped "$relative": it is a symbolic link',
              ),
            );
          case Directory():
            // The app's own folder is never looked into.
            if (relative != '.forge') pending.add(entry);
          case File():
            found[relative] = entry;
        }
      }
    }
    final unpacked = <UnpackedFile>[];
    var total = 0;
    for (final relative in found.keys.toList()..sort()) {
      final check = checkRelativePath(relative);
      if (check is UnsafePath) {
        issues.add(
          Issue.error('folder.path', 'rejected "$relative": ${check.reason}'),
        );
        continue;
      }
      final (:role, :why) = classifyPath(relative);
      if (role == IntakeRole.ignored) {
        issues.add(Issue.info('folder.ignored', 'ignored "$relative": $why'));
        continue;
      }
      final file = found[relative];
      if (file == null) continue;
      final size = file.lengthSync();
      final cap = role == IntakeRole.image
          ? limits.imageBytes
          : limits.textBytes;
      if (size > cap) {
        issues.add(
          Issue.error(
            'folder.large',
            'skipped "$relative": larger than ${cap ~/ (1024 * 1024)} MB',
          ),
        );
        continue;
      }
      total += size;
      if (total > limits.totalBytes) {
        return refuse('the folder holds more than 200 MB to import');
      }
      unpacked.add((path: relative, role: role, bytes: file.readAsBytesSync()));
    }
    return _assemble(ImportSource.folder, label, unpacked, issues, pack);
  } on FileSystemException catch (e) {
    return refuse(e.message);
  }
}

/// Top-level closure builders, so only sendable values are captured.
RawImport Function(void Function(({int done, int total}))) _zipTask(
  String path,
  PackDefinition? pack,
) =>
    (report) => readZipImport(
      path,
      pack: pack,
      onProgress: (done, total) {
        if (done % 50 == 0 || done == total) {
          report((done: done, total: total));
        }
      },
    );

/// [readZipImport] off the UI thread. Returns null if cancelled.
Future<RawImport?> readZipInBackground(
  String path, {
  PackDefinition? pack,
  void Function(({int done, int total}))? onProgress,
  CancelToken? cancel,
}) => runBlockedWorker(
  _zipTask(path, pack),
  onProgress: onProgress,
  cancel: cancel,
);

RawImport Function(void Function(Object?)) _folderTask(
  String path,
  PackDefinition? pack,
) =>
    (_) => readFolderImport(path, pack: pack);

/// [readFolderImport] off the UI thread. Returns null if cancelled.
Future<RawImport?> readFolderInBackground(
  String path, {
  PackDefinition? pack,
  CancelToken? cancel,
}) => runBlockedWorker(_folderTask(path, pack), cancel: cancel);

/// The campaign's own watchlist if it has a readable one, else the pack's.
List<String> watchlistFor(CampaignFiles files, PackDefinition pack) {
  try {
    final source = files.readSync('.forge/ip-watchlist.yaml');
    if (source == null) return pack.watchlist;
    if (parseYamlSubset(source.replaceAll('\r\n', '\n')) case YamlOk(
      :final data,
    )) {
      if (data['names'] case final List<Object?> names) {
        return names.whereType<String>().toList();
      }
    }
  } on RefusedFile {
    return pack.watchlist;
  }
  return pack.watchlist;
}

/// What is at each entity path the import wants, found case-insensitively.
Map<String, ExistingFile> _existing(CampaignRepo repo, RawImport raw) {
  final wanted = {for (final f in raw.files) f.path.toLowerCase()};
  final found = <String, ExistingFile>{};
  for (final path in repo.files.listEntities().paths) {
    if (!wanted.contains(path.toLowerCase())) continue;
    String? content;
    try {
      content = repo.files.readSync(path);
    } on RefusedFile {
      content = null;
    }
    found[path.toLowerCase()] = ExistingFile(path, content);
  }
  return found;
}

ImportSession Function() _sessionTask(
  PackDefinition pack,
  RawImport raw,
  Map<String, ExistingFile> existing,
  Set<EntityRef> refs,
  Set<String> assets,
  List<String> watchlist,
) =>
    () => buildSession(
      pack: pack,
      raw: raw,
      existing: existing,
      existingRefs: refs,
      existingAssets: assets,
      watchlist: watchlist,
    );

/// Checks [raw] against the open campaign, off the UI thread.
Future<ImportSession> prepareImport(CampaignRepo repo, RawImport raw) {
  final assets = <String>{};
  final folder = repo.files.directory('assets');
  if (folder.existsSync()) {
    for (final entry in folder.listSync(recursive: true, followLinks: false)) {
      if (entry is File) {
        assets.add(
          p.posix.joinAll(
            p.split(p.relative(entry.path, from: repo.files.root)),
          ),
        );
      }
    }
  }
  return runBlockedIsolate(
    _sessionTask(
      repo.pack,
      raw,
      _existing(repo, raw),
      {for (final e in repo.index.entries) e.ref},
      assets,
      watchlistFor(repo.files, repo.pack),
    ),
  );
}
