/// Our own picture of a Markdown body: the shared middle ground between the
/// file on disk and the editor.
library;

import '../entity_ref.dart';

/// Text styling applied to a run.
class Marks {
  /// Creates a style set; everything is off by default.
  const Marks({
    this.bold = false,
    this.italic = false,
    this.strike = false,
    this.code = false,
    this.href,
  });

  /// No styling.
  static const Marks none = Marks();

  /// Strong emphasis.
  final bool bold;

  /// Emphasis.
  final bool italic;

  /// Strikethrough.
  final bool strike;

  /// Inline code.
  final bool code;

  /// Link target, or null.
  final String? href;

  /// Copy with some values replaced; [dropLink] clears the link.
  Marks copyWith({
    bool? bold,
    bool? italic,
    bool? strike,
    bool? code,
    String? href,
    bool dropLink = false,
  }) => Marks(
    bold: bold ?? this.bold,
    italic: italic ?? this.italic,
    strike: strike ?? this.strike,
    code: code ?? this.code,
    href: dropLink ? null : href ?? this.href,
  );

  /// Value equality.
  @override
  bool operator ==(Object other) =>
      other is Marks &&
      other.bold == bold &&
      other.italic == italic &&
      other.strike == strike &&
      other.code == code &&
      other.href == href;

  /// Consistent with [operator ==].
  @override
  int get hashCode => Object.hash(bold, italic, strike, code, href);

  /// Short form for test failure messages.
  @override
  String toString() => [
    if (bold) 'b',
    if (italic) 'i',
    if (strike) 's',
    if (code) 'c',
    ?href,
  ].join(',');
}

/// A piece of a line.
sealed class Inline {
  const Inline(this.marks);

  /// Styling of this piece.
  final Marks marks;
}

/// Plain or styled text. A `\n` inside it is a soft line wrap.
final class TextRun extends Inline {
  /// Creates a run.
  const TextRun(this.text, [super.marks = Marks.none]);

  /// The characters.
  final String text;

  /// Value equality.
  @override
  bool operator ==(Object other) =>
      other is TextRun && other.text == text && other.marks == marks;

  /// Consistent with [operator ==].
  @override
  int get hashCode => Object.hash(text, marks);

  /// For test failure messages.
  @override
  String toString() => 'T(${text.replaceAll('\n', r'\n')}|$marks)';
}

/// `[[type/slug]]` or `[[type/slug|shown text]]`.
final class WikiLink extends Inline {
  /// Creates a wikilink.
  const WikiLink(this.ref, {this.alias, Marks marks = Marks.none})
    : super(marks);

  /// Target entity.
  final EntityRef ref;

  /// Custom display text, or null to show the entity's name.
  final String? alias;

  /// Value equality.
  @override
  bool operator ==(Object other) =>
      other is WikiLink &&
      other.ref == ref &&
      other.alias == alias &&
      other.marks == marks;

  /// Consistent with [operator ==].
  @override
  int get hashCode => Object.hash(ref, alias, marks);

  /// For test failure messages.
  @override
  String toString() => 'W($ref|$alias|$marks)';
}

/// A forced line break inside a paragraph.
final class HardBreak extends Inline {
  /// Creates a break.
  const HardBreak() : super(Marks.none);

  /// All breaks are equal.
  @override
  bool operator ==(Object other) => other is HardBreak;

  /// Consistent with [operator ==].
  @override
  int get hashCode => 1;

  /// For test failure messages.
  @override
  String toString() => 'BR';
}

/// A block-level element.
sealed class Block {
  const Block();
}

/// Ordinary text.
final class Paragraph extends Block {
  /// Creates a paragraph.
  const Paragraph(this.inlines);

  /// Content.
  final List<Inline> inlines;
}

/// A heading of level 1 to 4.
final class Heading extends Block {
  /// Creates a heading.
  const Heading(this.level, this.inlines);

  /// 1 to 4.
  final int level;

  /// Content.
  final List<Inline> inlines;
}

/// One list entry.
class ListItem {
  /// Creates an item.
  const ListItem(this.inlines, {this.checked, this.children = const []});

  /// First line of the item.
  final List<Inline> inlines;

  /// Null for a normal item; true or false for a task item.
  final bool? checked;

  /// Nested blocks under the item.
  final List<Block> children;
}

/// A bulleted or numbered list.
final class ListBlock extends Block {
  /// Creates a list.
  const ListBlock(this.items, {this.ordered = false, this.start = 1});

  /// Entries.
  final List<ListItem> items;

  /// Numbered if true.
  final bool ordered;

  /// First number of an ordered list.
  final int start;
}

/// A blockquote.
final class Quote extends Block {
  /// Creates a quote.
  const Quote(this.children);

  /// Quoted blocks.
  final List<Block> children;
}

/// A `> [!dm]` block, removed from everything players see.
final class DmBlock extends Block {
  /// Creates a DM-only block.
  const DmBlock(this.children);

  /// Hidden blocks.
  final List<Block> children;
}

/// A fenced code block.
final class CodeBlock extends Block {
  /// Creates a code block; [code] has no trailing newline.
  const CodeBlock(this.code, {this.language = ''});

  /// Literal content.
  final String code;

  /// Info string, such as `dart`.
  final String language;
}

/// A local image on its own line.
final class ImageBlock extends Block {
  /// Creates an image.
  const ImageBlock(this.path, {this.alt = ''});

  /// Path under `assets/`.
  final String path;

  /// Description.
  final String alt;
}

/// A horizontal rule.
final class Divider extends Block {
  /// Creates a rule.
  const Divider();
}

/// A parsed body.
class MarkdownBody {
  /// Creates a body. A non-empty [unsupported] means "show read-only".
  const MarkdownBody(this.blocks, {this.unsupported = const []});

  /// Content.
  final List<Block> blocks;

  /// Descriptions of things that can't be saved back faithfully.
  final List<String> unsupported;
}

/// Lists every wikilink in [blocks], optionally skipping DM-only blocks.
List<WikiLink> wikiLinksIn(List<Block> blocks, {bool includeDm = true}) {
  final found = <WikiLink>[];
  void inlines(List<Inline> list) => found.addAll(list.whereType<WikiLink>());
  void walk(Block block) {
    switch (block) {
      case Paragraph(inlines: final i) || Heading(inlines: final i):
        inlines(i);
      case ListBlock(:final items):
        for (final item in items) {
          inlines(item.inlines);
          item.children.forEach(walk);
        }
      case Quote(:final children):
        children.forEach(walk);
      case DmBlock(:final children):
        if (includeDm) children.forEach(walk);
      case CodeBlock() || ImageBlock() || Divider():
        break;
    }
  }

  blocks.forEach(walk);
  return found;
}

/// A canonical text dump of blocks, used to compare two bodies.
String describeBlocks(List<Block> blocks) => blocks
    .map(
      (block) => switch (block) {
        Paragraph(:final inlines) => 'P$inlines',
        Heading(:final level, :final inlines) => 'H$level$inlines',
        ListBlock(:final items, :final ordered, :final start) =>
          '${ordered ? 'OL$start' : 'UL'}(${items.map((i) => 'LI${i.checked}${i.inlines}{${describeBlocks(i.children)}}').join(';')})',
        Quote(:final children) => 'Q{${describeBlocks(children)}}',
        DmBlock(:final children) => 'DM{${describeBlocks(children)}}',
        CodeBlock(:final code, :final language) => 'CODE($language|$code)',
        ImageBlock(:final path, :final alt) => 'IMG($path|$alt)',
        Divider() => 'HR',
      },
    )
    .join('\n');
