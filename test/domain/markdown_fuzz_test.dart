import 'dart:math';

import 'package:campaign_forge/domain/format/markdown/model.dart';
import 'package:campaign_forge/domain/format/markdown/normalize.dart';
import 'package:campaign_forge/domain/format/markdown/parser.dart';
import 'package:campaign_forge/domain/format/markdown/writer.dart';
import 'package:flutter_test/flutter_test.dart';

/// Fragments that collide in awkward ways when typed by hand.
const List<String> _fragments = [
  'a', 'word', ' ', ' ', ' ', '\n', '\n', '\n\n', '*', '**', '_', '~~', '`', //
  '```', '[', ']', '(', ')', '[[npc/a]]', '> ', '> [!dm]\n', '- ', '1. ', '# ',
  '---', '\\', '<b>', '!', '|', '=', '  \n', '\t', '    ', '[x] ', ':',
  '[l](https://e.com)', '![i](assets/a.png)', '&amp;', '龍',
];

String _junk(int seed) {
  final r = Random(seed);
  return [
    for (var i = 0; i < 2 + r.nextInt(30); i++)
      _fragments[r.nextInt(_fragments.length)],
  ].join();
}

void main() {
  test('20,000 random raw inputs: saving never silently changes content', () {
    var saved = 0;
    var refused = 0;
    var unsupported = 0;
    for (var seed = 0; seed < 20000; seed++) {
      final input = _junk(seed);
      final body = parseMarkdown(input);
      if (body.unsupported.isNotEmpty) {
        unsupported++;
        continue;
      }
      final text = writeMarkdownChecked(body.blocks);
      if (text == null) {
        refused++;
        continue;
      }
      saved++;
      expect(
        describeBlocks(parseMarkdown(text).blocks),
        describeBlocks(body.blocks),
        reason: 'seed $seed: $input',
      );
    }
    printOnFailure('saved $saved, refused $refused, unsupported $unsupported');
    // ignore: avoid_print
    print('raw fuzz: saved $saved, refused $refused, read-only $unsupported');
    // Refusing is safe but annoying, so it has to stay rare.
    expect(refused, lessThan(20000 ~/ 50));
  });

  test('styles touching without spaces are saved or refused, never lost', () {
    const marks = [
      Marks.none,
      Marks(bold: true),
      Marks(italic: true),
      Marks(bold: true, italic: true),
      Marks(strike: true),
      Marks(code: true),
    ];
    const words = ['ab', 'c', ' ', '(x)', '.', '"q"'];
    var refused = 0;
    for (var seed = 0; seed < 5000; seed++) {
      final r = Random(seed);
      final blocks = normalizeBlocks([
        Paragraph([
          for (var i = 0; i < 1 + r.nextInt(5); i++)
            TextRun(
              words[r.nextInt(words.length)],
              marks[r.nextInt(marks.length)],
            ),
        ]),
      ]);
      final text = writeMarkdownChecked(blocks);
      if (text == null) refused++;
    }
    // ignore: avoid_print
    print('adjacent-style fuzz: refused $refused of 5000');
    // Seeded, so the count is stable (513 when written). A rise means the
    // writer got worse.
    expect(refused, lessThan(550));
  });
}
