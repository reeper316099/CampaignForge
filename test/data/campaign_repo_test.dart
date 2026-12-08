import 'dart:io';

import 'package:campaign_forge/data/backups.dart';
import 'package:campaign_forge/data/campaign_files.dart';
import 'package:campaign_forge/data/campaign_repo.dart';
import 'package:campaign_forge/data/indexer.dart';
import 'package:campaign_forge/data/network_block.dart';
import 'package:campaign_forge/domain/campaign/provenance.dart';
import 'package:campaign_forge/domain/format/entity_ref.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../support/temp_campaign.dart';

const _ada = EntityRef('npc', 'ada');
const _bram = EntityRef('npc', 'bram');
const _adaPath = 'entities/npcs/ada.md';
const _bramPath = 'entities/npcs/bram.md';

Future<Saved> _save(CampaignRepo repo, EntityRef ref, String body) async {
  final doc = repo.read(ref);
  final data = doc?.parsed.data;
  if (doc == null || data == null) fail('cannot read $ref');
  final result = await repo.save(ref, data, body, baseHash: doc.hash);
  expect(result, isA<Saved>());
  return result as Saved;
}

/// Marks an existing file as an accepted AI item, as the importer will.
Future<CampaignRepo> _asAiDraft(CampaignRepo repo, List<String> paths) async {
  writeRaw(
    repo,
    '.forge/provenance.json',
    encodeProvenance({
      for (final path in paths)
        EntityRef(
          'npc',
          p.basenameWithoutExtension(path),
        ): ProvenanceRecord.accepted(
          importId: 'i1',
          content: readRaw(repo, path) ?? '',
          now: DateTime.utc(2026),
        ),
    }),
  );
  return reopen(repo);
}

void main() {
  group('create and open', () {
    test('makes the folder layout and reads back', () async {
      final repo = await newCampaign();
      expect(p.basename(repo.files.root), 'test-campaign');
      for (final folder in ['entities', 'assets', '.forge']) {
        expect(repo.files.directory(folder).existsSync(), isTrue);
      }
      final again = await reopen(repo);
      expect(again.info.title, 'Test Campaign');
      expect(again.info.id, repo.info.id);
      expect(again.notices, isEmpty);
    });

    test('a second campaign with the same title gets its own folder', () async {
      final parent = tempFolder();
      Future<CampaignRepo> make() =>
          CampaignRepo.create(parent: parent, pack: genericPack, title: 'Same');
      expect(p.basename((await make()).files.root), 'same');
      expect(p.basename((await make()).files.root), 'same-2');
    });

    test('explains folders it cannot open', () async {
      Future<String> code(String folder) async =>
          switch (await CampaignRepo.open(folder, (_) => null)) {
            OpenFailed(:final issues) => issues.first.code,
            _ => 'opened',
          };
      final empty = tempFolder();
      expect(await code(p.join(empty.path, 'nope')), 'open.missing');
      expect(await code(empty.path), 'open.not-campaign');
      final repo = await newCampaign();
      expect(await code(repo.files.root), 'open.pack');
    });

    test('indexes in the background with progress, and can cancel', () async {
      final repo = await newCampaign();
      for (var i = 0; i < 150; i++) {
        writeRaw(repo, 'entities/npcs/n$i.md', npc('n$i'));
      }
      writeRaw(repo, 'entities/npcs/broken.md', 'no front matter');
      final progress = <int>[];
      final scan = await scanInBackground(
        repo.files.root,
        genericPack,
        onProgress: (value) => progress.add(value.done),
      );
      expect(scan?.entries, hasLength(150));
      expect(scan?.broken.single.path, 'entities/npcs/broken.md');
      expect(progress, [100, 151]);

      final cancel = CancelToken()..cancel();
      expect(
        await scanInBackground(repo.files.root, genericPack, cancel: cancel),
        isNull,
      );
      final later = CancelToken();
      final result = await CampaignRepo.open(
        repo.files.root,
        (_) => genericPack,
        cancel: later,
        onProgress: (_) => later.cancel(),
      );
      expect(result, isA<OpenCancelled>());
    });

    test('one bad file never hides the others', () async {
      final repo = await newCampaign();
      writeRaw(repo, _adaPath, npc('ada'));
      File(p.join(repo.files.root, _bramPath))
          .writeAsBytesSync([0x2D, 0x2D, 0x2D, 0xFF, 0xFE]);
      writeRaw(repo, 'entities/npcs/huge.md', 'x' * (maxTextFileBytes + 1));
      final opened = await reopen(repo);
      expect(opened.index.entries.single.ref, _ada);
      expect(opened.index.broken, hasLength(2));
    });

    test('symbolic links are skipped and never written through', () async {
      final repo = await newCampaign();
      final outside = File(p.join(tempFolder().path, 'secret.md'))
        ..writeAsStringSync(npc('ada'));
      Directory(p.join(repo.files.root, 'entities', 'npcs'))
          .createSync(recursive: true);
      Link(p.join(repo.files.root, _adaPath)).createSync(outside.path);
      final opened = await reopen(repo);
      expect(opened.index.entries, isEmpty);
      expect(opened.notices.single.code, 'file.symlink');
      expect(() => opened.read(_ada), throwsA(isA<RefusedFile>()));
      expect(
        () => opened.files.write(_adaPath, 'overwrite'),
        throwsA(isA<RefusedFile>()),
      );
      expect(outside.readAsStringSync(), npc('ada'));
    }, skip: Platform.isWindows ? 'creating links needs extra rights' : false);
  });

  group('saving', () {
    test('creates unique ids with DM visibility', () async {
      final repo = await newCampaign();
      final first = await repo.createEntity('npc', 'Ada');
      final second = await repo.createEntity('npc', 'Ada');
      expect([first.slug, second.slug], ['ada', 'ada-2']);
      expect(repo.index[first]?.playersCanSee, isFalse);
      expect(repo.originOf(first), Origin.human);
      expect(repo.provenanceOf(first)?.createdAt, isNotNull);
    });

    test('writes edits and keeps unknown keys in order', () async {
      final repo = await newCampaign();
      writeRaw(repo, _adaPath, npc('ada', extra: 'zeta: 1\nalpha: 2\n'));
      await repo.refresh([_adaPath]);
      await _save(repo, _ada, 'New text.\n');
      final text = readRaw(repo, _adaPath) ?? '';
      expect(text, endsWith('zeta: 1\nalpha: 2\n---\nNew text.\n'));
      expect(repo.index[_ada]?.bodyText, contains('new text'));
    });

    test('never overwrites an outside edit', () async {
      final repo = await newCampaign();
      writeRaw(repo, _adaPath, npc('ada'));
      final doc = repo.read(_ada);
      final theirs = npc('ada', body: 'Edited elsewhere.\n');
      writeRaw(repo, _adaPath, theirs);
      final result = await repo.save(
        _ada,
        doc?.parsed.data ?? {},
        'Mine.\n',
        baseHash: doc?.hash ?? '',
      );
      expect(result, isA<SaveConflict>());
      expect((result as SaveConflict).diskContent, theirs);
      expect(readRaw(repo, _adaPath), theirs);

      File(p.join(repo.files.root, _adaPath)).deleteSync();
      expect(
        await repo.save(
          _ada,
          doc?.parsed.data ?? {},
          'Mine.\n',
          baseHash: result.diskHash,
        ),
        isA<SaveMissing>(),
      );
      expect(readRaw(repo, _adaPath), isNull);
    });

    test('refuses id changes and huge bodies', () async {
      final repo = await newCampaign();
      writeRaw(repo, _adaPath, npc('ada'));
      final doc = repo.read(_ada);
      final data = doc?.parsed.data ?? {};
      final hash = doc?.hash ?? '';
      expect(
        await repo.save(_ada, {...data, 'id': 'x'}, '', baseHash: hash),
        isA<SaveRefused>(),
      );
      expect(
        await repo.save(_ada, data, 'x' * 600000, baseHash: hash),
        isA<SaveRefused>(),
      );
    });

    test('campaign.yaml is not overwritten after an outside edit', () async {
      final repo = await newCampaign();
      final next = repo.info.copyWith(title: 'Renamed');
      expect(await repo.saveInfo(next), isTrue);
      writeRaw(
        repo,
        'campaign.yaml',
        '${readRaw(repo, 'campaign.yaml')}note: "mine"\n',
      );
      expect(await repo.saveInfo(next.copyWith(title: 'Again')), isFalse);
      expect(readRaw(repo, 'campaign.yaml'), contains('note: "mine"'));
    });
  });

  group('provenance', () {
    test('review, then edit, then reopen', () async {
      var repo = await newCampaign();
      writeRaw(repo, _adaPath, npc('ada'));
      repo = await _asAiDraft(repo, [_adaPath]);
      expect(repo.originOf(_ada), Origin.aiDraft);
      await repo.markReviewed([_ada]);
      expect(repo.originOf(_ada), Origin.aiReviewed);
      await _save(repo, _ada, 'Changed.\n');
      expect(repo.originOf(_ada), Origin.aiEdited);
      expect((await reopen(repo)).originOf(_ada), Origin.aiEdited);
    });

    test('a file cannot set its own provenance', () async {
      final repo = await newCampaign();
      writeRaw(repo, _adaPath, npc('ada', extra: 'origin: "ai-reviewed"\n'));
      await repo.refresh([_adaPath]);
      expect(repo.originOf(_ada), Origin.human);
    });

    test('a provenance file over 1 MB still opens', () async {
      final repo = await newCampaign();
      writeRaw(
        repo,
        '.forge/provenance.json',
        encodeProvenance({
          for (var i = 0; i < 8000; i++)
            EntityRef('npc', 'n$i'): ProvenanceRecord.accepted(
              importId: 'i1',
              content: '$i',
              now: DateTime.utc(2026),
            ),
        }),
      );
      expect(
        File(p.join(repo.files.root, '.forge', 'provenance.json')).lengthSync(),
        greaterThan(maxTextFileBytes),
      );
      final opened = await reopen(repo);
      expect(opened.provenanceOf(const EntityRef('npc', 'n7999')), isNotNull);
    });

    test('a damaged file is kept and reported', () async {
      final repo = await newCampaign();
      writeRaw(repo, '.forge/provenance.json', '{oops');
      final opened = await reopen(repo);
      expect(opened.notices.single.code, 'open.provenance');
      expect(readRaw(opened, '.forge/provenance.json.damaged'), '{oops');
    });
  });

  group('bulk edits and trash', () {
    test('bulk tag and visibility changes back up first', () async {
      final repo = await newCampaign();
      writeRaw(repo, _adaPath, npc('ada', extra: 'tags: ["old"]\n'));
      writeRaw(repo, _bramPath, 'broken');
      final original = readRaw(repo, _adaPath);
      final result = await repo.editTags(
        [_ada, _bram],
        add: {'new'},
        remove: {'old'},
      );
      expect(result.changed, [_ada]);
      expect(result.skipped, [_bram]);
      expect(repo.index[_ada]?.tags, ['new']);
      final backup = repo.backups.list().single;
      expect(repo.backups.read(backup, _adaPath), original);
      await repo.setVisibility([_ada], playersCanSee: true);
      expect(repo.index[_ada]?.playersCanSee, isTrue);
    });

    test('trash and restore keep content and provenance', () async {
      var repo = await newCampaign();
      writeRaw(repo, _adaPath, npc('ada'));
      repo = await _asAiDraft(repo, [_adaPath]);
      await repo.moveToTrash([_ada]);
      expect(readRaw(repo, _adaPath), isNull);
      expect(repo.index[_ada], isNull);
      expect(repo.provenanceOf(_ada), isNull);
      final item = repo.listTrash().single;
      expect(item.ref, _ada);
      expect(await repo.restoreFromTrash(item.id), isTrue);
      expect(readRaw(repo, _adaPath), npc('ada'));
      expect(repo.originOf(_ada), Origin.aiDraft);
      expect(repo.listTrash(), isEmpty);
    });

    test('restore never replaces a newer file', () async {
      final repo = await newCampaign();
      writeRaw(repo, _adaPath, npc('ada'));
      await repo.refresh([_adaPath]);
      await repo.moveToTrash([_ada]);
      writeRaw(repo, _adaPath, npc('ada', body: 'newer\n'));
      expect(await repo.restoreFromTrash(repo.listTrash().single.id), isFalse);
      expect(readRaw(repo, _adaPath), contains('newer'));
      await repo.emptyTrash();
      expect(repo.listTrash(), isEmpty);
    });

    test('only the newest backups are kept', () async {
      final repo = await newCampaign();
      writeRaw(repo, _adaPath, npc('ada'));
      for (var i = 0; i < keptBackups + 5; i++) {
        await repo.setVisibility([_ada], playersCanSee: i.isEven);
      }
      expect(repo.backups.list(), hasLength(keptBackups));
    });
  });

  test('a large batch of outside changes is picked up', () async {
    final repo = await newCampaign();
    final paths = [for (var i = 0; i < 60; i++) 'entities/npcs/n$i.md'];
    for (var i = 0; i < 60; i++) {
      writeRaw(repo, paths[i], npc('n$i'));
    }
    expect(await repo.refresh(paths), isTrue);
    expect(repo.index.entries, hasLength(60));
  });

  group('rename id', () {
    const to = EntityRef('npc', 'ada-reed');
    const toPath = 'entities/npcs/ada-reed.md';
    const mapPath = 'entities/maps/town.md';
    const mapFile =
        '---\nforge: 1\ntype: "map"\nid: "town"\nname: "Town"\n'
        'pins: [{label: "Home", ref: "npc/ada"}]\n---\n';
    final bramFile = npc(
      'bram',
      extra: '# my comment\n',
      body: 'Owes [[npc/ada|her]] money. `[[npc/ada]]`\n',
    );

    Future<CampaignRepo> setUpCampaign() async {
      final repo = await newCampaign();
      writeRaw(repo, _adaPath, npc('ada', body: 'I am [[npc/ada]].\n'));
      writeRaw(repo, _bramPath, bramFile);
      writeRaw(repo, mapPath, mapFile);
      writeRaw(repo, 'entities/npcs/broken.md', 'see npc/ada');
      return _asAiDraft(repo, [_adaPath, _bramPath]);
    }

    test('rewrites every reference after a backup', () async {
      final repo = await setUpCampaign();
      final result = await repo.rename(_ada, 'ada-reed');
      expect(result, isA<Renamed>());
      final renamed = result as Renamed;
      expect(renamed.updated, [mapPath, _bramPath]);
      expect(renamed.unreadable, ['entities/npcs/broken.md']);
      expect(readRaw(repo, _adaPath), isNull);
      expect(readRaw(repo, toPath), contains('id: "ada-reed"'));
      expect(readRaw(repo, toPath), contains('I am [[npc/ada-reed]].'));
      // Only the body changed, so Bram's comment survives.
      expect(
        readRaw(repo, _bramPath),
        bramFile.replaceFirst('[[npc/ada|', '[[npc/ada-reed|'),
      );
      expect(readRaw(repo, mapPath), contains('ref: "npc/ada-reed"'));
      expect(repo.index.backlinks(to), hasLength(3));
      // Untouched AI drafts stay drafts, under the new ref.
      expect(repo.originOf(to), Origin.aiDraft);
      expect(repo.originOf(_bram), Origin.aiDraft);
      expect(repo.provenanceOf(_ada), isNull);
      expect(repo.backups.read(repo.backups.list().last, _bramPath), bramFile);
    });

    test('refuses bad or taken ids', () async {
      final repo = await setUpCampaign();
      for (final slug in ['Bad Slug', 'bram', 'ada', 'con', '../x']) {
        expect(await repo.rename(_ada, slug), isA<RenameRefused>());
      }
      expect(readRaw(repo, _bramPath), bramFile);
    });

    test('a failure part way changes nothing', () async {
      final base = await setUpCampaign();
      final repo = await reopen(
        base,
        fault: (path) async {
          if (path == _bramPath) throw const FileSystemException('disk full');
        },
      );
      await expectLater(
        repo.rename(_ada, 'ada-reed'),
        throwsA(isA<FileSystemException>()),
      );
      expect(readRaw(repo, toPath), isNull);
      expect(readRaw(repo, mapPath), mapFile);
      expect(readRaw(repo, _bramPath), bramFile);
      expect(readRaw(repo, _adaPath), isNotNull);
      expect(repo.originOf(_ada), Origin.aiDraft);
      expect(repo.index[_ada], isNotNull);
      expect(repo.index[to], isNull);
    });
  });
}
