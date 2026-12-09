import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:campaign_forge/data/import_intake.dart';
import 'package:campaign_forge/domain/format/issue.dart';
import 'package:campaign_forge/domain/importing/zip_safe.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/zip_builder.dart';

const _npc = '---\nforge: 1\ntype: "npc"\nid: "a"\nname: "A"\n---\n';

({List<UnpackedFile> files, List<Issue> issues}) _unpack(
  List<ZipItem> items, [
  IntakeLimits limits = const IntakeLimits(),
]) => unpackZip(buildZip(items), inflate: inflateRaw, limits: limits);

void _refused(List<ZipItem> items, Pattern why, [IntakeLimits? limits]) =>
    expect(
      () => _unpack(items, limits ?? const IntakeLimits()),
      throwsA(
        isA<ZipRefused>().having((e) => e.reason, 'reason', contains(why)),
      ),
    );

void main() {
  group('a normal zip', () {
    test('unpacks entities and images, both stored and deflated', () {
      final r = _unpack([
        ZipItem.text('entities/npcs/a.md', _npc),
        ZipItem('assets/npcs/a.png', [1, 2, 3], deflate: false),
      ]);
      expect(r.files.map((f) => f.path), [
        'entities/npcs/a.md',
        'assets/npcs/a.png',
      ]);
      expect(utf8.decode(r.files.first.bytes), _npc);
      expect(r.files.last.role, IntakeRole.image);
    });

    test('one wrapping folder is removed and reported', () {
      final r = _unpack([ZipItem.text('my-campaign/entities/npcs/a.md', _npc)]);
      expect(r.files.single.path, 'entities/npcs/a.md');
      expect(r.issues.any((i) => i.code == 'zip.folder'), isTrue);
    });

    test('campaign.yaml, .forge and other files are ignored and reported', () {
      final r = _unpack([
        ZipItem.text('campaign.yaml', 'title: x'),
        ZipItem.text('.forge/provenance.json', '{}'),
        ZipItem.text('notes.txt', 'x'),
        ZipItem.text('__MACOSX/._a', 'x'),
        ZipItem.text('entities/npcs/a.md', _npc),
      ]);
      expect(r.files.map((f) => f.path), ['entities/npcs/a.md']);
      expect(r.issues.where((i) => i.code == 'zip.ignored'), hasLength(3));
    });
  });

  group('hostile zips', () {
    test('zip-slip paths are rejected one by one', () {
      final r = _unpack([
        ZipItem.text('../evil.md', 'x'),
        ZipItem.text('entities/../../evil.md', 'x'),
        ZipItem.text('/etc/passwd', 'x'),
        ZipItem.text(r'entities\npcs\a.md', 'x'),
        ZipItem.text('C:/x.md', 'x'),
        ZipItem.text('entities/npcs/con.md', 'x'),
        ZipItem.text('entities/npcs/a.md', _npc),
      ]);
      expect(r.files.map((f) => f.path), ['entities/npcs/a.md']);
      expect(r.issues.where((i) => i.code == 'zip.path'), hasLength(6));
    });

    test('symbolic link entries are skipped and reported', () {
      final r = _unpack([
        ZipItem.text('entities/npcs/link.md', '/etc/passwd', symlink: true),
        ZipItem.text('entities/npcs/a.md', _npc),
      ]);
      expect(r.files.map((f) => f.path), ['entities/npcs/a.md']);
      expect(r.issues.single.code, 'zip.symlink');
    });

    test('case-insensitive duplicates are skipped', () {
      final r = _unpack([
        ZipItem.text('entities/npcs/a.md', _npc),
        ZipItem.text('entities/npcs/A.md', _npc),
      ]);
      expect(r.files, hasLength(1));
      expect(r.issues.single.code, 'zip.duplicate');
    });

    test('too many entries', () {
      _refused(
        [
          for (var i = 0; i < 6; i++)
            ZipItem.text('entities/npcs/n$i.md', _npc),
        ],
        'more than 5',
        const IntakeLimits(entries: 5),
      );
    });

    test('too much once unpacked', () {
      _refused(
        [
          ZipItem('assets/a.png', Uint8List(600), deflate: false),
          ZipItem('assets/b.png', Uint8List(600), deflate: false),
        ],
        'larger than',
        const IntakeLimits(totalBytes: 1000),
      );
    });

    test('a file over its size cap is skipped, not unpacked', () {
      final r = _unpack([
        ZipItem('entities/npcs/big.md', Uint8List(2000)),
      ], const IntakeLimits(textBytes: 1000));
      expect(r.files, isEmpty);
      expect(r.issues.single.code, 'zip.large');
    });

    test('a compression bomb is refused by its ratio', () {
      _refused(
        [ZipItem('entities/npcs/bomb.md', Uint8List(900 * 1024))],
        '100:1',
        const IntakeLimits(textBytes: 2 * 1024 * 1024),
      );
    });

    test(
      'a header that lies about its size is refused before it can fill memory',
      () {
        final lie = ZipItem(
          'entities/npcs/a.md',
          Uint8List(500 * 1024),
          declaredSize: 100,
        );
        _refused([lie], 'does not match');
      },
    );

    test('inflating stops at the cap instead of finishing', () {
      final packed = Uint8List.fromList(
        ZLibCodec(raw: true).encode(Uint8List(50 * 1024 * 1024)),
      );
      final watch = Stopwatch()..start();
      expect(inflateRaw(packed, 1000), isNull);
      expect(watch.elapsedMilliseconds, lessThan(2000));
    });

    test('password protected entries are refused', () {
      _refused([
        ZipItem.text('entities/npcs/a.md', _npc, encrypted: true),
      ], 'password');
    });

    test('damaged and non-zip input is refused, never crashes', () {
      expect(
        () => readZipDirectory(Uint8List.fromList([1, 2, 3])),
        throwsA(isA<ZipRefused>()),
      );
      final zip = buildZip([ZipItem.text('entities/npcs/a.md', _npc)]);
      for (final cut in [10, 40, zip.length - 30]) {
        expect(
          () => unpackZip(
            Uint8List.sublistView(zip, 0, cut),
            inflate: inflateRaw,
          ),
          throwsA(isA<ZipRefused>()),
          reason: 'cut at $cut',
        );
      }
      // A changed content byte no longer matches the stored checksum.
      final stored = buildZip([
        ZipItem('entities/npcs/a.md', utf8.encode(_npc), deflate: false),
      ]);
      final flipped = Uint8List.fromList(stored)
        ..[30 + 'entities/npcs/a.md'.length + 3] ^= 0xff;
      expect(
        () => unpackZip(flipped, inflate: inflateRaw),
        throwsA(isA<ZipRefused>()),
      );
    });

    test('a file name that is not UTF-8 is refused', () {
      final zip = buildZip([ZipItem.text('entities/npcs/aaaa.md', _npc)]);
      final at = zip.indexOf(0x61); // an "a" in the first name
      final bad = Uint8List.fromList(zip);
      // The central directory copy is what is read.
      final dir = zip.lastIndexOf(0x61);
      bad[dir] = 0xff;
      expect(at, greaterThan(0));
      expect(() => readZipDirectory(bad), throwsA(isA<ZipRefused>()));
    });

    test('random garbage never throws anything but a refusal', () {
      var seed = 7;
      int next() => seed = (seed * 1103515245 + 12345) & 0x7fffffff;
      final base = buildZip([ZipItem.text('entities/npcs/a.md', _npc)]);
      for (var n = 0; n < 300; n++) {
        final bytes = Uint8List.fromList(base);
        for (var k = 0; k < 4; k++) {
          bytes[next() % bytes.length] = next() & 0xff;
        }
        try {
          unpackZip(bytes, inflate: inflateRaw);
        } on ZipRefused {
          // expected
        }
      }
    });
  });
}
