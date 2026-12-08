/// Markdown text to our block model, limited to the Forge subset.
library;

import 'package:markdown/markdown.dart' as md;

import '../entity_ref.dart';
import '../paths.dart';
import 'model.dart';
import 'normalize.dart';

/// Matches `[[type/slug]]` and `[[type/slug|text]]` before normal link parsing.
class _WikiLinkSyntax extends md.InlineSyntax {
  _WikiLinkSyntax()
    : super(
        r'\[\[([a-z0-9-]+/[a-z0-9-]+)(?:\|((?:\\.|[^\]\\\n])+))?\]\]',
        startCharacter: 0x5B,
      );

  /// Emits a `wikilink` element, or leaves invalid refs as ordinary text.
  @override
  bool onMatch(md.InlineParser parser, Match match) {
    // Safe: group 1 is not optional in the pattern.
    final ref = match.group(1)!;
    if (EntityRef.tryParse(ref) == null) {
      parser.addNode(md.Text(match[0] ?? ''));
      return true;
    }
    final element = md.Element.empty('wikilink')..attributes['ref'] = ref;
    final alias = match.group(2);
    if (alias != null) {
      element.attributes['alias'] = alias.replaceAllMapped(
        RegExp(r'\\([\]\\|\[])'),
        (m) => m[1] ?? '',
      );
    }
    parser.addNode(element);
    return true;
  }
}

/// A parser configured with only the constructs we support. Raw HTML is not
/// recognized at all, so it stays visible text and is never rendered.
md.Document _document() => md.Document(
  withDefaultBlockSyntaxes: false,
  withDefaultInlineSyntaxes: false,
  encodeHtml: false,
  blockSyntaxes: const [
    md.EmptyBlockSyntax(),
    md.SetextHeaderSyntax(),
    md.HeaderSyntax(),
    md.FencedCodeBlockSyntax(),
    md.CodeBlockSyntax(),
    md.BlockquoteSyntax(),
    md.HorizontalRuleSyntax(),
    md.UnorderedListWithCheckboxSyntax(),
    md.OrderedListWithCheckboxSyntax(),
    md.TableSyntax(),
    md.ParagraphSyntax(),
  ],
  inlineSyntaxes: [
    _WikiLinkSyntax(),
    md.EscapeSyntax(),
    md.LinkSyntax(),
    md.ImageSyntax(),
    md.AutolinkSyntax(),
    md.LineBreakSyntax(),
    md.EmphasisSyntax.asterisk(),
    md.EmphasisSyntax.underscore(),
    md.CodeSyntax(),
    md.SoftLineBreakSyntax(),
    md.StrikethroughSyntax(),
  ],
);

const Set<String> _blockTags = {
  'p', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'ul', 'ol', 'blockquote', //
  'pre', 'hr', 'table',
};

/// True if [href] is a link we allow: web or mail only.
bool isAllowedLink(String href) {
  final scheme = Uri.tryParse(href)?.scheme.toLowerCase();
  return scheme == 'https' || scheme == 'http' || scheme == 'mailto';
}

/// True if [src] points at a safe file under `assets/`.
bool isLocalAsset(String src) =>
    src.startsWith('assets/') && checkRelativePath(src) is SafePath;

/// Walks the package's tree and builds ours, noting anything unsupported.
class _Converter {
  final List<String> unsupported = [];

  /// Converts a list of nodes that sit where blocks are expected.
  List<Block> blocks(List<md.Node> nodes) {
    final out = <Block>[];
    var loose = <md.Node>[];
    void flush() {
      if (loose.isEmpty) return;
      out.addAll(paragraph(loose));
      loose = [];
    }

    for (final node in nodes) {
      if (node is md.Element && _blockTags.contains(node.tag)) {
        flush();
        out.addAll(block(node));
      } else {
        loose.add(node);
      }
    }
    flush();
    return out;
  }

  /// Converts one block element.
  List<Block> block(md.Element e) {
    final children = e.children ?? const <md.Node>[];
    switch (e.tag) {
      case 'p':
        return paragraph(children);
      case 'h1' || 'h2' || 'h3' || 'h4':
        return [Heading(int.parse(e.tag.substring(1)), inlines(children))];
      case 'h5' || 'h6':
        unsupported.add('headings deeper than level 4');
        return [Heading(4, inlines(children))];
      case 'ul' || 'ol':
        return [list(e)];
      case 'blockquote':
        return [quote(children)];
      case 'pre':
        return [codeBlock(e)];
      case 'hr':
        return const [Divider()];
      default:
        unsupported.add('tables');
        return [
          Paragraph([TextRun(e.textContent)]),
        ];
    }
  }

  /// A paragraph, or an image block if the image stands alone.
  List<Block> paragraph(List<md.Node> nodes) {
    if (nodes case [final md.Element img] when img.tag == 'img') {
      final src = Uri.decodeFull(img.attributes['src'] ?? '');
      if (!isLocalAsset(src)) {
        unsupported.add('images that are not local assets/ files');
      }
      if (img.attributes.containsKey('title')) {
        unsupported.add('image titles');
      }
      return [ImageBlock(src, alt: img.attributes['alt'] ?? '')];
    }
    return [Paragraph(inlines(nodes))];
  }

  /// A bullet, numbered or task list.
  ListBlock list(md.Element e) {
    final items = <ListItem>[];
    for (final child in e.children ?? const <md.Node>[]) {
      if (child is! md.Element) continue;
      final content = List<md.Node>.of(child.children ?? const []);
      bool? checked;
      bool takeCheckbox(List<md.Node> list) {
        if (list.firstOrNull case final md.Element box
            when box.tag == 'input') {
          checked = box.attributes.containsKey('checked');
          list.removeAt(0);
          return true;
        }
        return false;
      }

      if (!takeCheckbox(content)) {
        // In a "loose" list the checkbox sits inside the first paragraph.
        if (content.firstOrNull case final md.Element p when p.tag == 'p') {
          final inner = List<md.Node>.of(p.children ?? const []);
          if (takeCheckbox(inner)) content[0] = md.Element('p', inner);
        }
      }
      final converted = blocks(content);
      final first = converted.firstOrNull;
      items.add(
        first is Paragraph
            ? ListItem(
                first.inlines,
                checked: checked,
                children: converted.sublist(1),
              )
            : ListItem(const [], checked: checked, children: converted),
      );
    }
    return ListBlock(
      items,
      ordered: e.tag == 'ol',
      start: int.tryParse(e.attributes['start'] ?? '') ?? 1,
    );
  }

  /// A blockquote, or a DM block if its first line is `[!dm]`.
  Block quote(List<md.Node> nodes) {
    final inner = blocks(nodes);
    final first = inner.firstOrNull;
    if (first is Paragraph) {
      final lead = first.inlines.firstOrNull;
      if (lead is TextRun && lead.marks == Marks.none) {
        final marker = RegExp(r'^\[!dm\][ \t]*(\n|$)', caseSensitive: false);
        final match = marker.firstMatch(lead.text);
        // "[!dm]" followed by a hard break also counts.
        final alone =
            match != null && (match[1] == '\n' || first.inlines.length == 1);
        final beforeBreak =
            lead.text.trim().toLowerCase() == '[!dm]' &&
            first.inlines.length > 1 &&
            first.inlines[1] is HardBreak;
        if (alone || beforeBreak) {
          final rest = <Inline>[
            if (!beforeBreak && lead.text.length > match!.end)
              TextRun(lead.text.substring(match.end)),
            ...first.inlines.skip(beforeBreak ? 2 : 1),
          ];
          return DmBlock([
            if (rest.isNotEmpty) Paragraph(rest),
            ...inner.skip(1),
          ]);
        }
      }
    }
    return Quote(inner);
  }

  /// A fenced or indented code block.
  CodeBlock codeBlock(md.Element pre) {
    final code = pre.children?.whereType<md.Element>().firstOrNull;
    var text = (code ?? pre).textContent;
    if (text.endsWith('\n')) text = text.substring(0, text.length - 1);
    final language = code?.attributes['class'] ?? '';
    return CodeBlock(
      text,
      language: language.startsWith('language-') ? language.substring(9) : '',
    );
  }

  /// Flattens nested inline elements into styled runs.
  List<Inline> inlines(List<md.Node> nodes) {
    final out = <Inline>[];
    void walk(md.Node node, Marks marks) {
      if (node is md.Text) {
        out.add(TextRun(node.text, marks));
        return;
      }
      if (node is! md.Element) return;
      final children = node.children ?? const <md.Node>[];
      void each(Marks m) {
        for (final child in children) {
          walk(child, m);
        }
      }

      switch (node.tag) {
        case 'strong':
          each(marks.copyWith(bold: true));
        case 'em':
          each(marks.copyWith(italic: true));
        case 'del':
          each(marks.copyWith(strike: true));
        case 'code':
          out.add(TextRun(node.textContent, marks.copyWith(code: true)));
        case 'br':
          out.add(const HardBreak());
        case 'a':
          final href = node.attributes['href'] ?? '';
          if (!isAllowedLink(href)) {
            unsupported.add('links that are not http, https or mailto');
          }
          if (node.attributes.containsKey('title')) {
            unsupported.add('link titles');
          }
          each(marks.copyWith(href: href));
        case 'wikilink':
          out.add(
            WikiLink(
              // Safe: the syntax only emits elements with a parseable ref.
              EntityRef.tryParse(node.attributes['ref']!)!,
              alias: node.attributes['alias'],
              marks: marks,
            ),
          );
        case 'img':
          unsupported.add('images in the middle of a line of text');
          out.add(TextRun(node.attributes['alt'] ?? '', marks));
        default:
          each(marks);
      }
    }

    for (final node in nodes) {
      walk(node, Marks.none);
    }
    return out;
  }
}

/// Parses a Markdown body.
MarkdownBody parseMarkdown(String text) {
  final converter = _Converter();
  final nodes = _document().parse(text.replaceAll('\r\n', '\n'));
  final blocks = normalizeBlocks(converter.blocks(nodes));
  return MarkdownBody(
    blocks,
    unsupported: converter.unsupported.toSet().toList(),
  );
}
