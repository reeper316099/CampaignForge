/// What the index remembers about one entity file.
library;

import '../format/entity_ref.dart';
import '../format/issue.dart';
import '../format/markdown/model.dart';
import '../pack/entity_file.dart';
import '../pack/pack_model.dart';
import 'links.dart';
import 'provenance.dart';

/// A compact summary used by lists, filters, search and backlinks.
class EntityEntry {
  /// Creates an entry.
  const EntityEntry({
    required this.ref,
    required this.path,
    required this.name,
    required this.summary,
    required this.tags,
    required this.playersCanSee,
    required this.outgoing,
    required this.portrait,
    required this.hasImage,
    required this.contentHash,
    required this.modified,
    required this.errorCount,
    required this.warningCount,
    required this.fieldText,
    required this.bodyText,
  });

  /// Its `type/slug`.
  final EntityRef ref;

  /// Path inside the campaign.
  final String path;

  /// Display name, or the slug if the file has none.
  final String name;

  /// One-line summary.
  final String summary;

  /// Tags.
  final List<String> tags;

  /// False means DM only, which is also the default.
  final bool playersCanSee;

  /// Entities this one links to.
  final Set<EntityRef> outgoing;

  /// Image to show on cards.
  final String? portrait;

  /// Whether any image is listed.
  final bool hasImage;

  /// Hash of the file, used to notice changes.
  final String contentHash;

  /// File modification time.
  final DateTime modified;

  /// Problems that need fixing.
  final int errorCount;

  /// Problems worth a look.
  final int warningCount;

  /// Lowercased field values, for search.
  final String fieldText;

  /// Lowercased body text, for search.
  final String bodyText;

  /// Marked as a placeholder created for a missing link.
  bool get isStub => tags.contains('stub');
}

/// A file under `entities/` that couldn't be read as an entity.
typedef BrokenFile = ({String path, List<Issue> issues});

/// Collects every string and number inside a value.
void _words(Object? value, StringBuffer out) {
  switch (value) {
    case final String s:
      out.writeln(s);
    case final num n:
      out.writeln(n);
    case final List<Object?> list:
      for (final item in list) {
        _words(item, out);
      }
    case final Map<String, Object?> map:
      for (final item in map.values) {
        _words(item, out);
      }
    default:
      break;
  }
}

/// The readable text of a body, without formatting marks.
String plainText(List<Block> blocks) {
  final out = StringBuffer();
  void inlines(List<Inline> list) {
    for (final inline in list) {
      switch (inline) {
        case TextRun(:final text):
          out.write(text);
        case WikiLink(:final ref, :final alias):
          out.write(alias ?? ref.slug.replaceAll('-', ' '));
        case HardBreak():
          out.write(' ');
      }
    }
    out.writeln();
  }

  void walk(Block block) {
    switch (block) {
      case Paragraph(inlines: final i) || Heading(inlines: final i):
        inlines(i);
      case ListBlock(:final items):
        for (final item in items) {
          inlines(item.inlines);
          item.children.forEach(walk);
        }
      case Quote(:final children) || DmBlock(:final children):
        children.forEach(walk);
      case CodeBlock(:final code):
        out.writeln(code);
      case ImageBlock(:final alt):
        out.writeln(alt);
      case Divider():
        break;
    }
  }

  blocks.forEach(walk);
  return out.toString();
}

/// Reads one file into an entry, or reports why it can't be one.
///
/// A file with validation errors still gets an entry, so it is never hidden.
({EntityEntry? entry, BrokenFile? broken}) readEntry({
  required PackDefinition pack,
  required String path,
  required String content,
  required DateTime modified,
}) {
  final parsed = parseEntity(pack: pack, path: path, content: content);
  final ref = parsed.ref;
  final data = parsed.data;
  final type = ref == null ? null : pack.type(ref.type);
  if (ref == null || data == null || type == null) {
    return (entry: null, broken: (path: path, issues: parsed.issues));
  }
  final images = switch (data['images']) {
    final List<Object?> l => l.whereType<Map<String, Object?>>().toList(),
    _ => const <Map<String, Object?>>[],
  };
  final portrait = [
    ...images.where((i) => i['role'] == 'portrait'),
    ...images,
  ].map((i) => i['file']).whereType<String>().firstOrNull;
  final fields = StringBuffer();
  for (final field in type.fields) {
    _words(data[field.key], fields);
  }
  String text(String key) => switch (data[key]) {
    final String s => s,
    _ => '',
  };
  final name = text('name').trim();
  return (
    entry: EntityEntry(
      ref: ref,
      path: path,
      name: name.isEmpty ? ref.slug : name,
      summary: text('summary'),
      tags: switch (data['tags']) {
        final List<Object?> l => l.whereType<String>().toList(),
        _ => const [],
      },
      playersCanSee: data['visibility'] == 'players',
      outgoing: outgoingRefs(type, data, parsed.markdown),
      portrait: portrait,
      hasImage: images.isNotEmpty,
      contentHash: contentHash(content),
      modified: modified,
      errorCount: parsed.issues
          .where((i) => i.severity == Severity.error)
          .length,
      warningCount: parsed.issues
          .where((i) => i.severity == Severity.warning)
          .length,
      fieldText: fields.toString().toLowerCase(),
      bodyText: plainText(parsed.markdown.blocks).toLowerCase(),
    ),
    broken: null,
  );
}
