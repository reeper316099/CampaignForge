import 'dart:io';

import 'package:campaign_forge/data/campaign_actions.dart';
import 'package:campaign_forge/data/campaign_files.dart';
import 'package:campaign_forge/data/pack_source.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../support/packs.dart';
import '../support/temp_campaign.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('packs', () {
    test('both built-in packs load from the app bundle', () async {
      final packs = await loadBuiltInPacks(rootBundle);
      expect(packs.map((i) => i.pack?.id), ['dnd5e-srd', 'generic']);
      expect(packs.every((i) => i.builtIn), isTrue);
    });

    test('user packs: broken ones are listed, built-in ids are kept', () async {
      final folder = tempFolder();
      void write(String path, String text) => File(p.join(folder.path, path))
        ..createSync(recursive: true)
        ..writeAsStringSync(text);
      for (final entry in readPackFiles('generic').entries) {
        write('copy-of-generic/${entry.key}', entry.value);
      }
      write('broken/pack.yaml', 'nonsense');
      final packs = await loadAllPacks(rootBundle, folder);
      final mine = packs.where((i) => !i.builtIn).toList();
      expect(mine.map((i) => i.folder), ['broken', 'copy-of-generic']);
      expect(mine.every((i) => i.pack == null), isTrue);
      expect(mine.last.problems.single.code, 'pack.duplicate');
    });
  });

  group('campaign actions', () {
    test('duplicate copies content under a new id', () async {
      final repo = await newCampaign();
      writeRaw(repo, 'entities/npcs/ada.md', npc('ada'));
      writeRaw(repo, '.forge/provenance.json', '{}');
      writeRaw(repo, '.forge/backups/x/manifest.json', '{}');
      writeRaw(repo, 'notes.txt', 'mine');
      final copy = await duplicateCampaign(repo.files.root);
      expect(p.basename(copy), 'test-campaign-copy');
      String? read(String path) => CampaignFiles(copy).readSync(path);
      expect(read('entities/npcs/ada.md'), npc('ada'));
      expect(read('.forge/provenance.json'), '{}');
      expect(read('.forge/backups/x/manifest.json'), isNull);
      expect(read('notes.txt'), isNull);
      expect(read('campaign.yaml'), contains('Test Campaign (copy)'));
      expect(read('campaign.yaml'), isNot(contains(repo.info.id)));
    });

    test('delete removes only campaign files', () async {
      final repo = await newCampaign();
      writeRaw(repo, 'entities/npcs/ada.md', npc('ada'));
      writeRaw(repo, 'my-notes.txt', 'keep me');
      expect(await deleteCampaignFiles(repo.files.root), ['my-notes.txt']);
      expect(readRaw(repo, 'my-notes.txt'), 'keep me');
      expect(readRaw(repo, 'campaign.yaml'), isNull);
      expect(repo.files.directory('entities').existsSync(), isFalse);
    });

    test('an emptied folder is removed', () async {
      final repo = await newCampaign();
      expect(await deleteCampaignFiles(repo.files.root), isEmpty);
      expect(Directory(repo.files.root).existsSync(), isFalse);
    });

    test('refuses a folder that is not a campaign', () async {
      final folder = tempFolder();
      File(p.join(folder.path, 'important.txt')).writeAsStringSync('x');
      await expectLater(
        deleteCampaignFiles(folder.path),
        throwsA(isA<RefusedFile>()),
      );
      expect(folder.listSync(), hasLength(1));
    });

    test('delete never follows a link out of the campaign', () async {
      final repo = await newCampaign();
      final outside = tempFolder();
      final precious = File(p.join(outside.path, 'precious.md'))
        ..writeAsStringSync('x');
      Directory(p.join(repo.files.root, 'assets')).deleteSync();
      Link(p.join(repo.files.root, 'assets')).createSync(outside.path);
      await deleteCampaignFiles(repo.files.root);
      expect(precious.existsSync(), isTrue);
    }, skip: Platform.isWindows ? 'creating links needs extra rights' : false);
  });
}
