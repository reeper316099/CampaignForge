/// What players are allowed to see of one entry. The preview uses it now and
/// the player-safe export will use the same rules.
library;

import '../format/entity_ref.dart';
import '../format/markdown/model.dart';
import '../format/markdown/parser.dart';
import '../format/markdown/writer.dart';
import '../pack/field_kinds.dart';
import '../pack/pack_model.dart';

/// Replaces a link to something players can't see: even its id could tell them.
const String hiddenText = '(hidden)';

/// Answers whether players may know that [ref] exists.
typedef CanSee = bool Function(EntityRef ref);

List<Inline> _inlines(List<Inline> inlines, CanSee canSee) => [
  for (final inline in inlines)
    if (inline is WikiLink && !canSee(inline.ref))
      TextRun(hiddenText, inline.marks)
    else
      inline,
];

/// Drops DM-only blocks at any depth and masks links to hidden entries.
List<Block> playerBlocks(List<Block> blocks, CanSee canSee) => [
  for (final block in blocks)
    ...switch (block) {
      DmBlock() => const <Block>[],
      Paragraph(:final inlines) => [Paragraph(_inlines(inlines, canSee))],
      Heading(:final level, :final inlines) => [
        Heading(level, _inlines(inlines, canSee)),
      ],
      ListBlock(:final items, :final ordered, :final start) => [
        ListBlock(
          [
            for (final item in items)
              ListItem(
                _inlines(item.inlines, canSee),
                checked: item.checked,
                children: playerBlocks(item.children, canSee),
              ),
          ],
          ordered: ordered,
          start: start,
        ),
      ],
      Quote(:final children) => [Quote(playerBlocks(children, canSee))],
      CodeBlock() || ImageBlock() || Divider() => [block],
    },
];

/// Field text can hold Markdown too, including DM blocks and links.
String _text(String value, CanSee canSee) {
  final blocks = parseMarkdown(value).blocks;
  return writeMarkdown(playerBlocks(blocks, canSee)).trimRight();
}

/// A field value with hidden parts removed; null means leave it out.
Object? _value(FieldKind kind, Object? value, CanSee canSee) {
  switch ((kind, value)) {
    case (RefKind(), final String text):
      final ref = EntityRef.tryParse(text);
      return ref != null && canSee(ref) ? text : null;
    case (ListKind(:final element), final List<Object?> list):
      // Items that carry their own "who sees it" switch (map pins) are shown
      // only when it says players. A missing switch means DM only.
      final gated =
          element is ObjectKind &&
          element.fields.any((f) => f.key == 'visibility');
      return [
        for (final item in list)
          if (!gated || (item is Map && item['visibility'] == 'players'))
            ?_value(element, item, canSee),
      ];
    case (ObjectKind(:final fields), final Map<String, Object?> map):
      return _fields(fields, map, canSee);
    case (MapKind(value: final inner), final Map<String, Object?> map):
      return {
        for (final MapEntry(:key, value: item) in map.entries)
          key: ?_value(inner, item, canSee),
      };
    case (_, final String text):
      return _text(text, canSee);
    case (_, final num number):
      return number;
    case (_, final bool flag):
      return flag;
    default:
      // Anything that doesn't match its declared kind is not shown.
      return null;
  }
}

Map<String, Object?> _fields(
  List<FieldDefinition> fields,
  Map<String, Object?> data,
  CanSee canSee,
) => {
  for (final field in fields)
    if (!field.dmOnly) field.key: ?_value(field.kind, data[field.key], canSee),
};

/// An entry's front matter as players may see it.
///
/// This is a list of what is allowed, not of what is forbidden: unknown keys,
/// the image prompt and anything new stay hidden until added here.
Map<String, Object?> playerData(
  TypeDefinition type,
  Map<String, Object?> data,
  CanSee canSee,
) {
  String? text(Object? value) => value is String ? _text(value, canSee) : null;
  return {
    'name': ?text(data['name']),
    'summary': ?text(data['summary']),
    if (data['tags'] case final List<Object?> tags)
      'tags': tags.whereType<String>().toList(),
    if (data['images'] case final List<Object?> images)
      'images': [
        for (final image in images.whereType<Map<String, Object?>>())
          {
            'file': ?(image['file'] is String ? image['file'] : null),
            'caption': ?text(image['caption']),
            'alt': ?text(image['alt']),
            'role': ?text(image['role']),
          },
      ],
    ..._fields(type.fields, data, canSee),
  };
}
