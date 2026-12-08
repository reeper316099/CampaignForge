import 'package:campaign_forge/domain/format/forge_paste_parser.dart';
import 'package:flutter_test/flutter_test.dart';

const Set<String> _folders = {'npcs', 'factions'};

/// Wraps content in the delimiter lines.
String _block(String path, [String content = '---\nid: "a"\n---\nHi']) =>
    '=====FORGE FILE: $path=====\n$content\n=====END FORGE FILE=====';

PasteResult _parse(String text) => parseForgePaste(text, typeFolders: _folders);

/// Every issue code from the paste and its files.
List<String> _codes(PasteResult r) => [
  for (final i in r.issues) i.code,
  for (final f in r.files)
    for (final i in f.issues) i.code,
];

void main() {
  test('reads several files and keeps outside text as notes', () {
    final result = _parse(
      'Here you go!\n${_block('entities/npcs/a.md')}\n\n'
      '${_block('entities/factions/b.md')}\nAI NOTES\n- assumed a port',
    );
    expect(result.files.map((f) => f.path), [
      'entities/npcs/a.md',
      'entities/factions/b.md',
    ]);
    expect(result.files.first.content, '---\nid: "a"\n---\nHi\n');
    expect(result.files.first.headerLine, 2);
    expect(result.notes, 'Here you go!\n\nAI NOTES\n- assumed a port');
    expect(_codes(result), isEmpty);
  });

  test('unwraps a fence around the whole reply', () {
    final result = _parse(
      '```markdown\n${_block('entities/npcs/a.md')}\n```\n',
    );
    expect(result.files, hasLength(1));
    expect(_codes(result), ['paste.fenced-reply']);
    expect(result.notes, isEmpty);
    expect(result.files.single.headerLine, 2);
  });

  test('unwraps a fence around one file, keeping inner code blocks', () {
    final result = _parse(
      _block(
        'entities/npcs/a.md',
        '````md\n---\nid: "a"\n---\n```\ncode\n```\n````',
      ),
    );
    expect(result.files.single.content, '---\nid: "a"\n---\n```\ncode\n```\n');
    expect(_codes(result), ['paste.fenced-file']);
  });

  test('separately fenced blocks are all found', () {
    final result = _parse(
      '```\n${_block('entities/npcs/a.md')}\n```\n'
      '```\n${_block('entities/npcs/b.md')}\n```',
    );
    expect(result.files, hasLength(2));
  });

  test('smart quotes are straightened only on delimiter lines', () {
    final result = _parse(_block('entities/npcs/a.md', 'He said “hi”.'));
    expect(result.files.single.content, 'He said “hi”.\n');
  });

  test('CRLF input is accepted and reported', () {
    final result = _parse(
      _block('entities/npcs/a.md').replaceAll('\n', '\r\n'),
    );
    expect(result.files, hasLength(1));
    expect(_codes(result), ['text.crlf']);
  });

  test('an unterminated block is an error and later files still parse', () {
    final result = _parse(
      '=====FORGE FILE: entities/npcs/a.md=====\nlost\n'
      '${_block('entities/npcs/b.md')}',
    );
    expect(result.files.single.path, 'entities/npcs/b.md');
    expect(_codes(result), ['paste.unterminated']);
    expect(_codes(_parse('=====FORGE FILE: entities/npcs/a.md=====\nx')), [
      'paste.unterminated',
    ]);
  });

  test('duplicate paths are errors even with different case', () {
    final result = _parse(
      '${_block('entities/npcs/a.md')}\n${_block('entities/NPCS/a.md')}',
    );
    expect(_codes(result), contains('paste.duplicate'));
  });

  test('only entity files of known types are allowed', () {
    for (final path in [
      'campaign.yaml',
      '.forge/provenance.json',
      'assets/maps/a.png',
      'entities/spells/a.md',
      'entities/npcs/sub/a.md',
      'entities/npcs/A b.md',
      'entities/npcs/a.txt',
      '../entities/npcs/a.md',
      '/entities/npcs/a.md',
    ]) {
      expect(_codes(_parse(_block(path))), ['paste.path'], reason: path);
    }
  });

  test('more than 200 files is refused', () {
    String many(int n) =>
        [for (var i = 0; i < n; i++) _block('entities/npcs/n$i.md', 'x')]
            .join('\n');
    expect(_parse(many(200)).files, hasLength(200));
    final over = _parse(many(201));
    expect(over.files, isEmpty);
    expect(_codes(over), contains('paste.too-many'));
  });

  test('more than 2 MB is refused, counting bytes not characters', () {
    expect(_codes(_parse('x' * (maxPasteBytes + 1))), ['paste.size']);
    expect(_codes(_parse('龍' * (maxPasteBytes ~/ 2))), ['paste.size']);
  });

  test('a stray END line is a warning', () {
    expect(_codes(_parse('=====END FORGE FILE=====')), ['paste.stray-end']);
  });
}
