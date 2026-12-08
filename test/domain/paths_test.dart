import 'package:campaign_forge/domain/format/paths.dart';
import 'package:campaign_forge/domain/format/slug.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// Paths an attacker might put in a pasted header or a zip entry.
const List<String> _hostile = [
  '',
  '/',
  '/etc/passwd',
  '//server/share/x.md',
  r'\\server\share\x.md',
  r'C:\Windows\system32',
  'C:/Windows/x.md',
  'c:x.md',
  r'entities\npcs\a.md',
  r'..\..\x.md',
  '..',
  '../x.md',
  'entities/../../x.md',
  'entities/npcs/../a.md',
  './x.md',
  'entities/./a.md',
  'entities//a.md',
  'entities/npcs/',
  'entities/npcs/a.md/',
  'entities/npcs/a\u0000.md',
  'entities/npcs/a\n.md',
  'entities/npcs/a\t.md',
  'entities/npcs/a\u007f.md',
  'entities/npcs/a\u0085.md',
  'CON',
  'con.md',
  'entities/npcs/PRN.md',
  'entities/npcs/aux.tar.gz',
  'NUL',
  'entities/nul/a.md',
  'COM1',
  'com9.md',
  'LPT1.md',
  'lpt9',
  'COM¹.md',
  'con .md',
  'entities/npcs/a.',
  'entities/npcs/a ',
  'entities./a.md',
  'entities /a.md',
  'entities/npcs/a.md:stream',
  'entities/npcs/a<b.md',
  'entities/npcs/a>b.md',
  'entities/npcs/a"b.md',
  'entities/npcs/a|b.md',
  'entities/npcs/a?.md',
  'entities/npcs/a*.md',
  '...',
];

void main() {
  test('all ${_hostile.length} hostile paths are rejected', () {
    expect(_hostile.length, greaterThanOrEqualTo(40));
    for (final path in _hostile) {
      expect(checkRelativePath(path), isA<UnsafePath>(), reason: path);
      expect(resolveInside('/campaign', path), isNull, reason: path);
    }
  });

  test('a name over 100 characters is rejected', () {
    expect(checkRelativePath('a' * 101), isA<UnsafePath>());
    expect(checkRelativePath('a' * 100), isA<SafePath>());
  });

  test('ordinary paths pass and resolve inside the root', () {
    for (final path in [
      'entities/npcs/marta.md',
      'assets/maps/Old Docks (v2).png',
      'assets/cover.jpg',
      '.forge/provenance.json',
      'console.md',
    ]) {
      expect(checkRelativePath(path), isA<SafePath>(), reason: path);
    }
    expect(resolveInside('/c', 'a/b.md', context: p.posix), '/c/a/b.md');
    expect(
      resolveInside(r'C:\c', 'a/b.md', context: p.windows),
      r'C:\c\a\b.md',
    );
  });

  test('duplicates are found ignoring case', () {
    expect(caseInsensitiveDuplicates(['a/B.md', 'a/b.md', 'c']), ['a/b.md']);
  });

  test('slugs follow the id rules', () {
    for (final good in ['a', 'marta-ironvale', 'x2-3']) {
      expect(isValidSlug(good), isTrue, reason: good);
    }
    for (final bad in [
      '', 'A', 'a--b', '-a', 'a-', 'a_b', 'a b', 'é', 'con', 'a' * 65, //
    ]) {
      expect(isValidSlug(bad), isFalse, reason: bad);
    }
    expect(slugify("The Smith's Daughter!"), 'the-smiths-daughter');
    expect(slugify('龍'), 'untitled');
    expect(slugify('CON'), 'con-entry');
    expect(slugify('x' * 90).length, 64);
    expect(uniqueSlug('a', {'a', 'a-2'}.contains), 'a-3');
    expect(uniqueSlug('x' * 64, {'x' * 64}.contains), '${'x' * 62}-2');
  });
}
