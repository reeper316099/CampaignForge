import 'dart:io';

import 'package:campaign_forge/domain/format/entity_ref.dart';
import 'package:campaign_forge/domain/format/markdown/model.dart';
import 'package:campaign_forge/domain/format/markdown/normalize.dart';
import 'package:campaign_forge/domain/format/markdown/parser.dart';
import 'package:campaign_forge/domain/format/markdown/writer.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/random_markdown.dart';

void main() {
  final golden = File('test/fixtures/markdown/every-construct.md')
      .readAsStringSync()
      .replaceAll('\r\n', '\n');

  test('every allowed construct round-trips byte for byte', () {
    final parsed = parseMarkdown(golden);
    expect(parsed.unsupported, isEmpty);
    expect(writeMarkdown(parsed.blocks), golden);
  });

  test('other spellings are rewritten into the canonical style', () {
    const cases = {
      '* a\n* b': '- a\n- b\n',
      '__bold__ and _it_': '**bold** and *it*\n',
      'Title\n=====': '# Title\n',
      '***': '---\n',
      '~~~\ncode\n~~~': '```\ncode\n```\n',
      '    indented': '```\nindented\n```\n',
      'a  \nb': 'a\\\nb\n',
      '- a\n\n- b': '- a\n- b\n',
      '1. a\n1. b': '1. a\n2. b\n',
    };
    cases.forEach((input, output) {
      expect(writeMarkdown(parseMarkdown(input).blocks), output, reason: input);
    });
  });

  test('the failures seen in the editor spike do not happen here', () {
    for (final text in [
      '```\nline1\n\nline2\n```\n',
      '> [!dm]\n> secret one\n>\n> secret two\n',
      '4. a\n5. b\n',
      '![a map](assets/maps/town.png)\n',
      'a\n\n---\n\nb\n',
      '**bold with *italic* inside** end\n',
      '**see `x`**\n',
      '- a\n\ntext\n\n> q\n\n## h\n',
    ]) {
      expect(writeMarkdown(parseMarkdown(text).blocks), text, reason: text);
    }
  });

  test('a DM block is recognized and a normal quote is not', () {
    expect(parseMarkdown('> [!dm]\n> x').blocks.single, isA<DmBlock>());
    expect(parseMarkdown('> [!DM]\n>\n> x').blocks.single, isA<DmBlock>());
    expect(parseMarkdown('> [!dm] inline x').blocks.single, isA<Quote>());
    expect(parseMarkdown(r'> \[!dm\] x').blocks.single, isA<Quote>());
    // A lazy continuation line is still inside the hidden block.
    final lazy = parseMarkdown('> [!dm]\nstill secret').blocks.single;
    expect(lazy, isA<DmBlock>());
    expect(describeBlocks([lazy]), contains('still secret'));
  });

  test('raw HTML stays visible text and is written escaped', () {
    final body = parseMarkdown('<script>alert(1)</script>');
    expect(body.blocks.single, isA<Paragraph>());
    expect(writeMarkdown(body.blocks), startsWith(r'\<script>'));
  });

  test('constructs we cannot save are reported', () {
    for (final text in [
      '| a |\n|---|\n| 1 |',
      '##### deep',
      'text ![x](assets/a.png) more',
      '![x](https://example.com/a.png)',
      '![x](assets/../secret.png)',
      '[x](javascript:alert(1))',
      '[x](file:///etc/passwd)',
      '[x](https://example.com "title")',
    ]) {
      expect(parseMarkdown(text).unsupported, isNotEmpty, reason: text);
    }
  });

  test('wikilinks are found, and DM-only ones can be skipped', () {
    final blocks = parseMarkdown(golden).blocks;
    const lanterns = EntityRef('faction', 'ash-lanterns');
    expect(wikiLinksIn(blocks).where((w) => w.ref == lanterns), hasLength(2));
    expect(
      wikiLinksIn(blocks, includeDm: false).where((w) => w.ref == lanterns),
      hasLength(1),
    );
    expect(wikiLinksIn(parseMarkdown('`[[npc/a]]`').blocks), isEmpty);
  });

  test('trimming a line never leaves a break at the edge', () {
    final blocks = normalizeBlocks(const [
      Paragraph([TextRun(' '), HardBreak(), TextRun('text')]),
    ]);
    expect(describeBlocks(blocks), 'P[T(text|)]');
  });

  test('styled punctuation glued to a word is refused, not mangled', () {
    // CommonMark cannot express this without a space or HTML.
    const glued = [
      Paragraph([TextRun('ab'), TextRun('(x)', Marks(bold: true))]),
    ];
    expect(writeMarkdownChecked(glued), isNull);
    const spaced = [
      Paragraph([TextRun('ab '), TextRun('(x)', Marks(bold: true))]),
    ];
    expect(writeMarkdownChecked(spaced), 'ab **(x)**\n');
  });

  test('2,000 seeded random bodies survive writing and reading', () {
    final failures = <String>[];
    for (var seed = 0; seed < 2000; seed++) {
      final blocks = normalizeBlocks(RandomMarkdown(seed).body());
      final text = writeMarkdown(blocks);
      final back = parseMarkdown(text).blocks;
      if (describeBlocks(back) != describeBlocks(blocks) ||
          writeMarkdown(back) != text) {
        failures.add(
          'seed $seed\n--- text\n$text\n--- wanted\n${describeBlocks(blocks)}'
          '\n--- got\n${describeBlocks(back)}',
        );
      }
    }
    expect(
      failures,
      isEmpty,
      reason:
          '${failures.length} failed. First:\n'
          '${failures.isEmpty ? '' : (failures..sort((a, b) => a.length.compareTo(b.length))).take(3).join('\n\n')}',
    );
  });
}
