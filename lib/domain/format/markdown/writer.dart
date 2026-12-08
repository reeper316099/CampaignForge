/// Block model back to Markdown, in one canonical style:
/// `-` bullets, `*italic*`, `**bold**`, one blank line between blocks.
library;

import 'model.dart';
import 'normalize.dart';
import 'parser.dart';

/// Escapes characters that would otherwise be read as formatting.
String _escapeText(String text) {
  final out = StringBuffer();
  final alnum = RegExp(r'[\p{L}\p{N}]', unicode: true);
  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    final prev = i > 0 ? text[i - 1] : '';
    final next = i + 1 < text.length ? text[i + 1] : '';
    final needs = switch (c) {
      r'\' || '`' || '*' || '~' || '[' || ']' || '<' => true,
      // snake_case stays readable: an underscore inside a word is literal.
      '_' => !(alnum.hasMatch(prev) && alnum.hasMatch(next)),
      _ => false,
    };
    if (needs) out.write(r'\');
    out.write(c);
  }
  return out.toString();
}

/// Escapes a line start that would turn text into a heading, list, quote or rule.
String _escapeLineStart(String line) {
  if (RegExp(r'^(#{1,6}([ \t]|$)|>|[-+]([ \t]|$)|[-=]+[ \t]*$)')
          .hasMatch(line) ||
      RegExp(r'^(-[ \t]*){3,}$').hasMatch(line) ||
      line.startsWith('|')) {
    return '\\$line';
  }
  final ordered = RegExp(r'^(\d{1,9})([.)])([ \t]|$)').firstMatch(line);
  if (ordered != null) {
    return '${ordered[1]}\\${line.substring(ordered[1]?.length ?? 0)}';
  }
  return line;
}

/// Wraps code in enough backticks that its own backticks stay literal.
String _codeSpan(String code) {
  final runs = RegExp('`+').allMatches(code).map((m) => m[0]?.length ?? 0);
  var n = 1;
  while (runs.contains(n)) {
    n++;
  }
  final fence = '`' * n;
  final pad =
      code.startsWith('`') ||
          code.endsWith('`') ||
          (code.startsWith(' ') && code.endsWith(' ') && code.trim().isNotEmpty)
      ? ' '
      : '';
  return '$fence$pad$code$pad$fence';
}

/// Escapes a link destination.
String _destination(String href) => href.contains(RegExp(r'[\s()<>]'))
    ? '<${href.replaceAll('<', '%3C').replaceAll('>', '%3E')}>'
    : href;

/// A styling that is written as opening and closing markers.
typedef _Mark = ({String open, String close, String key});

/// The markers a run needs, outermost first.
List<_Mark> _markers(Marks m) => [
  if (m.href case final href?)
    (open: '[', close: '](${_destination(href)})', key: 'a $href'),
  if (m.strike) (open: '~~', close: '~~', key: 's'),
  if (m.bold) (open: '**', close: '**', key: 'b'),
  if (m.italic) (open: '*', close: '*', key: 'i'),
];

/// Writes runs, keeping markers open across neighbours that share them.
String _writeInlines(List<Inline> inlines) {
  final out = StringBuffer();
  final open = <_Mark>[];

  void closeDownTo(int depth) {
    while (open.length > depth) {
      out.write(open.removeLast().close);
    }
  }

  for (var i = 0; i < inlines.length; i++) {
    final inline = inlines[i];
    if (inline is HardBreak) {
      // Styling does not carry across a forced line break.
      closeDownTo(0);
      out.write('\\\n');
      continue;
    }
    final wanted = _markers(inline.marks);
    var keep = 0;
    while (keep < open.length && wanted.any((w) => w.key == open[keep].key)) {
      keep++;
    }
    closeDownTo(keep);
    final missing = [
      for (final w in wanted)
        if (!open.any((o) => o.key == w.key)) w,
    ];
    // Open the longest-lasting style first so it nests outside the others.
    int span(_Mark mark) {
      var n = i;
      while (n < inlines.length &&
          _markers(inlines[n].marks).any((m) => m.key == mark.key)) {
        n++;
      }
      return n - i;
    }

    missing.sort((a, b) => span(b).compareTo(span(a)));
    for (final mark in missing) {
      out.write(mark.open);
      open.add(mark);
    }
    switch (inline) {
      case TextRun(:final text, :final marks):
        out.write(marks.code ? _codeSpan(text) : _escapeText(text));
      case WikiLink(:final ref, :final alias):
        final shown = alias?.replaceAllMapped(
          RegExp(r'[\]\[\\|]'),
          (m) => '\\${m[0]}',
        );
        out.write('[[$ref${shown == null ? '' : '|$shown'}]]');
      case HardBreak():
        break;
    }
  }
  closeDownTo(0);
  return out.toString();
}

/// Writes inline content as one or more safe lines.
String _writeLines(List<Inline> inlines) =>
    _writeInlines(inlines).split('\n').map(_escapeLineStart).join('\n');

/// Prefixes every line: [first] on the first, [rest] on the others.
String _prefix(String text, String first, String rest) {
  final lines = text.split('\n');
  return [
    for (var i = 0; i < lines.length; i++)
      i == 0
          ? '$first${lines[i]}'
          : lines[i].isEmpty
          ? rest.trimRight()
          : '$rest${lines[i]}',
  ].join('\n');
}

/// Writes one list; the marker alternates so neighbouring lists stay apart.
String _writeList(ListBlock list) {
  final items = <String>[];
  for (var i = 0; i < list.items.length; i++) {
    final item = list.items[i];
    final marker = list.ordered ? '${list.start + i}. ' : '- ';
    final box = switch (item.checked) {
      null => '',
      true => '[x] ',
      false => '[ ] ',
    };
    final body = StringBuffer('$box${_writeLines(item.inlines)}');
    for (final child in item.children) {
      // Nested lists sit directly under the item; other blocks need a gap.
      body.write(child is ListBlock ? '\n' : '\n\n');
      body.write(_writeBlock(child));
    }
    items.add(
      _prefix(body.toString().trimRight(), marker, ' ' * marker.length),
    );
  }
  return items.join('\n');
}

/// Writes one block without a trailing newline.
String _writeBlock(Block block) {
  switch (block) {
    case Paragraph(:final inlines):
      return _writeLines(inlines);
    case Heading(:final level, :final inlines):
      var text = _writeInlines(inlines);
      // A trailing "#" would be read as the heading's closing marker.
      if (text.endsWith('#')) {
        text = '${text.substring(0, text.length - 1)}\\#';
      }
      return '${'#' * level} $text'.trimRight();
    case ListBlock():
      return _writeList(block);
    case Quote(:final children):
      final inner = _writeAll(children);
      return inner.isEmpty ? '>' : _prefix(inner, '> ', '> ');
    case DmBlock(:final children):
      final inner = _writeAll(children);
      if (inner.isEmpty) return '> [!dm]';
      // A paragraph joins the marker line; other blocks need a gap.
      final gap = children.first is Paragraph ? '\n' : '\n\n';
      return _prefix('[!dm]$gap$inner', '> ', '> ');
    case CodeBlock(:final code, :final language):
      var n = 3;
      for (final m in RegExp('`{3,}').allMatches(code)) {
        final length = m[0]?.length ?? 0;
        if (length >= n) n = length + 1;
      }
      final fence = '`' * n;
      return '$fence$language\n$code${code.isEmpty ? '' : '\n'}$fence';
    case ImageBlock(:final path, :final alt):
      return '![${_escapeText(alt)}](${_destination(path)})';
    case Divider():
      return '---';
  }
}

/// Joins blocks with blank lines.
String _writeAll(List<Block> blocks) => blocks.map(_writeBlock).join('\n\n');

/// Serializes blocks. The result ends with one newline, or is empty.
String writeMarkdown(List<Block> blocks) {
  final text = _writeAll(normalizeBlocks(blocks));
  return text.isEmpty ? '' : '$text\n';
}

/// Serializes [blocks] and proves the text reads back as the same content.
///
/// Returns null when some formatting can't be expressed in Markdown, so the
/// caller can report it instead of silently losing it.
String? writeMarkdownChecked(List<Block> blocks) {
  final wanted = normalizeBlocks(blocks);
  final text = writeMarkdown(wanted);
  final back = parseMarkdown(text).blocks;
  return describeBlocks(back) == describeBlocks(wanted) ? text : null;
}
