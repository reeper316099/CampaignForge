/// Loads the real pack folders from disk for tests.
library;

import 'dart:io';

import 'package:campaign_forge/domain/pack/pack_loader.dart';
import 'package:campaign_forge/domain/pack/pack_model.dart';
import 'package:path/path.dart' as p;

/// Reads every file of `assets/packs/<id>` keyed by `/`-separated path.
Map<String, String> readPackFiles(String id) {
  final root = p.join('assets', 'packs', id);
  return {
    for (final entity in Directory(root).listSync(recursive: true))
      if (entity is File)
        p.posix.joinAll(p.split(p.relative(entity.path, from: root))): entity
            .readAsStringSync(),
  };
}

/// Loads a shipped pack, failing loudly if it is broken.
PackDefinition shippedPack(String id) => switch (loadPack(readPackFiles(id))) {
  PackLoaded(:final pack) => pack,
  PackRejected(:final errors) => throw StateError('$id: ${errors.join('\n')}'),
};
