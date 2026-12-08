import 'dart:math';

import 'package:campaign_forge/domain/format/front_matter.dart';
import 'package:campaign_forge/domain/format/yaml_subset.dart';
import 'package:campaign_forge/domain/format/yaml_writer.dart';
import 'package:flutter_test/flutter_test.dart';

/// The error code a YAML source is rejected with, or null if accepted.
String? _code(String source) => switch (parseYamlSubset(source)) {
  YamlOk() => null,
  YamlRejected(:final issue) => issue.code,
};

/// A random value made only of types the format allows.
Object? _value(Random r, int depth) {
  const strings = [
    '', 'plain', 'with "quotes"', r'back\slash', 'line\nbreak', 'tab\there', //
    'a: b', '- dash', '# hash', '&anchor', '*alias', '!tag', 'true', 'null',
    '12', 'ünï 龍 🐉', '\u0001\u007f\u2028\uFEFF', '  padded  ', '---',
  ];
  return switch (r.nextInt(depth > 2 ? 5 : 7)) {
    0 => strings[r.nextInt(strings.length)],
    1 => r.nextInt(2000) - 1000,
    2 => r.nextInt(100) + 0.5,
    3 => r.nextBool(),
    4 => null,
    5 => [for (var i = r.nextInt(3); i > 0; i--) _value(r, depth + 1)],
    _ => <String, Object?>{
      for (var i = r.nextInt(3); i > 0; i--)
        '${['k', 'a b', 'true', 'x-y'][r.nextInt(4)]}$i': _value(r, depth + 1),
    },
  };
}

void main() {
  group('restricted YAML', () {
    test('rejects anchors, aliases and the billion laughs', () {
      expect(_code('a: &x 1'), 'yaml.alias');
      expect(_code('a: &x [1]\nb: *x'), 'yaml.alias');
      expect(
        _code(
          'a: &a ["l","l","l","l","l","l","l","l","l"]\n'
          'b: &b [*a,*a,*a,*a,*a,*a,*a,*a,*a]\n'
          'c: [*b,*b,*b,*b,*b,*b,*b,*b,*b]',
        ),
        'yaml.alias',
      );
    });

    test('rejects tags, directives and several documents', () {
      expect(_code('a: !foo bar'), 'yaml.tag');
      expect(_code('a: !!python/object x'), 'yaml.tag');
      expect(_code('%YAML 1.2\n---\na: 1'), 'yaml.tag');
      expect(_code('a: 1\n---\nb: 2'), 'yaml.documents');
      expect(_code('a: 1\n...\n'), 'yaml.documents');
    });

    test('rejects duplicate keys, non-text keys and non-maps', () {
      expect(_code('a: 1\na: 2'), 'yaml.syntax');
      expect(_code('x: {a: 1, a: 2}'), 'yaml.syntax');
      expect(_code('1: a'), 'yaml.key');
      expect(_code('x: {[1]: a}'), 'yaml.key');
      expect(_code('- a'), 'yaml.not-map');
      expect(_code('a: .inf'), 'yaml.value');
    });

    test('rejects deep nesting without crashing', () {
      expect(_code('a: ${'[' * 25}${']' * 25}'), 'yaml.depth');
      expect(_code('a: ${'[' * 30000}'), 'yaml.depth');
      expect(_code('a: ${'[' * 10}${']' * 10}'), isNull);
    });

    test('rejects front matter over 64 KB', () {
      expect(_code('a: "${'x' * maxYamlBytes}"'), 'yaml.size');
    });

    test('reports the line number of a syntax error', () {
      final result = parseYamlSubset('a: 1\nb: "unclosed', firstLine: 2);
      expect(result, isA<YamlRejected>());
      expect((result as YamlRejected).issue.line, greaterThanOrEqualTo(3));
    });

    test('does not treat symbols inside quotes as syntax', () {
      expect(_code('a: "salt & *pepper* !"'), isNull);
    });
  });

  test('1,000 seeded random maps survive writing and reading', () {
    for (var seed = 0; seed < 1000; seed++) {
      final r = Random(seed);
      final data = <String, Object?>{
        for (var i = 0; i < 1 + r.nextInt(6); i++) 'key$i': _value(r, 0),
      };
      final text = writeYaml(data);
      final back = parseYamlSubset(text);
      expect(back, isA<YamlOk>(), reason: 'seed $seed:\n$text');
      expect((back as YamlOk).data, data, reason: 'seed $seed:\n$text');
      expect(writeYaml(back.data), text, reason: 'seed $seed');
    }
  });

  group('front matter', () {
    test('splits data and body and normalizes endings', () {
      final doc = parseFrontMatter(
        '\uFEFF---\r\nname: "A"\r\n---\r\n\r\nBody\r\n',
      );
      expect(doc.data, {'name': 'A'});
      expect(doc.body, 'Body\n');
      expect(doc.bodyLine, 5);
      expect(doc.keyLines['name'], 2);
      expect(doc.issues.map((i) => i.code), ['text.bom', 'text.crlf']);
    });

    test('reports missing and unclosed delimiters', () {
      expect(
        parseFrontMatter('name: x').issues.single.code,
        'frontmatter.missing',
      );
      expect(
        parseFrontMatter('---\nname: x').issues.single.code,
        'frontmatter.unclosed',
      );
    });

    test('a divider in the body is not a delimiter', () {
      final doc = parseFrontMatter('---\na: 1\n---\nx\n\n---\ny\n');
      expect(doc.body, 'x\n\n---\ny\n');
    });
  });
}
