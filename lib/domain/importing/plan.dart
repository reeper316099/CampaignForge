/// Turns the user's choices into the exact files an import will write.
library;

import 'dart:typed_data';

import '../campaign/links.dart';
import '../format/entity_ref.dart';
import '../format/slug.dart';
import '../pack/entity_file.dart';
import '../pack/pack_model.dart';
import 'import_session.dart';

/// The user's choice for one item.
enum Decision {
  /// Leave it out. The default.
  skip,

  /// Write a new entry.
  accept,

  /// Overwrite the existing entry.
  replace,

  /// Write it under a new id beside the existing one.
  keepBoth,
}

/// The choices that make sense for [kind].
List<Decision> choicesFor(ItemKind kind) => switch (kind) {
  ItemKind.fresh => const [Decision.skip, Decision.accept],
  ItemKind.update => const [Decision.skip, Decision.replace, Decision.keepBoth],
  ItemKind.invalid => const [Decision.skip],
};

/// One entity file to write.
typedef PlannedWrite = ({
  EntityRef ref,
  String path,
  String content,
  // Hash the file must still have; null means it must not exist.
  String? replaces,
  bool stub,
});

/// Everything an import will write.
typedef ImportPlan = ({
  List<PlannedWrite> writes,
  Map<String, Uint8List> images,
  List<String> notes,
});

/// Links from accepted items that would still point at nothing.
List<EntityRef> missingLinksFor(
  PackDefinition pack,
  ImportSession session,
  Map<int, Decision> decisions,
  Set<EntityRef> existingRefs,
) {
  final accepted = [
    for (final (i, item) in session.items.indexed)
      if (_accepted(item, decisions[i])) item,
  ];
  final known = {...existingRefs, for (final item in accepted) ?item.ref};
  final missing = <EntityRef>{
    for (final item in accepted)
      if (pack.type(item.ref?.type ?? '') case final type?)
        for (final target in outgoingRefs(type, item.data, item.markdown))
          if (!known.contains(target) && isValidSlug(target.slug)) target,
  };
  return missing.where((r) => pack.type(r.type) != null).toList()
    ..sort((a, b) => '$a'.compareTo('$b'));
}

bool _accepted(ImportItem item, Decision? decision) =>
    decision != null &&
    decision != Decision.skip &&
    choicesFor(item.kind).contains(decision);

/// Builds the plan. [taken] says whether a path is in use; [assetAt] returns the
/// bytes of an existing picture. Nothing is ever planned over a file the user
/// did not choose to replace.
ImportPlan planImport({
  required PackDefinition pack,
  required ImportSession session,
  required Map<int, Decision> decisions,
  required Set<EntityRef> existingRefs,
  required bool Function(String path) taken,
  required Uint8List? Function(String path) assetAt,
  bool createStubs = false,
}) {
  final notes = <String>[];
  final chosen = [
    for (final (i, item) in session.items.indexed)
      if (_accepted(item, decisions[i])) (item: item, decision: decisions[i]),
  ];
  String pathOf(EntityRef ref) =>
      'entities/${pack.type(ref.type)?.plural}/${ref.slug}.md';

  // New ids for "keep both", so links inside this import follow them.
  final renames = <EntityRef, EntityRef>{};
  final claimed = <String>{for (final c in chosen) c.item.path};
  for (final (:item, :decision) in chosen) {
    final ref = item.ref;
    if (ref == null || decision != Decision.keepBoth) continue;
    final slug = uniqueSlug(ref.slug, (candidate) {
      final path = pathOf(EntityRef(ref.type, candidate));
      return candidate == ref.slug || taken(path) || claimed.contains(path);
    });
    final next = EntityRef(ref.type, slug);
    claimed.add(pathOf(next));
    renames[ref] = next;
    notes.add('$ref was kept beside the old one as $next');
  }

  // Pictures: only those an accepted entry uses, never over a different file.
  final images = <String, Uint8List>{};
  final moved = <String, String>{};
  final used = {
    for (final (:item, decision: _) in chosen)
      ...imagePathsOf(item.data, item.markdown),
  };
  for (final path in used.toList()..sort()) {
    final bytes = session.images[path];
    if (bytes == null) continue;
    var target = path;
    var current = assetAt(target);
    for (var n = 2; current != null && !_same(current, bytes); n++) {
      final dot = path.lastIndexOf('.');
      target = '${path.substring(0, dot)}-$n${path.substring(dot)}';
      current = assetAt(target);
    }
    if (target != path) {
      moved[path] = target;
      notes.add('$path already existed, so the new picture is $target');
    }
    if (current == null) images[target] = bytes;
  }
  final unused = session.images.keys.where((k) => !used.contains(k)).length;
  if (unused > 0) {
    notes.add('$unused picture(s) not used by an accepted entry were left out');
  }

  final writes = <PlannedWrite>[];
  for (final (:item, :decision) in chosen) {
    final original = item.ref;
    final type = original == null ? null : pack.type(original.type);
    if (original == null || type == null) continue;
    var data = item.data;
    var body = item.body;
    for (final MapEntry(key: from, value: to) in renames.entries) {
      data = renameInData(type, data, from, to);
      body = renameInBody(body, from, to) ?? body;
    }
    for (final MapEntry(key: from, value: to) in moved.entries) {
      if (data['images'] case final List<Object?> list) {
        data = {
          ...data,
          'images': [
            for (final image in list)
              image is Map<String, Object?> && image['file'] == from
                  ? {...image, 'file': to}
                  : image,
          ],
        };
      }
      body = body.replaceAll('($from)', '($to)');
    }
    final ref = renames[original] ?? original;
    // The copy made by "keep both" is the one that takes the new id.
    final renamedSelf = decision == Decision.keepBoth;
    final target = renamedSelf ? ref : original;
    if (renamedSelf) data = {...data, 'id': ref.slug};
    writes.add((
      ref: target,
      path: pathOf(target),
      content: serializeEntity(type, data, body),
      replaces: decision == Decision.replace ? item.existingHash : null,
      stub: false,
    ));
  }

  if (createStubs) {
    for (final ref in missingLinksFor(pack, session, decisions, existingRefs)) {
      final type = pack.type(ref.type);
      if (type == null || taken(pathOf(ref))) continue;
      writes.add((
        ref: ref,
        path: pathOf(ref),
        content: stubContent(type, ref.slug),
        replaces: null,
        stub: true,
      ));
    }
  }
  return (writes: writes, images: images, notes: notes);
}

bool _same(Uint8List a, Uint8List b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
