import 'dart:io';

import 'package:campaign_forge/data/campaign_repo.dart';
import 'package:campaign_forge/domain/format/entity_ref.dart';
import 'package:campaign_forge/domain/format/markdown/model.dart';
import 'package:campaign_forge/ui/entity/entity_draft.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../support/packs.dart';

void main() {
  late Directory root;
  late CampaignRepo repo;
  late EntityRef ref;
  late File file;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('forge_draft');
    repo = await CampaignRepo.create(
      parent: root,
      pack: shippedPack('generic'),
      title: 'Draft test',
    );
    ref = await repo.createEntity('npc', 'Marta');
    file = File(p.join(repo.files.root, repo.pathFor(ref)));
  });
  tearDown(() async {
    await repo.close();
    await root.delete(recursive: true);
  });

  test('saves fields and keeps unknown keys and the untouched body', () async {
    file.writeAsStringSync(
      '---\nforge: 1\ntype: "npc"\nid: "marta"\nname: "Marta"\n'
      'zeta: "z"\nalpha: "a"\n---\n*  odd   spacing*\n',
    );
    final draft = EntityDraft(repo, ref);
    addTearDown(draft.dispose);
    draft.setValue('role', 'Smith');
    expect(draft.state, SaveState.unsaved);
    expect(await draft.flush(), isTrue);
    final text = file.readAsStringSync();
    expect(text, contains('role: "Smith"'));
    expect(text.indexOf('zeta'), lessThan(text.indexOf('alpha')));
    expect(text, endsWith('*  odd   spacing*\n'));
  });

  test('autosaves after a pause', () async {
    final draft = EntityDraft(repo, ref);
    addTearDown(draft.dispose);
    draft.setValue('role', 'Smith');
    await Future<void>.delayed(autosaveDelay * 2);
    expect(file.readAsStringSync(), contains('Smith'));
    expect(draft.state, SaveState.saved);
  });

  test('writes the body from the editor', () async {
    final draft = EntityDraft(repo, ref);
    addTearDown(draft.dispose);
    draft
      ..bodySource = (() => const [
        DmBlock([
          Paragraph([TextRun('hush')]),
        ]),
      ])
      ..touchBody();
    expect(await draft.flush(), isTrue);
    expect(file.readAsStringSync(), endsWith('> [!dm]\n> hush\n'));
  });

  test('an outside change reloads when there is nothing to lose', () async {
    final draft = EntityDraft(repo, ref);
    addTearDown(draft.dispose);
    final before = draft.revision;
    file.writeAsStringSync(
      file.readAsStringSync().replaceFirst('Marta', 'Martha'),
    );
    await repo.refresh([repo.pathFor(ref)!]);
    await Future<void>.delayed(Duration.zero);
    expect(draft.data['name'], 'Martha');
    expect(draft.revision, greaterThan(before));
  });

  test('never overwrites an outside change without being told', () async {
    final draft = EntityDraft(repo, ref);
    addTearDown(draft.dispose);
    final outside = file.readAsStringSync().replaceFirst('Marta', 'Martha');
    file.writeAsStringSync(outside);
    draft.setValue('role', 'Smith');
    expect(await draft.flush(), isFalse);
    expect(draft.conflict?.content, outside);
    expect(file.readAsStringSync(), outside);

    expect(await draft.keepMine(), isTrue);
    expect(file.readAsStringSync(), contains('Smith'));
    expect(file.readAsStringSync(), isNot(contains('Martha')));
  });

  test('taking the disk version drops the edits', () async {
    final draft = EntityDraft(repo, ref);
    addTearDown(draft.dispose);
    file.writeAsStringSync(
      file.readAsStringSync().replaceFirst('Marta', 'Martha'),
    );
    draft.setValue('role', 'Smith');
    await draft.flush();
    draft.reload();
    expect(draft.data['name'], 'Martha');
    expect(draft.data['role'], isNull);
    expect(draft.dirty, isFalse);
  });

  test('refuses an empty name and says so', () async {
    final draft = EntityDraft(repo, ref);
    addTearDown(draft.dispose);
    draft.setValue('name', '  ');
    expect(await draft.flush(), isFalse);
    expect(draft.state, SaveState.error);
    expect(file.readAsStringSync(), contains('"Marta"'));
  });

  test('stubs are made once and pins are remembered', () async {
    const missing = EntityRef('location', 'lamp-house');
    expect(await repo.createStub(missing), isTrue);
    expect(await repo.createStub(missing), isFalse);
    expect(repo.index[missing]?.name, 'Lamp House');
    expect(repo.index[missing]?.isStub, isTrue);
    await repo.setPinned(ref, pinned: true);
    expect(repo.pins, {ref});
    await repo.setPinned(ref, pinned: false);
    expect(repo.pins, isEmpty);
  });
}
