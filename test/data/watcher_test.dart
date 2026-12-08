import 'dart:io';

import 'package:campaign_forge/data/campaign_repo.dart';
import 'package:campaign_forge/domain/format/entity_ref.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../support/temp_campaign.dart';

/// Waits until [done] is true, re-checking after every change.
Future<void> _until(CampaignRepo repo, bool Function() done) async {
  final deadline = DateTime.now().add(const Duration(seconds: 20));
  while (!done()) {
    if (DateTime.now().isAfter(deadline)) fail('the watcher saw nothing');
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}

void main() {
  test('outside adds, edits and deletes reach the index', () async {
    final repo = await newCampaign();
    const ref = EntityRef('npc', 'ada');
    const path = 'entities/npcs/ada.md';
    Directory(p.join(repo.files.root, 'entities', 'npcs'))
        .createSync(recursive: true);
    expect(await repo.watch(), isTrue);

    writeRaw(repo, path, npc('ada'));
    await _until(repo, () => repo.index[ref] != null);

    writeRaw(repo, path, npc('ada', body: 'Walrus.\n'));
    await _until(
      repo,
      () => repo.index[ref]?.bodyText.contains('walrus') ?? false,
    );

    File(p.join(repo.files.root, path)).deleteSync();
    await _until(repo, () => repo.index[ref] == null);

    // A type folder that did not exist when watching began.
    const place = EntityRef('location', 'pier');
    writeRaw(
      repo,
      'entities/locations/pier.md',
      '---\nforge: 1\ntype: "location"\nid: "pier"\nname: "Pier"\n---\n',
    );
    await _until(repo, () => repo.index[place] != null);
  });

  test('rescan finds changes without watching', () async {
    final repo = await newCampaign();
    var notified = 0;
    final listening = repo.changes.listen((_) => notified++);
    addTearDown(listening.cancel);
    writeRaw(repo, 'entities/npcs/ada.md', npc('ada'));
    await repo.rescan();
    await repo.rescan();
    await pumpEventQueue();
    expect(repo.index.entries, hasLength(1));
    expect(notified, 1);
  });
}
