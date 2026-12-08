/// Finding and renaming references. Driven entirely by pack field kinds, so no
/// system or type is special-cased.
library;

import '../format/entity_ref.dart';
import '../format/markdown/model.dart';
import '../format/markdown/parser.dart';
import '../pack/field_kinds.dart';
import '../pack/pack_model.dart';

/// Called for each reference; returns the ref to store in its place.
typedef _Visit = EntityRef Function(EntityRef ref);

/// Walks one value according to its kind.
Object? _value(FieldKind kind, Object? value, _Visit visit) {
  switch (kind) {
    case RefKind():
      final ref = value is String ? EntityRef.tryParse(value) : null;
      return ref == null ? value : '${visit(ref)}';
    case TextKind():
      return value is String ? _rewriteText(value, visit) : value;
    case ListKind(:final element):
      return value is List<Object?>
          ? [for (final item in value) _value(element, item, visit)]
          : value;
    case ObjectKind(:final fields):
      return value is Map<String, Object?>
          ? _fields(fields, value, visit)
          : value;
    case MapKind(value: final entry):
      return value is Map<String, Object?>
          ? {
              for (final e in value.entries)
                e.key: _value(entry, e.value, visit),
            }
          : value;
    case StringKind() ||
        IntKind() ||
        NumberKind() ||
        BoolKind() ||
        EnumKind() ||
        DiceKind():
      return value;
  }
}

/// Walks a group of fields, keeping key order and unknown keys.
Map<String, Object?> _fields(
  List<FieldDefinition> fields,
  Map<String, Object?> data,
  _Visit visit,
) => {
  for (final MapEntry(:key, :value) in data.entries)
    key: switch (fields.where((f) => f.key == key).firstOrNull) {
      final field? => _value(field.kind, value, visit),
      null => value,
    },
};

/// Walks the common `links` list, whose items are refs or `{ref, rel}`.
Object? _links(Object? raw, _Visit visit) {
  if (raw is! List<Object?>) return raw;
  const ref = RefKind();
  return [
    for (final item in raw)
      item is Map<String, Object?>
          ? {
              for (final e in item.entries)
                e.key: e.key == 'ref' ? _value(ref, e.value, visit) : e.value,
            }
          : _value(ref, item, visit),
  ];
}

/// Walks front matter: the common links plus every pack field.
Map<String, Object?> _data(
  TypeDefinition type,
  Map<String, Object?> data,
  _Visit visit,
) {
  final out = _fields(type.fields, data, visit);
  if (out.containsKey('links')) out['links'] = _links(out['links'], visit);
  return out;
}

/// A fence line, allowing quote markers and list indentation before it.
final RegExp _fence = RegExp(
  r'^(?:[ \t]*>)*[ \t]*(?:[-*+] |\d+[.)] )?(`{3,}|~{3,})',
);

/// A code span (kept as is) or the start of a wikilink.
final RegExp _token = RegExp(
  r'(\\.)|(`+)([\s\S]*?[^`])\2(?!`)|\[\[([a-z0-9-]+/[a-z0-9-]+)(?=\]\]|\|)',
);

/// Rewrites `[[ref]]` targets in Markdown without reformatting anything else.
/// Code blocks and code spans are left alone.
String _rewriteText(String text, _Visit visit) {
  final out = <String>[];
  final plain = <String>[];
  String? open;
  // Rewrites the collected lines that are outside any code fence.
  void flush() {
    if (plain.isEmpty) return;
    out.add(
      plain.join('\n').replaceAllMapped(_token, (m) {
        final target = m[4];
        final ref = target == null ? null : EntityRef.tryParse(target);
        return ref == null ? m[0] ?? '' : '[[${visit(ref)}';
      }),
    );
    plain.clear();
  }

  for (final line in text.split('\n')) {
    final marker = _fence.firstMatch(line)?[1];
    if (open == null) {
      if (marker == null) {
        plain.add(line);
        continue;
      }
      flush();
      open = marker;
    } else if (marker != null &&
        marker.startsWith(open) &&
        line.trimRight().endsWith(marker)) {
      open = null;
    }
    out.add(line);
  }
  flush();
  return out.join('\n');
}

/// Every entity this one points to, from links, ref fields, text fields and body.
Set<EntityRef> outgoingRefs(
  TypeDefinition type,
  Map<String, Object?> data,
  MarkdownBody body,
) {
  final found = <EntityRef>{};
  EntityRef collect(EntityRef ref) {
    found.add(ref);
    return ref;
  }

  _data(type, data, collect);
  found.addAll(wikiLinksIn(body.blocks).map((w) => w.ref));
  return found;
}

/// Front matter with every reference to [from] pointing at [to].
Map<String, Object?> renameInData(
  TypeDefinition type,
  Map<String, Object?> data,
  EntityRef from,
  EntityRef to,
) => _data(type, data, (ref) => ref == from ? to : ref);

/// A body with every wikilink to [from] pointing at [to], or null if that can't
/// be done without changing something else.
String? renameInBody(String body, EntityRef from, EntityRef to) {
  final changed = _rewriteText(body, (ref) => ref == from ? to : ref);
  final expected = describeBlocks(parseMarkdown(body).blocks)
      .replaceAll('W($from|', 'W($to|');
  final actual = describeBlocks(parseMarkdown(changed).blocks);
  return actual == expected ? changed : null;
}
