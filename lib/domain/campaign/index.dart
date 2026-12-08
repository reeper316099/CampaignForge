/// The in-memory index. Files are the truth; this is rebuilt from them.
library;

import '../format/entity_ref.dart';
import 'entity_model.dart';

/// A link whose target doesn't exist.
typedef MissingLink = ({EntityRef from, EntityRef to});

/// Entries by ref, plus the questions screens ask about them.
class CampaignIndex {
  /// Creates an index.
  CampaignIndex([
    Iterable<EntityEntry> entries = const [],
    Iterable<BrokenFile> broken = const [],
  ]) {
    entries.forEach(put);
    for (final file in broken) {
      _broken[file.path] = file;
    }
  }

  final Map<EntityRef, EntityEntry> _entries = {};
  final Map<String, BrokenFile> _broken = {};
  Map<EntityRef, Set<EntityRef>>? _backlinks;

  /// All entries, in no particular order.
  Iterable<EntityEntry> get entries => _entries.values;

  /// Files that couldn't be read.
  Iterable<BrokenFile> get broken => _broken.values;

  /// The entry for [ref], or null.
  EntityEntry? operator [](EntityRef ref) => _entries[ref];

  /// Adds or replaces an entry.
  void put(EntityEntry entry) {
    _entries[entry.ref] = entry;
    _broken.remove(entry.path);
    _backlinks = null;
  }

  /// Records an unreadable file, replacing any entry it had.
  void putBroken(BrokenFile file) {
    removePath(file.path);
    _broken[file.path] = file;
  }

  /// Forgets whatever was at [path].
  void removePath(String path) {
    _entries.removeWhere((_, entry) => entry.path == path);
    _broken.remove(path);
    _backlinks = null;
  }

  /// Number of entities of each type.
  Map<String, int> get countsByType {
    final counts = <String, int>{};
    for (final ref in _entries.keys) {
      counts[ref.type] = (counts[ref.type] ?? 0) + 1;
    }
    return counts;
  }

  /// Every tag in use, sorted.
  List<String> get tags =>
      {for (final e in _entries.values) ...e.tags}.toList()..sort();

  /// Entities that link to [ref].
  Set<EntityRef> backlinks(EntityRef ref) {
    final map = _backlinks ??= _buildBacklinks();
    return map[ref] ?? const {};
  }

  Map<EntityRef, Set<EntityRef>> _buildBacklinks() {
    final map = <EntityRef, Set<EntityRef>>{};
    for (final entry in _entries.values) {
      for (final target in entry.outgoing) {
        (map[target] ??= {}).add(entry.ref);
      }
    }
    return map;
  }

  /// Links pointing at nothing, sorted for stable display.
  List<MissingLink> get missingLinks => [
    for (final entry in _entries.values)
      for (final target in entry.outgoing)
        if (!_entries.containsKey(target)) (from: entry.ref, to: target),
  ]..sort((a, b) => '${a.from} ${a.to}'.compareTo('${b.from} ${b.to}'));
}
