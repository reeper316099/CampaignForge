/// Seeded random bodies built only from allowed constructs.
library;

import 'dart:math';

import 'package:campaign_forge/domain/format/entity_ref.dart';
import 'package:campaign_forge/domain/format/markdown/model.dart';

/// Generates the same blocks every time for the same seed.
class RandomMarkdown {
  /// Seeds the generator.
  RandomMarkdown(int seed) : _random = Random(seed);

  final Random _random;

  /// Words that include characters Markdown treats specially.
  static const List<String> _words = [
    'harbor', 'smith', 'owes', 'the', 'guild', 'a', 'favor', 'snake_case', //
    '2*3', '[x]', '#4', '1.', '-', '+', '>', '=', '~', '`tick`', r'back\slash',
    '<b>', '|', '_lead', 'trail_', '!', '(paren)', '龍', '&amp;', '**', '---',
  ];

  T _pick<T>(List<T> list) => list[_random.nextInt(list.length)];

  String _text(int max) =>
      [for (var i = 0; i <= _random.nextInt(max); i++) _pick(_words)].join(' ');

  /// One styled or plain piece. Styled pieces are whole words.
  Inline _inline() => switch (_random.nextInt(10)) {
    0 => TextRun(_text(3), const Marks(bold: true)),
    1 => TextRun(_text(3), const Marks(italic: true)),
    2 => TextRun(_text(3), const Marks(bold: true, italic: true)),
    3 => TextRun(_text(2), const Marks(strike: true)),
    4 => TextRun(_text(2), const Marks(code: true)),
    5 => TextRun(_text(2), const Marks(href: 'https://example.com/x_y')),
    6 => const WikiLink(EntityRef('npc', 'marta-ironvale')),
    7 => const WikiLink(EntityRef('faction', 'ash-lanterns'), alias: 'them'),
    _ => TextRun(_text(5)),
  };

  /// A line of pieces separated by spaces, sometimes with a break.
  List<Inline> inlines() {
    final out = <Inline>[];
    final n = 1 + _random.nextInt(5);
    for (var i = 0; i < n; i++) {
      if (i > 0) {
        out.add(
          _random.nextInt(12) == 0
              ? const HardBreak()
              : TextRun(_random.nextInt(8) == 0 ? '\n' : ' '),
        );
      }
      out.add(_inline());
    }
    return out;
  }

  /// A single block; [depth] limits nesting.
  Block block(int depth) => switch (_random.nextInt(depth > 1 ? 5 : 9)) {
    0 => Heading(1 + _random.nextInt(4), inlines()),
    1 => CodeBlock(
      '${_text(4)}\n\n  ${_text(3)}',
      language: _pick(['', 'text']),
    ),
    2 => ImageBlock('assets/maps/a.png', alt: _text(3)),
    3 => const Divider(),
    4 => Paragraph(inlines()),
    5 => ListBlock([
      for (var i = 0; i <= _random.nextInt(3); i++)
        ListItem(
          inlines(),
          checked: _pick([null, null, true, false]),
          children: _random.nextInt(4) == 0 ? [block(depth + 1)] : const [],
        ),
    ], ordered: _random.nextBool()),
    6 => Quote([
      for (var i = 0; i <= _random.nextInt(2); i++) block(depth + 1),
    ]),
    7 => DmBlock([
      for (var i = 0; i <= _random.nextInt(2); i++) block(depth + 1),
    ]),
    _ => Paragraph(inlines()),
  };

  /// A whole body.
  List<Block> body() => [
    for (var i = 0; i <= _random.nextInt(6); i++) block(0),
  ];
}
