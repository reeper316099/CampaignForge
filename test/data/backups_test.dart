import 'dart:io';

import 'package:campaign_forge/data/backups.dart';
import 'package:campaign_forge/data/campaign_files.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../support/temp_campaign.dart';

void main() {
  late CampaignFiles files;
  var tick = 0;
  late Backups backups;

  setUp(() {
    files = CampaignFiles(tempFolder().path);
    tick = 0;
    backups = Backups(
      files,
      now: () => DateTime.utc(2026, 1, 1).add(Duration(minutes: tick++)),
    );
    File(p.join(files.root, 'a.md')).writeAsStringSync('original');
  });

  test('a backup holds the file and notes which files did not exist', () async {
    final id = await backups.create('test', ['a.md', 'new.md']);
    final info = backups.info(id)!;
    expect(info.saved, ['a.md']);
    expect(info.absent, ['new.md']);
    expect(backups.read(id, 'a.md'), 'original');
  });

  test(
    'restore brings back old text and removes files that were new',
    () async {
      final id = await backups.create('test', ['a.md', 'new.md']);
      File(p.join(files.root, 'a.md')).writeAsStringSync('changed');
      File(p.join(files.root, 'new.md')).writeAsStringSync('added');
      await backups.restore(id, ['a.md', 'new.md']);
      expect(files.readSync('a.md'), 'original');
      expect(files.exists('new.md'), isFalse);
    },
  );

  test('only the newest $keptBackups backups are kept', () async {
    final ids = [
      for (var i = 0; i < keptBackups + 7; i++)
        await backups.create('r$i', ['a.md']),
    ];
    await backups.prune();
    final left = backups.list();
    expect(left, hasLength(keptBackups));
    expect(left, containsAll(ids.skip(7)));
    expect(left, isNot(contains(ids.first)));
  });

  test('a damaged backup is refused, not half restored', () async {
    final id = await backups.create('test', ['a.md']);
    File(p.join(files.root, '.forge/backups/$id/manifest.json'))
        .writeAsStringSync('{not json');
    expect(backups.info(id), isNull);
    expect(() => backups.restore(id, ['a.md']), throwsA(isA<RefusedFile>()));
  });
}
