/// Puts a block tree into its one canonical shape, so that equal content is
/// always written the same way.
library;

import 'model.dart';

/// Merges neighbouring runs and settles which spaces carry styling.
///
/// Markdown cannot express a bold or italic span that starts or ends with a
/// space, so a space keeps a style only if the text on both sides has it too.
List<Inline> normalizeInlines(List<Inline> inlines) {
  // 1. Cut text into words and gaps. Code stays whole.
  final pieces = <Inline>[];
  for (final inline in inlines) {
    if (inline is! TextRun) {
      pieces.add(inline);
    } else if (inline.marks.code) {
      final code = inline.text.replaceAll('\n', ' ');
      if (code.isNotEmpty) pieces.add(TextRun(code, inline.marks));
    } else {
      for (final m in RegExp(r'\s+|\S+').allMatches(inline.text)) {
        pieces.add(TextRun(m[0] ?? '', inline.marks));
      }
    }
  }
  // 2. Give each gap only the styles shared by both of its neighbours.
  for (var i = 0; i < pieces.length; i++) {
    if (!_isGap(pieces[i])) continue;
    final gap = pieces[i] as TextRun;
    Marks side(int step) {
      var n = i + step;
      while (n >= 0 && n < pieces.length && _isGap(pieces[n])) {
        n += step;
      }
      return n >= 0 && n < pieces.length ? pieces[n].marks : Marks.none;
    }

    final before = side(-1);
    final after = side(1);
    final own = gap.marks;
    pieces[i] = TextRun(
      gap.text,
      Marks(
        bold: own.bold && before.bold && after.bold,
        italic: own.italic && before.italic && after.italic,
        strike: own.strike && before.strike && after.strike,
        href: before.href == own.href && after.href == own.href
            ? own.href
            : null,
      ),
    );
  }
  // Trimming can expose a new edge, so repeat until nothing changes.
  var result = _merge(pieces);
  while (true) {
    final next = _merge(_trimLineEdges(result));
    if (next.length == result.length &&
        Iterable<int>.generate(next.length)
            .every((i) => next[i] == result[i])) {
      return next;
    }
    result = next;
  }
}

/// True for a run made only of whitespace outside code.
bool _isGap(Inline inline) =>
    inline is TextRun && !inline.marks.code && inline.text.trim().isEmpty;

/// Merges neighbouring text runs with identical styling.
List<Inline> _merge(List<Inline> inlines) {
  final merged = <Inline>[];
  for (final inline in inlines) {
    final last = merged.lastOrNull;
    if (inline is TextRun && last is TextRun && last.marks == inline.marks) {
      merged.last = TextRun('${last.text}${inline.text}', last.marks);
    } else {
      merged.add(inline);
    }
  }
  return merged;
}

/// Removes spaces and breaks that Markdown would drop at line and block edges.
List<Inline> _trimLineEdges(List<Inline> inlines) {
  final out = List<Inline>.of(inlines);
  while (out.isNotEmpty && out.last is HardBreak) {
    out.removeLast();
  }
  while (out.isNotEmpty && out.first is HardBreak) {
    out.removeAt(0);
  }
  for (var i = 0; i < out.length; i++) {
    final run = out[i];
    if (run is! TextRun || run.marks.code) continue;
    // Spaces touching a soft or hard line break are not preserved.
    var text = run.text.replaceAll(RegExp(r'[ \t]*\n[ \t\n]*'), '\n');
    if (i == 0 || out[i - 1] is HardBreak) {
      text = text.replaceFirst(RegExp(r'^[ \t\n]+'), '');
    }
    if (i == out.length - 1 || out[i + 1] is HardBreak) {
      text = text.replaceFirst(RegExp(r'[ \t\n]+$'), '');
    }
    out[i] = TextRun(text, run.marks);
  }
  out.removeWhere((i) => i is TextRun && i.text.isEmpty);
  return out;
}

/// Normalizes every block, dropping empty ones and joining adjacent lists.
List<Block> normalizeBlocks(List<Block> blocks) {
  final out = <Block>[];
  for (final block in blocks) {
    final Block? next = switch (block) {
      Paragraph(:final inlines) => switch (normalizeInlines(inlines)) {
        [] => null,
        final i => Paragraph(i),
      },
      // A heading is one line, so breaks become spaces before merging.
      Heading(:final level, :final inlines) => Heading(
        level,
        normalizeInlines([
          for (final i in inlines)
            if (i is TextRun)
              TextRun(i.text.replaceAll('\n', ' '), i.marks)
            else if (i is HardBreak)
              const TextRun(' ')
            else
              i,
        ]),
      ),
      ListBlock(:final items, :final ordered, :final start) => switch ([
        for (final item in items)
          ListItem(
            normalizeInlines(item.inlines),
            checked: item.checked,
            children: normalizeBlocks(item.children),
          ),
      ]) {
        [] => null,
        final i => ListBlock(i, ordered: ordered, start: ordered ? start : 1),
      },
      Quote(:final children) => Quote(normalizeBlocks(children)),
      DmBlock(:final children) => DmBlock(normalizeBlocks(children)),
      CodeBlock(:final code, :final language) => CodeBlock(
        code,
        language: language,
      ),
      ImageBlock() || Divider() => block,
    };
    if (next == null) continue;
    final last = out.lastOrNull;
    if (next is ListBlock &&
        last is ListBlock &&
        last.ordered == next.ordered) {
      // Two such lists in a row would be read back as one anyway.
      out.last = ListBlock(
        [...last.items, ...next.items],
        ordered: last.ordered,
        start: last.start,
      );
    } else {
      out.add(next);
    }
  }
  return out;
}
