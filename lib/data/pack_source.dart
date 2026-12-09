/// Finds system packs: the built-in ones and any the user added.
library;

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../domain/format/issue.dart';
import '../domain/pack/pack_loader.dart';
import '../domain/pack/pack_model.dart';

const int _maxPackFiles = 200;
const int _maxPackFileBytes = 256 * 1024;

/// One pack that was found, valid or not.
class PackInfo {
  /// Creates the record.
  const PackInfo({
    required this.folder,
    required this.builtIn,
    this.pack,
    this.problems = const [],
  });

  /// Folder name, used to describe a broken pack.
  final String folder;

  /// Shipped with the app.
  final bool builtIn;

  /// The loaded pack, or null if invalid.
  final PackDefinition? pack;

  /// Errors if invalid, otherwise warnings.
  final List<Issue> problems;
}

/// Turns file contents into a [PackInfo].
PackInfo _load(String folder, Map<String, String> files, bool builtIn) =>
    switch (loadPack(files)) {
      PackLoaded(:final pack, :final warnings) => PackInfo(
        folder: folder,
        builtIn: builtIn,
        pack: pack,
        problems: warnings,
      ),
      PackRejected(:final errors) => PackInfo(
        folder: folder,
        builtIn: builtIn,
        problems: errors,
      ),
    };

/// The packs shipped inside the app.
Future<List<PackInfo>> loadBuiltInPacks(AssetBundle bundle) async {
  const prefix = 'assets/packs/';
  final manifest = await AssetManifest.loadFromAssetBundle(bundle);
  final folders = <String, Map<String, String>>{};
  for (final asset in manifest.listAssets()) {
    if (!asset.startsWith(prefix)) continue;
    final parts = asset.substring(prefix.length).split('/');
    (folders[parts.first] ??= {})[parts.skip(1).join('/')] = await bundle
        .loadString(asset);
  }
  return [
    for (final folder in folders.keys.toList()..sort())
      _load(folder, folders[folder] ?? const {}, true),
  ];
}

/// Reads one user pack folder, with caps and without following links.
PackInfo _readUserPack(Directory folder) {
  final name = p.basename(folder.path);
  PackInfo broken(String message) => PackInfo(
    folder: name,
    builtIn: false,
    problems: [Issue.error('pack.read', message)],
  );
  try {
    final files = <String, String>{};
    for (final entry in folder.listSync(recursive: true, followLinks: false)) {
      if (entry is Link) return broken('packs cannot contain symbolic links');
      if (entry is! File || p.basename(entry.path).startsWith('.')) continue;
      if (files.length >= _maxPackFiles) return broken('too many files');
      if (entry.lengthSync() > _maxPackFileBytes) {
        return broken('a file is larger than 256 KB');
      }
      final extension = p.extension(entry.path);
      if (!const ['.yaml', '.md'].contains(extension)) continue;
      files[p.posix.joinAll(
        p.split(p.relative(entry.path, from: folder.path)),
      )] = entry
          .readAsStringSync();
    }
    return _load(name, files, false);
  } on FileSystemException catch (e) {
    return broken(e.message);
  } on FormatException {
    return broken('a file is not valid UTF-8');
  }
}

/// Built-in packs plus those in [userFolder]. A user pack can't take the id of
/// a built-in one.
Future<List<PackInfo>> loadAllPacks(
  AssetBundle bundle,
  Directory userFolder,
) async {
  final packs = await loadBuiltInPacks(bundle);
  if (!userFolder.existsSync()) return packs;
  final taken = {for (final info in packs) ?info.pack?.id};
  final folders = userFolder
      .listSync(followLinks: false)
      .whereType<Directory>();
  for (final folder
      in folders.toList()..sort((a, b) => a.path.compareTo(b.path))) {
    var info = _readUserPack(folder);
    final id = info.pack?.id;
    if (id != null && !taken.add(id)) {
      info = PackInfo(
        folder: info.folder,
        builtIn: false,
        problems: [Issue.error('pack.duplicate', 'the id "$id" is taken')],
      );
    }
    packs.add(info);
  }
  return packs;
}
