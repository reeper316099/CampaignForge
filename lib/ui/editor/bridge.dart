/// Converts between our Markdown block model and the editor's document.
///
/// The editor is only a view: the file on disk stays the source of truth, and
/// everything it shows goes back out through the same writer.
library;

import 'package:appflowy_editor/appflowy_editor.dart' as af;

import '../../domain/format/entity_ref.dart';
import '../../domain/format/markdown/model.dart';

/// Editor block types that only Campaign Forge has.
abstract final class ForgeBlock {
  /// A box players never see; holds other blocks.
  static const String dm = 'forge_dm';

  /// A quote holding anything more than one plain paragraph.
  static const String quote = 'forge_quote';

  /// Literal code.
  static const String code = 'forge_code';

  /// A picture from the campaign's `assets/` folder.
  static const String image = 'forge_image';

  /// Types whose text must never move across their edge by accident.
  static const Set<String> containers = {dm, quote};
}

/// Extra text attributes.
abstract final class ForgeText {
  /// Target of a wikilink, as `type/slug`.
  static const String wiki = 'forgeWiki';

  /// Keeps two neighbouring links to one target apart.
  static const String wikiId = 'forgeWikiId';

  /// The text the link showed when loaded.
  static const String wikiShown = 'forgeWikiShown';

  /// The author's own link text, if the file had one.
  static const String wikiAlias = 'forgeWikiAlias';

  /// Marks a newline that is only a line wrap in the file.
  static const String soft = 'forgeSoft';

  /// All of the above; typing next to them must not copy them.
  static const List<String> all = [wiki, wikiId, wikiShown, wikiAlias, soft];
}

int _linkCounter = 0;

/// A fresh id so two links never merge into one run.
int nextLinkId() => ++_linkCounter;

/// Attributes for a wikilink run showing [shown].
Map<String, Object> wikiAttributes(
  EntityRef ref,
  String shown, {
  String? alias,
}) => {
  ForgeText.wiki: '$ref',
  ForgeText.wikiId: nextLinkId(),
  ForgeText.wikiShown: shown,
  ForgeText.wikiAlias: ?alias,
};

Map<String, Object> _markAttributes(Marks m) => {
  if (m.bold) af.AppFlowyRichTextKeys.bold: true,
  if (m.italic) af.AppFlowyRichTextKeys.italic: true,
  if (m.strike) af.AppFlowyRichTextKeys.strikethrough: true,
  if (m.code) af.AppFlowyRichTextKeys.code: true,
  af.AppFlowyRichTextKeys.href: ?m.href,
};

af.Delta _delta(List<Inline> inlines, String Function(EntityRef) nameOf) {
  final delta = af.Delta();
  void insert(String text, Map<String, Object> attributes) {
    if (text.isNotEmpty) {
      delta.insert(text, attributes: attributes.isEmpty ? null : attributes);
    }
  }

  for (final inline in inlines) {
    switch (inline) {
      case TextRun(:final text, :final marks):
        final parts = text.split('\n');
        for (var i = 0; i < parts.length; i++) {
          if (i > 0) {
            insert('\n', {..._markAttributes(marks), ForgeText.soft: true});
          }
          insert(parts[i], _markAttributes(marks));
        }
      case WikiLink(:final ref, :final alias, :final marks):
        final shown = alias == null || alias.isEmpty ? nameOf(ref) : alias;
        insert(shown, {
          ..._markAttributes(marks),
          ...wikiAttributes(ref, shown, alias: alias),
        });
      case HardBreak():
        insert('\n', {});
    }
  }
  return delta;
}

af.Node _textNode(
  String type,
  af.Delta delta, {
  Map<String, Object?> attributes = const {},
  Iterable<af.Node> children = const [],
}) => af.Node(
  type: type,
  attributes: {'delta': delta.toJson(), ...attributes},
  // The editor takes ownership of the list, so it must be a fresh one.
  children: List.of(children),
);

/// A container never starts empty, or there would be nowhere to type.
List<af.Node> _orBlankLine(List<af.Node> nodes) =>
    nodes.isEmpty ? [af.paragraphNode()] : nodes;

List<af.Node> _nodes(List<Block> blocks, String Function(EntityRef) nameOf) => [
  for (final block in blocks)
    ...switch (block) {
      Paragraph(:final inlines) => [
        _textNode(af.ParagraphBlockKeys.type, _delta(inlines, nameOf)),
      ],
      Heading(:final level, :final inlines) => [
        _textNode(
          af.HeadingBlockKeys.type,
          _delta(inlines, nameOf),
          attributes: {af.HeadingBlockKeys.level: level},
        ),
      ],
      ListBlock(:final items, :final ordered, :final start) => [
        for (final (i, item) in items.indexed)
          _textNode(
            item.checked != null
                ? af.TodoListBlockKeys.type
                : ordered
                ? af.NumberedListBlockKeys.type
                : af.BulletedListBlockKeys.type,
            _delta(item.inlines, nameOf),
            attributes: {
              af.TodoListBlockKeys.checked: ?item.checked,
              if (ordered && item.checked != null) 'ordered': true,
              if (ordered && i == 0) af.NumberedListBlockKeys.number: start,
            },
            children: _nodes(item.children, nameOf),
          ),
      ],
      // The common quote uses the editor's own block, which is easier to edit.
      Quote(children: [Paragraph(:final inlines)]) => [
        _textNode(af.QuoteBlockKeys.type, _delta(inlines, nameOf)),
      ],
      Quote(:final children) => [
        af.Node(
          type: ForgeBlock.quote,
          children: _orBlankLine(_nodes(children, nameOf)),
        ),
      ],
      DmBlock(:final children) => [
        af.Node(
          type: ForgeBlock.dm,
          children: _orBlankLine(_nodes(children, nameOf)),
        ),
      ],
      CodeBlock(:final code, :final language) => [
        _textNode(
          ForgeBlock.code,
          af.Delta()..insert(code),
          attributes: {'language': language},
        ),
      ],
      ImageBlock(:final path, :final alt) => [
        af.Node(type: ForgeBlock.image, attributes: {'path': path, 'alt': alt}),
      ],
      Divider() => [af.Node(type: af.DividerBlockKeys.type)],
    },
];

/// Builds an editor document. [nameOf] supplies the text a link shows.
af.Document documentFromBlocks(
  List<Block> blocks,
  String Function(EntityRef) nameOf,
) => af.Document(
  root: af.Node(type: 'page', children: _orBlankLine(_nodes(blocks, nameOf))),
);

Marks _marks(Map<String, Object?> a) => Marks(
  bold: a[af.AppFlowyRichTextKeys.bold] == true,
  italic: a[af.AppFlowyRichTextKeys.italic] == true,
  strike: a[af.AppFlowyRichTextKeys.strikethrough] == true,
  code: a[af.AppFlowyRichTextKeys.code] == true,
  href: switch (a[af.AppFlowyRichTextKeys.href]) {
    final String s when s.isNotEmpty => s,
    _ => null,
  },
);

/// Reads the styled text of a node back into inline pieces.
List<Inline> _inlines(af.Delta? delta) {
  final out = <Inline>[];
  // A link may be split into several runs, for example by partial bolding.
  Object? linkId;
  Map<String, Object?> link = const {};
  final linkText = StringBuffer();

  void endLink() {
    if (linkId == null) return;
    final ref = EntityRef.tryParse('${link[ForgeText.wiki]}');
    final text = linkText.toString().replaceAll('\n', ' ');
    final shown = link[ForgeText.wikiShown];
    final alias = link[ForgeText.wikiAlias];
    if (ref != null && text.isNotEmpty) {
      out.add(
        WikiLink(
          ref,
          // Edited link text becomes the author's own text for the link.
          alias: text == shown
              ? switch (alias) {
                  final String s => s,
                  _ => null,
                }
              : text,
          marks: _marks(link),
        ),
      );
    }
    linkId = null;
    linkText.clear();
  }

  for (final op in delta ?? af.Delta()) {
    if (op is! af.TextInsert) continue;
    final attributes = <String, Object?>{...?op.attributes};
    final id = attributes[ForgeText.wikiId];
    if (id != null && attributes[ForgeText.wiki] != null) {
      if (id != linkId) {
        endLink();
        linkId = id;
        link = attributes;
      }
      linkText.write(op.text);
      continue;
    }
    endLink();
    final marks = _marks(attributes);
    if (attributes[ForgeText.soft] == true) {
      out.add(TextRun(op.text, marks));
      continue;
    }
    final parts = op.text.split('\n');
    for (var i = 0; i < parts.length; i++) {
      // A newline typed with Shift+Enter is a real line break.
      if (i > 0) out.add(const HardBreak());
      if (parts[i].isNotEmpty) out.add(TextRun(parts[i], marks));
    }
  }
  endLink();
  return out;
}

bool _isListNode(af.Node node) =>
    node.type == af.BulletedListBlockKeys.type ||
    node.type == af.NumberedListBlockKeys.type ||
    node.type == af.TodoListBlockKeys.type;

bool _isOrdered(af.Node node) =>
    node.type == af.NumberedListBlockKeys.type ||
    node.attributes['ordered'] == true;

/// Reads editor nodes back into blocks. Unknown node types keep their text.
List<Block> blocksFromNodes(List<af.Node> nodes) {
  final out = <Block>[];
  var i = 0;
  while (i < nodes.length) {
    final node = nodes[i];
    if (_isListNode(node)) {
      final ordered = _isOrdered(node);
      final items = <ListItem>[];
      final start = switch (node.attributes[af.NumberedListBlockKeys.number]) {
        final int n => n,
        _ => 1,
      };
      while (i < nodes.length &&
          _isListNode(nodes[i]) &&
          _isOrdered(nodes[i]) == ordered) {
        final item = nodes[i];
        items.add(
          ListItem(
            _inlines(item.delta),
            checked: item.type == af.TodoListBlockKeys.type
                ? item.attributes[af.TodoListBlockKeys.checked] == true
                : null,
            children: blocksFromNodes(item.children),
          ),
        );
        i++;
      }
      out.add(ListBlock(items, ordered: ordered, start: start));
      continue;
    }
    i++;
    final children = blocksFromNodes(node.children);
    switch (node.type) {
      case ForgeBlock.dm:
        out.add(DmBlock(children));
      case ForgeBlock.quote:
        out.add(Quote(children));
      case af.QuoteBlockKeys.type:
        out.add(Quote([Paragraph(_inlines(node.delta)), ...children]));
      case ForgeBlock.code:
        out.add(
          CodeBlock(
            node.delta?.toPlainText() ?? '',
            language: '${node.attributes['language'] ?? ''}',
          ),
        );
      case ForgeBlock.image:
        out.add(
          ImageBlock(
            '${node.attributes['path'] ?? ''}',
            alt: '${node.attributes['alt'] ?? ''}',
          ),
        );
      case af.DividerBlockKeys.type:
        out.add(const Divider());
      case af.HeadingBlockKeys.type:
        final level = switch (node.attributes[af.HeadingBlockKeys.level]) {
          final int n => n.clamp(1, 4),
          _ => 1,
        };
        out
          ..add(Heading(level, _inlines(node.delta)))
          ..addAll(children);
      default:
        // Paragraphs, and anything pasted in that Markdown can't hold: keep
        // the words rather than dropping them.
        if (node.delta != null) out.add(Paragraph(_inlines(node.delta)));
        out.addAll(children);
    }
  }
  return out;
}

/// The whole document as blocks.
List<Block> blocksFromDocument(af.Document document) =>
    blocksFromNodes(document.root.children);
