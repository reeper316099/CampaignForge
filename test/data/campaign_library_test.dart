import 'dart:io';

import 'package:campaign_forge/data/campaign_library.dart';
import 'package:campaign_forge/data/campaign_repo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../support/temp_campaign.dart';

void main() {
  late CampaignLibrary library;
  setUp(() => library = CampaignLibrary(tempFolder()));

  test('lists campaigns without reading anything inside them', () async {
    final repo = await newCampaign();
    await repo.createEntity('npc', 'Ada');
    await library.remember(repo, opened: true);

    // With entries and app data gone, listing still works and still shows the
    // remembered numbers, so it cannot be reading them.
    for (final folder in ['entities', '.forge']) {
      Directory(p.join(repo.files.root, folder)).deleteSync(recursive: true);
    }
    final card = (await library.cards()).single;
    expect(card.title, 'Test Campaign');
    expect(card.problem, isNull);
    expect(card.stats?.counts, {'npc': 1});
    expect(card.stats?.toReview, 0);
    expect(card.lastOpened, isNotNull);
  });

  test('titles come fresh from campaign.yaml', () async {
    final repo = await newCampaign();
    await library.add(repo.files.root);
    await library.add(repo.files.root);
    writeRaw(
      repo,
      'campaign.yaml',
      (readRaw(repo, 'campaign.yaml') ?? '').replaceFirst(
        'Test Campaign',
        'Edited',
      ),
    );
    final card = (await library.cards()).single;
    expect(card.title, 'Edited');
    expect(card.stats, isNull);
    expect(card.lastOpened, isNull);
  });

  test('a moved or damaged campaign keeps its name and says why', () async {
    final repo = await newCampaign();
    await library.remember(repo);
    writeRaw(repo, 'campaign.yaml', ': : :');
    expect((await library.cards()).single.problem, contains('damaged'));
    Directory(repo.files.root).renameSync('${repo.files.root}-moved');
    final card = (await library.cards()).single;
    expect(card.problem, contains('not found'));
    expect(card.title, 'Test Campaign');
  });

  test('removing from the list leaves the files', () async {
    final repo = await newCampaign();
    await library.add(repo.files.root);
    await library.remove(repo.files.root);
    expect(await library.cards(), isEmpty);
    expect(readRaw(repo, 'campaign.yaml'), isNotNull);
  });

  test('a damaged list is set aside, not destroyed', () async {
    library.file.writeAsStringSync('{broken');
    expect(await library.cards(), isEmpty);
    expect(library.warning, isNotNull);
    expect(File('${library.file.path}.damaged').readAsStringSync(), '{broken');
  });

  test('changes made at the same time are all kept', () async {
    final folder = tempFolder().path;
    await Future.wait([
      for (var i = 0; i < 10; i++) library.add(p.join(folder, 'c$i')),
    ]);
    expect(await library.cards(), hasLength(10));
  });
}
