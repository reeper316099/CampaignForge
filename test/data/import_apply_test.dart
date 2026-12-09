import 'dart:io';

import 'package:campaign_forge/data/campaign_repo.dart';
import 'package:campaign_forge/data/import_intake.dart';
import 'package:campaign_forge/domain/campaign/provenance.dart';
import 'package:campaign_forge/domain/format/entity_ref.dart';
import 'package:campaign_forge/domain/importing/import_session.dart';
import 'package:campaign_forge/domain/importing/plan.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

import '../support/temp_campaign.dart';
import '../support/zip_builder.dart';

String _file(String id, {String extra = '', String body = 'Text.'}) =>
    '---\nforge: 1\ntype: "npc"\nid: "$id"\nname: "Name $id"\n'
    'summary: "About $id"\n$extra---\n$body\n';

String _paste(Map<String, String> files) => [
  for (final e in files.entries)
    '=====FORGE FILE: entities/npcs/${e.key}.md=====\n${e.value}'
        '=====END FORGE FILE=====',
].join('\n');

Future<ImportSession> _prepare(CampaignRepo repo, RawImport raw) =>
    prepareImport(repo, raw);

Future<ImportSession> _pasted(CampaignRepo repo, Map<String, String> files) =>
    _prepare(repo, RawImport.paste(repo.pack, _paste(files)));

Map<int, Decision> _all(ImportSession s, Decision d) => {
  for (final (i, item) in s.items.indexed)
    if (item.kind != ItemKind.invalid) i: d,
};

const _ada = EntityRef('npc', 'ada');

void main() {
  test(
    'applying writes new entries, labels them AI draft and records the import',
    () async {
      final repo = await newCampaign();
      final s = await _pasted(repo, {'ada': _file('ada'), 'bob': _file('bob')});
      final out = await repo.applyImport(s, _all(s, Decision.accept));
      final record = out.record;
      expect(record, isNotNull);
      expect(readRaw(repo, 'entities/npcs/ada.md'), contains('Name ada'));
      expect(repo.originOf(_ada), Origin.aiDraft);
      expect(repo.provenanceOf(_ada)?.importId, record?.id);
      final base = '.forge/imports/${record?.id}';
      for (final f in ['record.json', 'input.txt', 'report.txt', 'notes.md']) {
        expect(readRaw(repo, '$base/$f'), isNotNull, reason: f);
      }
      expect(
        readRaw(repo, '$base/input.txt'),
        contains('FORGE FILE: entities/npcs/ada.md'),
      );
      expect(repo.importHistory().single.files, hasLength(2));
      expect(repo.backups.list(), isNotEmpty);
      // Survives a restart.
      final again = await reopen(repo);
      expect(again.originOf(_ada), Origin.aiDraft);
      expect(again.importHistory().single.id, record?.id);
    },
  );

  test('skipped items are not written', () async {
    final repo = await newCampaign();
    final s = await _pasted(repo, {'ada': _file('ada'), 'bob': _file('bob')});
    final out = await repo.applyImport(s, {0: Decision.accept});
    expect(readRaw(repo, 'entities/npcs/bob.md'), isNull);
    expect(out.record?.files, hasLength(1));
    final none = await repo.applyImport(s, const {});
    expect(none.record, isNull);
  });

  test(
    'replace overwrites only after a backup and keeps old text for undo',
    () async {
      final repo = await newCampaign();
      writeRaw(repo, 'entities/npcs/ada.md', _file('ada', body: 'Human text.'));
      final fresh = await reopen(repo);
      final s = await _pasted(fresh, {'ada': _file('ada', body: 'AI text.')});
      expect(s.items.single.kind, ItemKind.update);
      final out = await fresh.applyImport(s, {0: Decision.replace});
      expect(readRaw(fresh, 'entities/npcs/ada.md'), contains('AI text.'));
      final backup = fresh.backups.list().last;
      expect(
        fresh.backups.read(backup, 'entities/npcs/ada.md'),
        contains('Human text.'),
      );
      expect(
        readRaw(
          fresh,
          '.forge/imports/${out.record?.id}/before/entities/npcs/ada.md',
        ),
        contains('Human text.'),
      );
    },
  );

  test('a file edited after review is left alone, not overwritten', () async {
    final repo = await newCampaign();
    writeRaw(repo, 'entities/npcs/ada.md', _file('ada', body: 'Old.'));
    final fresh = await reopen(repo);
    final s = await _pasted(fresh, {'ada': _file('ada', body: 'AI text.')});
    writeRaw(
      fresh,
      'entities/npcs/ada.md',
      _file('ada', body: 'Edited meanwhile.'),
    );
    final out = await fresh.applyImport(s, {0: Decision.replace});
    expect(out.record, isNull);
    expect(out.notes.single, contains('changed after you reviewed it'));
    expect(
      readRaw(fresh, 'entities/npcs/ada.md'),
      contains('Edited meanwhile.'),
    );
  });

  test('a new item whose file appeared meanwhile is left alone', () async {
    final repo = await newCampaign();
    final s = await _pasted(repo, {'ada': _file('ada')});
    writeRaw(repo, 'entities/npcs/ada.md', _file('ada', body: 'Mine.'));
    final out = await repo.applyImport(s, {0: Decision.accept});
    expect(out.record, isNull);
    expect(readRaw(repo, 'entities/npcs/ada.md'), contains('Mine.'));
  });

  test('keep both leaves the original and writes ada-2', () async {
    final repo = await newCampaign();
    writeRaw(repo, 'entities/npcs/ada.md', _file('ada', body: 'Mine.'));
    final fresh = await reopen(repo);
    final s = await _pasted(fresh, {'ada': _file('ada', body: 'Theirs.')});
    await fresh.applyImport(s, {0: Decision.keepBoth});
    expect(readRaw(fresh, 'entities/npcs/ada.md'), contains('Mine.'));
    expect(readRaw(fresh, 'entities/npcs/ada-2.md'), contains('Theirs.'));
    expect(readRaw(fresh, 'entities/npcs/ada-2.md'), contains('id: "ada-2"'));
  });

  test('stubs are created as AI drafts and undone with the import', () async {
    final repo = await newCampaign();
    final s = await _pasted(repo, {
      'ada': _file('ada', body: 'See [[npc/ghost]].'),
    });
    final out = await repo.applyImport(s, {
      0: Decision.accept,
    }, createStubs: true);
    expect(
      readRaw(repo, 'entities/npcs/ghost.md'),
      contains('Stub created for missing link'),
    );
    expect(repo.originOf(const EntityRef('npc', 'ghost')), Origin.aiDraft);
    await repo.undoImport(out.record?.id ?? '');
    expect(readRaw(repo, 'entities/npcs/ghost.md'), isNull);
  });

  group('undo', () {
    test(
      'removes new files and restores replaced ones, with their labels',
      () async {
        final repo = await newCampaign();
        writeRaw(
          repo,
          'entities/npcs/ada.md',
          _file('ada', body: 'Human text.'),
        );
        final fresh = await reopen(repo);
        expect(fresh.originOf(_ada), Origin.human);
        final s = await _pasted(fresh, {
          'ada': _file('ada', body: 'AI text.'),
          'bob': _file('bob'),
        });
        final out = await fresh.applyImport(
          s,
          _all(s, Decision.replace)..[1] = Decision.accept,
        );
        expect(fresh.originOf(_ada), Origin.aiDraft);

        final undo = await fresh.undoImport(out.record?.id ?? '');
        expect(undo.kept, isEmpty);
        expect(readRaw(fresh, 'entities/npcs/bob.md'), isNull);
        expect(readRaw(fresh, 'entities/npcs/ada.md'), contains('Human text.'));
        expect(fresh.originOf(_ada), Origin.human);
        expect(fresh.originOf(const EntityRef('npc', 'bob')), Origin.human);
        expect(fresh.importHistory().single.undoneAt, isNotNull);
        // Undoing twice does nothing.
        expect((await fresh.undoImport(out.record?.id ?? '')).removed, isEmpty);
      },
    );

    test('keeps anything the user edited since', () async {
      final repo = await newCampaign();
      final s = await _pasted(repo, {'ada': _file('ada'), 'bob': _file('bob')});
      final out = await repo.applyImport(s, _all(s, Decision.accept));
      final doc = repo.read(_ada);
      final data = doc?.parsed.data;
      await repo.save(
        _ada,
        {...?data, 'name': 'Edited by me'},
        'New body',
        baseHash: doc?.hash ?? '',
      );
      expect(repo.originOf(_ada), Origin.aiEdited);

      final undo = await repo.undoImport(out.record?.id ?? '');
      expect(undo.kept.single, contains('npc/ada'));
      expect(readRaw(repo, 'entities/npcs/ada.md'), contains('Edited by me'));
      expect(readRaw(repo, 'entities/npcs/bob.md'), isNull);
    });

    test('still works after the 20 newest backups have moved on', () async {
      final repo = await newCampaign();
      final s = await _pasted(repo, {'ada': _file('ada')});
      final out = await repo.applyImport(s, {0: Decision.accept});
      for (var i = 0; i < 25; i++) {
        await repo.setVisibility([_ada], playersCanSee: i.isEven);
      }
      expect(repo.backups.list().length, lessThanOrEqualTo(20));
      // The file was edited by those changes, so it is kept; the record is not.
      final undo = await repo.undoImport(out.record?.id ?? '');
      expect(undo.kept, isNotEmpty);
    });
  });

  group('crashes', () {
    test(
      'a failure part-way writes nothing, labels nothing, keeps no images',
      () async {
        final repo = await newCampaign();
        final fresh = await reopen(
          repo,
          fault: (path) async {
            if (path.endsWith('bob.md')) {
              throw const FileSystemException('disk full');
            }
          },
        );
        final s = await _pasted(fresh, {
          'ada': _file('ada'),
          'bob': _file('bob'),
        });
        await expectLater(
          fresh.applyImport(s, _all(s, Decision.accept)),
          throwsA(isA<FileSystemException>()),
        );
        expect(readRaw(fresh, 'entities/npcs/ada.md'), isNull);
        expect(readRaw(fresh, 'entities/npcs/bob.md'), isNull);
        expect(fresh.originOf(_ada), Origin.human);
        expect(fresh.importHistory(), isEmpty);
        expect(
          File(p.join(fresh.files.root, '.forge/pending.json')).existsSync(),
          isFalse,
        );
      },
    );
  });

  group('pictures', () {
    List<int> png([int size = 4]) =>
        img.encodePng(img.Image(width: size, height: size));
    final zipFile = _file(
      'ada',
      extra: 'images:\n  - {file: "assets/npcs/ada.png", role: "portrait"}\n',
    );

    Future<ImportSession> fromZip(
      CampaignRepo repo,
      List<ZipItem> items,
    ) async {
      final path = p.join(tempFolder().path, 'import.zip');
      File(path).writeAsBytesSync(buildZip(items));
      final raw = await readZipInBackground(path);
      return _prepare(repo, raw!);
    }

    test('a zip is read, its picture checked and kept only if used', () async {
      final repo = await newCampaign();
      final s = await fromZip(repo, [
        ZipItem.text('entities/npcs/ada.md', zipFile),
        ZipItem('assets/npcs/ada.png', png()),
        ZipItem('assets/npcs/unused.png', png(8)),
        ZipItem('assets/npcs/fake.png', [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]),
        ZipItem.text('assets/npcs/logo.png', '<svg onload="x()"/>'),
      ]);
      expect(
        s.images.keys,
        unorderedEquals(['assets/npcs/ada.png', 'assets/npcs/unused.png']),
      );
      expect(s.issues.where((i) => i.code == 'import.image'), hasLength(2));
      final out = await repo.applyImport(s, {0: Decision.accept});
      expect(
        File(p.join(repo.files.root, 'assets/npcs/ada.png')).existsSync(),
        isTrue,
      );
      expect(
        File(p.join(repo.files.root, 'assets/npcs/unused.png')).existsSync(),
        isFalse,
      );
      expect(out.notes.single, contains('left out'));

      await repo.undoImport(out.record?.id ?? '');
      expect(
        File(p.join(repo.files.root, 'assets/npcs/ada.png')).existsSync(),
        isFalse,
      );
      expect(readRaw(repo, 'entities/npcs/ada.md'), isNull);
    });

    test(
      'a picture that already exists differently is never overwritten',
      () async {
        final repo = await newCampaign();
        File(p.join(repo.files.root, 'assets/npcs/ada.png'))
          ..parent.createSync(recursive: true)
          ..writeAsBytesSync(png(3));
        final s = await fromZip(repo, [
          ZipItem.text('entities/npcs/ada.md', zipFile),
          ZipItem('assets/npcs/ada.png', png(6)),
        ]);
        await repo.applyImport(s, {0: Decision.accept});
        expect(
          File(p.join(repo.files.root, 'assets/npcs/ada.png')).lengthSync(),
          png(3).length,
        );
        expect(
          readRaw(repo, 'entities/npcs/ada.md'),
          contains('assets/npcs/ada-2.png'),
        );
        expect(
          File(p.join(repo.files.root, 'assets/npcs/ada-2.png')).existsSync(),
          isTrue,
        );
      },
    );

    test(
      'an entry pointing at a picture that is not there only warns',
      () async {
        final repo = await newCampaign();
        final s = await fromZip(repo, [
          ZipItem.text('entities/npcs/ada.md', zipFile),
        ]);
        expect(
          s.items.single.issues.any((i) => i.code == 'import.missing-image'),
          isTrue,
        );
        expect(s.items.single.kind, ItemKind.fresh);
      },
    );
  });

  group('folders', () {
    test(
      'a folder import skips links and the app folder, reports both',
      () async {
        final repo = await newCampaign();
        final src = tempFolder();
        File(p.join(src.path, 'entities/npcs/ada.md'))
          ..parent.createSync(recursive: true)
          ..writeAsStringSync(_file('ada'));
        File(p.join(src.path, 'campaign.yaml')).writeAsStringSync('x');
        File(p.join(src.path, '.forge/provenance.json'))
          ..parent.createSync(recursive: true)
          ..writeAsStringSync('{}');
        final secret = File(p.join(tempFolder().path, 'secret.md'))
          ..writeAsStringSync(_file('stolen'));
        Link(p.join(src.path, 'entities/npcs/stolen.md'))
            .createSync(secret.path);

        final raw = await readFolderInBackground(src.path);
        expect(raw?.files.map((f) => f.path), ['entities/npcs/ada.md']);
        expect(raw?.issues.any((i) => i.code == 'folder.symlink'), isTrue);
        final s = await _prepare(repo, raw!);
        expect(s.items.single.kind, ItemKind.fresh);
      },
      skip: Platform.isWindows ? 'creating links needs extra rights' : null,
    );

    test('a folder of loose .md files is filed by their headers', () async {
      final repo = await newCampaign();
      final src = tempFolder();
      File(p.join(src.path, 'notes/people/ada-notes.md'))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(_file('ada'));
      File(p.join(src.path, 'bob.md')).writeAsStringSync(_file('bob'));
      File(p.join(src.path, 'README.md')).writeAsStringSync('Just words.');
      File(p.join(src.path, 'again/bob.md')).createSync(recursive: true);
      File(p.join(src.path, 'again/bob.md')).writeAsStringSync(_file('bob'));
      final raw = await readFolderInBackground(src.path, pack: repo.pack);
      expect(
        raw?.files.map((f) => f.path),
        unorderedEquals(['entities/npcs/ada.md', 'entities/npcs/bob.md']),
      );
      expect(
        raw?.issues.map((i) => i.code),
        containsAll(['import.loose', 'import.loose-duplicate']),
      );
      final s = await _prepare(repo, raw!);
      expect(s.items.map((i) => i.kind), everyElement(ItemKind.fresh));
    });

    test('a zip of loose .md files is filed the same way', () async {
      final repo = await newCampaign();
      final path = p.join(tempFolder().path, 'notes.zip');
      File(path).writeAsBytesSync(
        buildZip([ZipItem.text('export/ada.md', _file('ada'))]),
      );
      final raw = await readZipInBackground(path, pack: repo.pack);
      expect(raw?.files.map((f) => f.path), ['entities/npcs/ada.md']);
    });

    test('a non-UTF-8 file is an invalid item, not a crash', () async {
      final repo = await newCampaign();
      final src = tempFolder();
      File(p.join(src.path, 'entities/npcs/ada.md'))
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync([0xff, 0xfe, 0x41]);
      final s = await _prepare(repo, (await readFolderInBackground(src.path))!);
      expect(s.items.single.kind, ItemKind.invalid);
    });
  });

  test('200 files import in a few seconds', () async {
    final repo = await newCampaign();
    final text = _paste({
      for (var i = 0; i < 200; i++)
        'npc-$i': _file('npc-$i', body: 'Body $i. ' * 40),
    });
    final watch = Stopwatch()..start();
    final s = await _prepare(repo, RawImport.paste(repo.pack, text));
    final out = await repo.applyImport(s, _all(s, Decision.accept));
    watch.stop();
    // ignore: avoid_print
    print('import 200 files: ${watch.elapsedMilliseconds} ms');
    expect(out.record?.files, hasLength(200));
    // 3 s is the target on a normal machine (0.8 s on the dev Mac). The shared
    // Windows CI runner took 3.2 s once and 8.6 s another time (disk speed
    // varies a lot), so this limit only catches real regressions.
    expect(watch.elapsedMilliseconds, lessThan(20000));
  });
}
