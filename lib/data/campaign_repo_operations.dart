// A "part" shares private members with campaign_repo.dart; it only splits a
// long file.
part of 'campaign_repo.dart';

const String _trashFolder = '.forge/trash';
const String _pinsPath = '.forge/pins.json';

/// One deleted entity that can be restored.
typedef TrashItem = ({
  String id,
  EntityRef ref,
  String path,
  DateTime deletedAt,
});

/// What a change to many entities did.
typedef BulkResult = ({List<EntityRef> changed, List<EntityRef> skipped});

/// What happened when changing an id.
sealed class RenameResult {
  const RenameResult();
}

/// The id changed and references were updated.
final class Renamed extends RenameResult {
  /// Describes what changed.
  const Renamed(this.ref, this.updated, this.unreadable);

  /// The new ref.
  final EntityRef ref;

  /// Other files whose references were rewritten.
  final List<String> updated;

  /// Files that couldn't be read but mention the old ref.
  final List<String> unreadable;
}

/// Nothing was changed.
final class RenameRefused extends RenameResult {
  /// Says why.
  const RenameRefused(this.reason);

  /// Explanation for the user.
  final String reason;
}

/// Everything that edits a campaign.
extension CampaignOperations on CampaignRepo {
  /// Creates an empty entity written by the user.
  Future<EntityRef> createEntity(String typeKey, String name) =>
      _locked(() async {
        final type = pack.type(typeKey);
        if (type == null) throw ArgumentError.value(typeKey, 'typeKey');
        final folder = files.directory('entities/${type.plural}');
        await folder.create(recursive: true);
        final taken = {
          await for (final entry in folder.list(followLinks: false))
            p.basenameWithoutExtension(entry.path).toLowerCase(),
        };
        final slug = uniqueSlug(slugify(name), taken.contains);
        final ref = EntityRef(type.key, slug);
        final path = 'entities/${type.plural}/$slug.md';
        await files.write(
          path,
          serializeEntity(type, {
            'forge': 1,
            'type': type.key,
            'id': slug,
            'name': name.trim(),
            'tags': <Object?>[],
            'visibility': 'dm',
            for (final field in type.fields)
              if (field.defaultValue != null) field.key: field.defaultValue,
          }, ''),
        );
        _provenance[ref] = ProvenanceRecord.human(_now());
        await _saveProvenance();
        _reindex(path);
        _notify();
        return ref;
      });

  /// Creates the placeholder for a link that points at nothing. Returns false
  /// if the type is unknown or something already has that id.
  Future<bool> createStub(EntityRef ref) => _locked(() async {
    final type = pack.type(ref.type);
    final path = pathFor(ref);
    if (type == null || path == null || !isValidSlug(ref.slug)) return false;
    if (files.exists(path)) return false;
    final words = ref.slug.split('-');
    final name = [
      for (final w in words) '${w[0].toUpperCase()}${w.substring(1)}',
    ].join(' ');
    await files.write(
      path,
      serializeEntity(type, {
        'forge': 1,
        'type': type.key,
        'id': ref.slug,
        'name': name,
        'summary': 'Stub created for missing link',
        'tags': ['stub'],
        'visibility': 'dm',
      }, ''),
    );
    _provenance[ref] = ProvenanceRecord.human(_now());
    await _saveProvenance();
    _reindex(path);
    _notify();
    return true;
  });

  /// Entries the user pinned to the top of lists.
  Set<EntityRef> get pins {
    try {
      final json = jsonDecode(files.readSync(_pinsPath) ?? '[]');
      return {
        if (json is List<Object?>)
          for (final item in json.whereType<String>())
            ?EntityRef.tryParse(item),
      };
    } on FormatException {
      return {};
    } on RefusedFile {
      return {};
    }
  }

  /// Pins or unpins an entry.
  Future<void> setPinned(EntityRef ref, {required bool pinned}) =>
      _locked(() async {
        final next = {...pins.where((r) => r != ref), if (pinned) ref};
        await files.write(
          _pinsPath,
          jsonEncode([for (final r in next) '$r']..sort()),
        );
        _notify();
      });

  /// Saves edits, but only if the file is still what the editor loaded.
  Future<SaveResult> save(
    EntityRef ref,
    Map<String, Object?> data,
    String body, {
    required String baseHash,
  }) => _locked(() async {
    final type = pack.type(ref.type);
    final path = pathFor(ref);
    if (type == null || path == null) return const SaveRefused('unknown type');
    if (data['id'] != ref.slug || data['type'] != ref.type) {
      return const SaveRefused('the id and type cannot change in a save');
    }
    if (body.length > maxBodyLength) {
      return const SaveRefused('the body is over 500 KB');
    }
    final String? disk;
    try {
      disk = files.readSync(path);
    } on RefusedFile catch (e) {
      return SaveRefused(e.reason);
    }
    if (disk == null) return const SaveMissing();
    final diskHash = contentHash(disk);
    if (diskHash != baseHash) return SaveConflict(disk, diskHash);
    final content = serializeEntity(type, data, body);
    final hash = contentHash(content);
    if (hash == diskHash) return Saved(hash);
    await files.write(path, content);
    final record = _provenance[ref];
    if (record != null) {
      _provenance[ref] = record.edited(_now());
      await _saveProvenance();
    }
    _reindex(path);
    _notify();
    return Saved(hash);
  });

  /// Saves `campaign.yaml`. Returns false if it changed on disk meanwhile.
  Future<bool> saveInfo(CampaignInfo next) => _locked(() async {
    final disk = files.readSync(_infoPath);
    if (disk == null || contentHash(disk) != _infoHash) return false;
    final yaml = writeCampaignYaml(next);
    await files.write(_infoPath, yaml);
    _info = next;
    _infoHash = contentHash(yaml);
    _notify();
    return true;
  });

  /// Marks AI items as read by the user.
  Future<void> markReviewed(Iterable<EntityRef> refs) => _locked(() async {
    for (final ref in refs) {
      final record = _provenance[ref];
      if (record != null) _provenance[ref] = record.reviewed(_now());
    }
    await _saveProvenance();
    _notify();
  });

  /// Adds and removes tags on many entities, after a backup.
  Future<BulkResult> editTags(
    Iterable<EntityRef> refs, {
    Set<String> add = const {},
    Set<String> remove = const {},
  }) => _bulk('tags', refs, (data) {
    final tags = switch (data['tags']) {
      final List<Object?> l => l.whereType<String>().toList(),
      _ => <String>[],
    };
    final next = [
      ...tags.where((t) => !remove.contains(t)),
      ...add.where((t) => !tags.contains(t)),
    ];
    return {...data, 'tags': next};
  });

  /// Sets who can see many entities, after a backup.
  Future<BulkResult> setVisibility(
    Iterable<EntityRef> refs, {
    required bool playersCanSee,
  }) => _bulk(
    'visibility',
    refs,
    (data) => {...data, 'visibility': playersCanSee ? 'players' : 'dm'},
  );

  Future<BulkResult> _bulk(
    String reason,
    Iterable<EntityRef> refs,
    Map<String, Object?> Function(Map<String, Object?> data) edit,
  ) => _locked(() async {
    final changes = <String, String?>{};
    final changed = <EntityRef>[];
    final skipped = <EntityRef>[];
    for (final ref in refs) {
      EntityDocument? document;
      try {
        document = read(ref);
      } on RefusedFile {
        document = null;
      }
      final data = document?.parsed.data;
      final type = pack.type(ref.type);
      final path = pathFor(ref);
      if (document == null || data == null || type == null || path == null) {
        skipped.add(ref);
        continue;
      }
      final next = edit(data);
      if (writeYaml(next) == writeYaml(data)) continue;
      changes[path] = serializeEntity(type, next, document.parsed.body);
      changed.add(ref);
      final record = _provenance[ref];
      if (record != null) _provenance[ref] = record.edited(_now());
    }
    if (changes.isNotEmpty) {
      await _apply(reason, changes);
    }
    return (changed: changed, skipped: skipped);
  });

  /// Writes [changes] plus provenance as one unit, then re-indexes.
  Future<void> _apply(String reason, Map<String, String?> changes) async {
    final saved = files.readSync(_provenancePath);
    try {
      await applyChanges(files, backups, reason, {
        ...changes,
        _provenancePath: encodeProvenance(_provenance),
      }, fault: _fault);
    } catch (_) {
      // The files were rolled back, so roll memory back too.
      _provenance = decodeProvenance(saved ?? '{}') ?? {};
      rethrow;
    } finally {
      changes.keys.where((k) => k.startsWith('entities/')).forEach(_reindex);
      _notify();
    }
  }

  /// Moves entities to the trash, after a backup.
  Future<void> moveToTrash(Iterable<EntityRef> refs) => _locked(() async {
    final changes = <String, String?>{};
    final stamp = timeStamp(_now());
    for (final ref in refs) {
      final path = pathFor(ref);
      final content = path == null ? null : files.readSync(path);
      if (path == null || content == null) continue;
      var id = '$stamp-${ref.type}-${ref.slug}';
      for (var n = 2; files.directory('$_trashFolder/$id').existsSync(); n++) {
        id = '$stamp-${ref.type}-${ref.slug}-$n';
      }
      changes['$_trashFolder/$id/entity.md'] = content;
      changes['$_trashFolder/$id/item.json'] = jsonEncode({
        'ref': '$ref',
        'path': path,
        'deletedAt': _now().toUtc().toIso8601String(),
        'provenance': ?_provenance.remove(ref)?.toJson(),
      });
      changes[path] = null;
    }
    if (changes.isNotEmpty) await _apply('trash', changes);
  });

  Map<String, Object?>? _trashJson(String id) {
    try {
      final json = jsonDecode(
        files.readSync('$_trashFolder/$id/item.json') ?? '',
      );
      return json is Map<String, Object?> ? json : null;
    } on FormatException {
      return null;
    }
  }

  /// Everything in the trash, newest first.
  List<TrashItem> listTrash() {
    final folder = files.directory(_trashFolder);
    if (!folder.existsSync()) return const [];
    final items = <TrashItem>[];
    for (final entry in folder.listSync(followLinks: false)) {
      final id = p.basename(entry.path);
      if (entry is! Directory) continue;
      if (_trashJson(id) case {
        'ref': final String text,
        'deletedAt': final String time,
      }) {
        final ref = EntityRef.tryParse(text);
        final path = ref == null ? null : pathFor(ref);
        final deletedAt = DateTime.tryParse(time);
        if (ref != null && path != null && deletedAt != null) {
          items.add((id: id, ref: ref, path: path, deletedAt: deletedAt));
        }
      }
    }
    return items..sort((a, b) => b.id.compareTo(a.id));
  }

  /// Puts an item back. Returns false if something now has its place.
  Future<bool> restoreFromTrash(String id) => _locked(() async {
    final item = listTrash().where((i) => i.id == id).firstOrNull;
    if (item == null || files.exists(item.path)) return false;
    final content = files.readSync('$_trashFolder/$id/entity.md');
    if (content == null) return false;
    final record = ProvenanceRecord.fromJson(_trashJson(id)?['provenance']);
    if (record != null) _provenance[item.ref] = record;
    await _apply('restore', {
      item.path: content,
      '$_trashFolder/$id/entity.md': null,
      '$_trashFolder/$id/item.json': null,
    });
    await files.directory('$_trashFolder/$id').delete(recursive: true);
    return true;
  });

  /// Permanently deletes the trash. The UI must confirm first.
  Future<void> emptyTrash() => _locked(() async {
    final folder = files.directory(_trashFolder);
    if (await folder.exists()) await folder.delete(recursive: true);
    _notify();
  });

  /// Changes an id and every reference to it, or changes nothing.
  Future<RenameResult> rename(EntityRef from, String newSlug) => _locked(
    () async {
      if (!isValidSlug(newSlug)) {
        return const RenameRefused('ids are lowercase words joined by hyphens');
      }
      final type = pack.type(from.type);
      final oldPath = pathFor(from);
      if (type == null || oldPath == null || !files.exists(oldPath)) {
        return const RenameRefused('that entry no longer exists');
      }
      final to = EntityRef(from.type, newSlug);
      final newPath = 'entities/${type.plural}/$newSlug.md';
      if (to == from) return const RenameRefused('that is already the id');
      if (files.exists(newPath)) {
        return const RenameRefused('another entry already has that id');
      }

      final changes = <String, String?>{};
      final updated = <String>[];
      final unreadable = <String>[];
      final hashes = <EntityRef, (String, String)>{};
      // Read the disk, not the index, so nothing recent is missed.
      for (final path in files.listEntities().paths) {
        final isSelf = path == oldPath;
        final String content;
        try {
          content = files.readSync(path) ?? '';
        } on RefusedFile {
          unreadable.add(path);
          continue;
        }
        if (!isSelf && !content.contains('$from')) continue;
        final text = normalizeText(content).text;
        final parsed = parseEntity(pack: pack, path: path, content: text);
        final data = parsed.data;
        final ref = parsed.ref;
        final owner = ref == null ? null : pack.type(ref.type);
        if (data == null || ref == null || owner == null) {
          if (isSelf) {
            return const RenameRefused('fix this file\'s front matter first');
          }
          unreadable.add(path);
          continue;
        }
        final body = renameInBody(parsed.body, from, to);
        if (body == null) {
          return RenameRefused('a link in $path could not be rewritten safely');
        }
        var next = renameInData(owner, data, from, to);
        if (isSelf) next = {...next, 'id': newSlug};
        final dataChanged = writeYaml(next) != writeYaml(data);
        if (!isSelf && !dataChanged && body == parsed.body) continue;
        // If only the body changed, keep the front matter byte for byte.
        final result = dataChanged
            ? serializeEntity(owner, next, body)
            : '${text.substring(0, text.length - parsed.body.length)}$body';
        hashes[ref] = (contentHash(content), contentHash(result));
        changes[isSelf ? newPath : path] = result;
        if (!isSelf) updated.add(path);
      }
      changes[oldPath] = null;

      for (final MapEntry(key: ref, value: (before, after)) in hashes.entries) {
        final record = _provenance[ref];
        if (record != null) {
          _provenance[ref] = record.rewritten(before, after);
        }
      }
      final moved = _provenance.remove(from);
      if (moved != null) _provenance[to] = moved;
      await _apply('rename', changes);
      return Renamed(to, updated, unreadable);
    },
  );
}
