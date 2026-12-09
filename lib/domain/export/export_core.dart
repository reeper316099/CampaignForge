/// Turns entries into export files and document sections.
///
/// Pure code: it sees parsed entries and returns text and bytes. The player-safe
/// rules live in `player_view.dart`; this file only decides what a finished
/// export contains. Nothing here reads the disk.
library;

import 'dart:convert';
import 'dart:typed_data';

import '../format/entity_ref.dart';
import '../format/markdown/model.dart';
import '../format/markdown/parser.dart';
import '../format/markdown/writer.dart';
import '../pack/entity_file.dart';
import '../pack/field_kinds.dart';
import '../pack/pack_model.dart';
import 'player_view.dart';

/// Who an export is for.
enum ExportAudience {
  /// The game master sees everything.
  dm,

  /// Players see only what the game master has shared.
  players,
}

/// One file of an export, with a path relative to the export folder.
class ExportFile {
  /// A text file.
  ExportFile.text(this.path, String text)
    : bytes = Uint8List.fromList(utf8.encode(text)),
      isText = true;

  /// A binary file.
  const ExportFile.bytes(this.path, this.bytes) : isText = false;

  /// Relative path with `/` separators.
  final String path;

  /// Content.
  final Uint8List bytes;

  /// True for files made from text.
  final bool isText;

  /// The content as text; only for files made from text.
  String get text => utf8.decode(bytes);
}

/// One parsed entry, ready to export.
class ExportEntry {
  /// Creates an entry.
  const ExportEntry({
    required this.ref,
    required this.type,
    required this.data,
    required this.blocks,
    required this.source,
  });

  /// Identity.
  final EntityRef ref;

  /// Its type in the pack.
  final TypeDefinition type;

  /// Front matter.
  final Map<String, Object?> data;

  /// Body.
  final List<Block> blocks;

  /// The file's text exactly as stored.
  final String source;

  /// True if the entry is marked for players.
  bool get forPlayers => data['visibility'] == 'players';

  /// Where it lives in a campaign or export folder.
  String get path => 'entities/${type.plural}/${ref.slug}.md';

  /// Display name.
  String get name {
    final value = data['name'];
    return value is String && value.trim().isNotEmpty ? value : ref.slug;
  }
}

/// A part of a document: usually one entry.
class ExportSection {
  /// Creates a section.
  const ExportSection(this.anchor, this.title, this.blocks);

  /// A name usable as a link target.
  final String anchor;

  /// Heading text.
  final String title;

  /// Content, already filtered for the audience.
  final List<Block> blocks;
}

/// The entries an audience gets: everything for the DM, shared ones for players.
List<ExportEntry> entriesFor(
  Iterable<ExportEntry> all,
  ExportAudience audience,
) {
  final list = [
    for (final e in all)
      if (audience == ExportAudience.dm || e.forPlayers) e,
  ];
  list.sort((a, b) {
    final byType = a.type.plural.compareTo(b.type.plural);
    if (byType != 0) return byType;
    return a.name.toLowerCase().compareTo(b.name.toLowerCase());
  });
  return list;
}

/// What players may follow a link to: the entries being exported.
CanSee canSeeIn(Iterable<ExportEntry> exported) {
  final refs = {for (final e in exported) e.ref};
  return refs.contains;
}

/// The entry's front matter as the audience may see it.
///
/// Tags are the DM's own filing, so a player-safe export leaves them out.
Map<String, Object?> exportData(
  ExportEntry entry,
  ExportAudience audience,
  CanSee canSee,
) {
  if (audience == ExportAudience.dm) return entry.data;
  return {
    'forge': entry.data['forge'] ?? 1,
    'type': entry.ref.type,
    'id': entry.ref.slug,
    'visibility': 'players',
    ...playerData(entry.type, entry.data, canSee)..remove('tags'),
  };
}

/// The entry's body as the audience may see it.
List<Block> exportBlocks(
  ExportEntry entry,
  ExportAudience audience,
  CanSee canSee,
) => audience == ExportAudience.dm
    ? entry.blocks
    : playerBlocks(entry.blocks, canSee);

/// The Markdown file for [entry].
///
/// For the DM this is the stored text, byte for byte.
String entryMarkdown(
  ExportEntry entry,
  ExportAudience audience,
  CanSee canSee,
) {
  if (audience == ExportAudience.dm) return entry.source;
  return serializeEntity(
    entry.type,
    exportData(entry, audience, canSee),
    writeMarkdown(exportBlocks(entry, audience, canSee)),
  );
}

/// The pack's attribution as a Markdown tail, or empty if the pack has none.
String attributionTail(String attribution) {
  final text = attribution.trim();
  return text.isEmpty ? '' : '\n---\n\n$text\n';
}

/// Adds the attribution to the end of [markdown].
String withAttribution(String markdown, String attribution) =>
    '${markdown.trimRight()}\n${attributionTail(attribution)}';

/// The index page of a folder export.
String readmeMarkdown({
  required String title,
  required ExportAudience audience,
  required List<ExportEntry> entries,
  required String attribution,
}) {
  final out = StringBuffer()
    ..writeln('# ${escapeInline(title)}')
    ..writeln()
    ..writeln(
      audience == ExportAudience.dm
          ? 'Full campaign export (game master copy).'
          : 'Player handouts: only what the game master shared.',
    );
  String? current;
  for (final e in entries) {
    if (e.type.plural != current) {
      current = e.type.plural;
      out
        ..writeln()
        ..writeln('## ${escapeInline(e.type.plural)}')
        ..writeln();
    }
    out.writeln(
      '- [${escapeInline(e.name)}](${e.path.replaceAll(' ', '%20')})',
    );
  }
  return withAttribution(out.toString(), attribution);
}

/// Makes [text] safe to put in a line of Markdown.
String escapeInline(String text) => writeMarkdown([
  Paragraph([TextRun(text.replaceAll('\n', ' '))]),
]).trim();

/// Every `assets/...` path the exported content mentions.
Set<String> assetPathsIn(Map<String, Object?> data, List<Block> blocks) {
  final found = <String>{};
  void walkValue(Object? value) {
    switch (value) {
      case final String s when s.startsWith('assets/'):
        found.add(s);
      case final String s:
        // Pictures inside Markdown text fields.
        walkBlocks(parseMarkdown(s).blocks, found);
      case final List<Object?> list:
        list.forEach(walkValue);
      case final Map<String, Object?> map:
        map.values.forEach(walkValue);
      default:
        break;
    }
  }

  walkBlocks(blocks, found);
  walkValue(data);
  return found;
}

void walkBlocks(List<Block> blocks, Set<String> into) {
  for (final b in blocks) {
    _collectInto(b, into);
  }
}

void _collectInto(Block block, Set<String> into) {
  switch (block) {
    case ImageBlock(:final path):
      into.add(path);
    case Quote(:final children) || DmBlock(:final children):
      walkBlocks(children, into);
    case ListBlock(:final items):
      for (final item in items) {
        walkBlocks(item.children, into);
      }
    default:
      break;
  }
}

// ---------------------------------------------------------------------------
// Document sections, for HTML and PDF.

List<Inline> _words(String text) => text.isEmpty ? const [] : [TextRun(text)];

/// A value as one line of inline content.
List<Inline> _flat(FieldKind kind, Object? value) {
  switch ((kind, value)) {
    case (RefKind(), final String text):
      final ref = EntityRef.tryParse(text);
      return ref == null ? _words(text) : [WikiLink(ref)];
    case (ListKind(:final element), final List<Object?> list):
      return [
        for (var i = 0; i < list.length; i++) ...[
          if (i > 0) const TextRun('; '),
          ..._flat(element, list[i]),
        ],
      ];
    case (ObjectKind(:final fields), final Map<String, Object?> map):
      final parts = <Inline>[];
      for (final f in fields) {
        final inner = _flat(f.kind, map[f.key]);
        if (inner.isEmpty) continue;
        if (parts.isNotEmpty) parts.add(const TextRun(', '));
        parts
          ..add(TextRun('${f.label}: '))
          ..addAll(inner);
      }
      return parts;
    case (MapKind(value: final inner), final Map<String, Object?> map):
      final parts = <Inline>[];
      for (final MapEntry(:key, value: item) in map.entries) {
        final text = _flat(inner, item);
        if (text.isEmpty) continue;
        if (parts.isNotEmpty) parts.add(const TextRun(', '));
        parts
          ..add(TextRun('$key: '))
          ..addAll(text);
      }
      return parts;
    case (_, final String text):
      return _words(text);
    case (_, final num number):
      return _words('$number');
    case (_, final bool flag):
      return _words(flag ? 'yes' : 'no');
    default:
      return const [];
  }
}

List<Block> _fieldBlocks(FieldDefinition field, Object? value) {
  const bold = Marks(bold: true);
  final label = TextRun(field.label, bold);
  if (value == null) return const [];
  if (field.kind is TextKind && value is String) {
    if (value.trim().isEmpty) return const [];
    return [
      Paragraph([label]),
      ...parseMarkdown(value).blocks,
    ];
  }
  if (field.kind case ListKind(:final element)) {
    if (value is! List<Object?> || value.isEmpty) return const [];
    final items = [
      for (final item in value)
        if (_flat(element, item) case final inlines when inlines.isNotEmpty)
          ListItem(inlines),
    ];
    if (items.isEmpty) return const [];
    return [
      Paragraph([label]),
      ListBlock(items),
    ];
  }
  final inlines = _flat(field.kind, value);
  if (inlines.isEmpty) return const [];
  return [
    Paragraph([TextRun('${field.label}: ', bold), ...inlines]),
  ];
}

/// The section for one entry, filtered for the audience.
ExportSection sectionFor(
  ExportEntry entry,
  ExportAudience audience,
  CanSee canSee,
) {
  final data = exportData(entry, audience, canSee);
  final blocks = <Block>[];
  final summary = data['summary'];
  if (summary is String && summary.trim().isNotEmpty) {
    blocks.addAll(parseMarkdown(summary).blocks);
  }
  if (audience == ExportAudience.dm) {
    final tags = data['tags'];
    final shown = [
      '${entry.type.label}, ${data['visibility'] == 'players' ? 'shared with players' : 'DM only'}',
      if (tags is List<Object?> && tags.isNotEmpty) 'tags: ${tags.join(', ')}',
    ];
    blocks.add(
      Paragraph([TextRun(shown.join(' · '), const Marks(italic: true))]),
    );
  }
  if (data['images'] case final List<Object?> images) {
    for (final image in images.whereType<Map<String, Object?>>()) {
      final file = image['file'];
      if (file is! String) continue;
      final caption = image['caption'];
      final alt = image['alt'];
      final captionText = caption is String ? caption : '';
      blocks.add(ImageBlock(file, alt: alt is String ? alt : captionText));
      if (captionText.isNotEmpty) {
        blocks.add(
          Paragraph([TextRun(captionText, const Marks(italic: true))]),
        );
      }
    }
  }
  for (final field in entry.type.fields) {
    blocks.addAll(_fieldBlocks(field, data[field.key]));
  }
  blocks.addAll(exportBlocks(entry, audience, canSee));
  return ExportSection(
    '${entry.ref.type}-${entry.ref.slug}',
    entry.name,
    blocks,
  );
}

/// A name for a file made from a title.
String exportFileName(String title, String suffix, String extension) {
  final base = title
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  return '${base.isEmpty ? 'campaign' : base}-$suffix.$extension';
}

/// The text a link shows: its own words, else the entry's name.
String linkLabel(WikiLink link, String? Function(EntityRef) nameOf) =>
    link.alias ?? nameOf(link.ref) ?? link.ref.slug;
