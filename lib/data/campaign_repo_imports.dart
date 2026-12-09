// A "part" shares private members with campaign_repo.dart; imports must write
// through the same lock, backups and provenance as every other change.
part of 'campaign_repo.dart';

const String _importsFolder = '.forge/imports';
const int _maxStoredInput = 4 * 1024 * 1024;

/// One entity an import wrote.
typedef ImportedFile = ({
  EntityRef ref,
  String path,
  String action,
  String hash,
  Map<String, Object?>? previous,
});

/// The stored record of one import.
class ImportRecord {
  /// Creates the record.
  const ImportRecord({
    required this.id,
    required this.at,
    required this.label,
    required this.files,
    required this.images,
    required this.skipped,
    this.notes = '',
    this.undoneAt,
  });

  /// Folder name under `.forge/imports/`.
  final String id;

  /// When it was applied.
  final DateTime at;

  /// What was imported.
  final String label;

  /// Entities written.
  final List<ImportedFile> files;

  /// Pictures added, with their checksums.
  final Map<String, String> images;

  /// Items left out.
  final int skipped;

  /// What the AI wrote outside its files.
  final String notes;

  /// Set once undone.
  final DateTime? undoneAt;

  Map<String, Object?> _toJson() => {
    'at': at.toUtc().toIso8601String(),
    'label': label,
    'files': [
      for (final f in files)
        {
          'ref': '${f.ref}',
          'path': f.path,
          'action': f.action,
          'hash': f.hash,
          'previous': ?f.previous,
        },
    ],
    'images': images,
    'skipped': skipped,
    'undoneAt': ?undoneAt?.toUtc().toIso8601String(),
  };
}

/// What applying an import did.
typedef ApplyOutcome = ({ImportRecord? record, List<String> notes});

/// What undoing an import did.
typedef UndoOutcome = ({List<EntityRef> removed, List<String> kept});

String _bytesHash(List<int> bytes) => sha256.convert(bytes).toString();

/// Importing and undoing.
extension CampaignImports on CampaignRepo {
  /// Writes the chosen items after a backup. Anything that changed since it was
  /// reviewed is left alone and reported.
  Future<ApplyOutcome> applyImport(
    ImportSession session,
    Map<int, Decision> decisions, {
    bool createStubs = false,
  }) => _locked(() async {
    final onDisk = {
      for (final path in files.listEntities().paths) path.toLowerCase(): path,
    };
    final plan = planImport(
      pack: pack,
      session: session,
      decisions: decisions,
      existingRefs: {for (final e in _index.entries) e.ref},
      taken: (path) => onDisk.containsKey(path.toLowerCase()),
      assetAt: (path) => files.readBytes(path, limit: maxImageBytes),
      createStubs: createStubs,
    );
    final notes = [...plan.notes];
    final id = () {
      final base = timeStamp(_now());
      var next = base;
      for (var n = 2; files.directory('$_importsFolder/$next').existsSync();) {
        next = '$base-${n++}';
      }
      return next;
    }();
    final changes = <String, String?>{};
    final written = <ImportedFile>[];
    for (final write in plan.writes) {
      final path = write.path;
      final there = onDisk[path.toLowerCase()];
      String? current;
      try {
        current = files.readSync(path);
      } on RefusedFile {
        notes.add('$path was left alone: it can no longer be read');
        continue;
      }
      final replaces = write.replaces;
      if (replaces == null && (current != null || there != null)) {
        notes.add('$path was left alone: a file is there now');
        continue;
      }
      if (replaces != null &&
          (current == null || contentHash(current) != replaces)) {
        notes.add('$path was left alone: it changed after you reviewed it');
        continue;
      }
      changes[path] = write.content;
      if (current != null) {
        changes['$_importsFolder/$id/before/$path'] = current;
      }
      written.add((
        ref: write.ref,
        path: path,
        action: write.stub
            ? 'stub'
            : current == null
            ? 'new'
            : 'replaced',
        hash: contentHash(write.content),
        previous: _provenance[write.ref]?.toJson(),
      ));
    }
    if (written.isEmpty) return (record: null, notes: notes);

    final record = ImportRecord(
      id: id,
      at: _now(),
      label: session.raw.label,
      files: written,
      images: {for (final e in plan.images.entries) e.key: _bytesHash(e.value)},
      skipped:
          session.items.length -
          written.where((f) => f.action != 'stub').length,
      notes: session.raw.notes,
    );
    final input = session.raw.input;
    final report = [
      for (final issue in session.issues) '$issue',
      for (final item in session.items)
        for (final issue in item.issues) '${item.path}: $issue',
      for (final (i, item) in session.items.indexed)
        '${item.path}: ${item.kind.name}, '
            '${(decisions[i] ?? Decision.skip).name}',
      ...notes,
    ];
    changes['$_importsFolder/$id/record.json'] = jsonEncode(record._toJson());
    changes['$_importsFolder/$id/input.txt'] = input.length > _maxStoredInput
        ? '${input.substring(0, _maxStoredInput)}\n(cut off)\n'
        : input;
    changes['$_importsFolder/$id/report.txt'] = '${report.join('\n')}\n';
    changes['$_importsFolder/$id/notes.md'] = session.raw.notes;

    for (final file in written) {
      _provenance[file.ref] = ProvenanceRecord.accepted(
        importId: id,
        content: changes[file.path] ?? '',
        now: _now(),
      );
    }
    final added = <String>[];
    try {
      for (final MapEntry(key: path, value: bytes) in plan.images.entries) {
        await files.writeBytes(path, bytes);
        added.add(path);
      }
      await _apply('import', changes);
    } catch (_) {
      for (final path in added) {
        await files.delete(path);
      }
      _provenance =
          decodeProvenance(files.readSync(_provenancePath) ?? '{}') ?? {};
      rethrow;
    }
    return (record: record, notes: notes);
  });

  /// The record of import [id], or null if missing or damaged.
  ImportRecord? importRecord(String id) {
    try {
      final json = jsonDecode(
        files.readSync('$_importsFolder/$id/record.json') ?? '',
      );
      if (json case {
        'at': final String at,
        'label': final String label,
        'files': final List<Object?> list,
        'images': final Map<String, Object?> images,
        'skipped': final int skipped,
      }) {
        final time = DateTime.tryParse(at);
        if (time == null) return null;
        final written = <ImportedFile>[];
        for (final item in list) {
          if (item
              case {
                'ref': final String text,
                'path': final String path,
                'action': final String action,
                'hash': final String hash,
              }
              when item is Map<String, Object?>) {
            final ref = EntityRef.tryParse(text);
            // A record is only trusted about the paths its refs belong at.
            if (ref == null || pathFor(ref) != path) continue;
            final previous = item['previous'];
            written.add((
              ref: ref,
              path: path,
              action: action,
              hash: hash,
              previous: previous is Map<String, Object?> ? previous : null,
            ));
          }
        }
        final undone = json is Map<String, Object?> ? json['undoneAt'] : null;
        return ImportRecord(
          id: id,
          at: time,
          label: label,
          files: written,
          images: {
            for (final e in images.entries)
              if (e.key.startsWith('assets/'))
                if (e.value case final String hash) e.key: hash,
          },
          skipped: skipped,
          notes: files.readSync('$_importsFolder/$id/notes.md') ?? '',
          undoneAt: undone is String ? DateTime.tryParse(undone) : null,
        );
      }
    } on FormatException {
      return null;
    } on RefusedFile {
      return null;
    }
    return null;
  }

  /// All imports, newest first.
  List<ImportRecord> importHistory() {
    final folder = files.directory(_importsFolder);
    if (!folder.existsSync()) return const [];
    return [
      for (final entry in folder.listSync(followLinks: false))
        if (entry is Directory) ?importRecord(p.basename(entry.path)),
    ]..sort((a, b) => b.id.compareTo(a.id));
  }

  /// Takes back what import [id] wrote. Files edited since are kept.
  Future<UndoOutcome> undoImport(String id) => _locked(() async {
    final removed = <EntityRef>[];
    final kept = <String>[];
    final record = importRecord(id);
    if (record == null || record.undoneAt != null) {
      return (removed: removed, kept: kept);
    }
    final changes = <String, String?>{};
    for (final file in record.files) {
      final current = files.readSync(file.path);
      if (current == null) continue;
      if (contentHash(current) != file.hash) {
        kept.add('${file.ref} was changed after the import, so it was kept');
        continue;
      }
      String? before;
      if (file.action == 'replaced') {
        before = files.readSync('$_importsFolder/$id/before/${file.path}');
        if (before == null) {
          kept.add('${file.ref}: the earlier copy is missing, so it was kept');
          continue;
        }
      }
      changes[file.path] = before;
      removed.add(file.ref);
      final previous = ProvenanceRecord.fromJson(file.previous);
      if (before != null && previous != null) {
        _provenance[file.ref] = previous;
      } else {
        _provenance.remove(file.ref);
      }
    }
    changes['$_importsFolder/$id/record.json'] = jsonEncode(
      ImportRecord(
        id: id,
        at: record.at,
        label: record.label,
        files: record.files,
        images: record.images,
        skipped: record.skipped,
        undoneAt: _now(),
      )._toJson(),
    );
    await _apply('undo-import', changes);

    // A picture goes only if it is untouched and nothing mentions it.
    final texts = <String>[files.readSync(_infoPath) ?? ''];
    for (final path in files.listEntities().paths) {
      try {
        texts.add(files.readSync(path) ?? '');
      } on RefusedFile {
        // An unreadable file might use any picture, so keep them all.
        return (removed: removed, kept: kept);
      }
    }
    for (final MapEntry(key: path, value: hash) in record.images.entries) {
      final bytes = files.readBytes(path, limit: maxImageBytes);
      if (bytes == null || _bytesHash(bytes) != hash) continue;
      if (!texts.any((t) => t.contains(path))) await files.delete(path);
    }
    return (removed: removed, kept: kept);
  });
}
