import 'dart:io';

import 'package:campaign_forge/data/campaign_repo.dart';
import 'package:campaign_forge/domain/campaign/provenance.dart';
import 'package:campaign_forge/domain/format/entity_ref.dart';
import 'package:campaign_forge/ui/ai_studio/studio_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../support/temp_campaign.dart';
import '../support/ui_harness.dart';

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await settle(tester);
}

Future<Harness> _open(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1600, 1100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final h = await Harness.create(tester, sample: true);
  await h.pump(tester);
  await h.openSample(tester);
  await _tap(tester, find.widgetWithText(ListTile, 'AI Studio'));
  return h;
}

String _fixture(String name) =>
    File('test/fixtures/ai-responses/$name').readAsStringSync();

Future<void> _check(WidgetTester tester, String text) async {
  await _tap(tester, find.text('Import'));
  await tester.enterText(find.byType(TextField).first, text);
  await tester.pump();
  await _tap(tester, find.text('Check pasted reply'));
  // The check runs in a background isolate.
  for (
    var i = 0;
    i < 50 && find.textContaining('Review:').evaluate().isEmpty;
    i++
  ) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
  }
}

void main() {
  test('wrapBareEntity wraps a lone entry and leaves anything else alone', () {
    const entry =
        '---\nforge: 1\ntype: "npc"\nid: "old-nell"\nname: "N"\n---\nHi\n';
    expect(
      wrapBareEntity(genericPack, entry),
      startsWith('=====FORGE FILE: entities/npcs/old-nell.md=====\n---'),
    );
    expect(
      wrapBareEntity(genericPack, '\uFEFF$entry'),
      contains('old-nell.md'),
    );
    const wrapped = '=====FORGE FILE: entities/npcs/a.md=====\nx\n';
    expect(wrapBareEntity(genericPack, wrapped), wrapped);
    expect(wrapBareEntity(genericPack, 'just some words'), 'just some words');
    final unknown = entry.replaceFirst('"npc"', '"dragon"');
    expect(wrapBareEntity(genericPack, unknown), unknown);
  });

  testWidgets('a single .md entry file can be chosen and imported', (
    tester,
  ) async {
    final h = await _open(tester);
    final file = File(p.join(h.root.path, 'old-nell.md'))
      ..writeAsStringSync(
        '---\nforge: 1\ntype: "npc"\nid: "old-nell"\nname: "Old Nell"\n'
        'summary: "Keeps the lamp."\nvisibility: "dm"\n---\nShe knows.\n',
      );
    h.platform.textFile = file.path;
    await _tap(tester, find.text('Import'));
    await _tap(tester, find.text('Choose .md or text file…'));
    for (
      var i = 0;
      i < 50 && find.textContaining('Review:').evaluate().isEmpty;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
    }
    expect(find.textContaining('Review:'), findsOneWidget);
    expect(find.textContaining('Old Nell'), findsWidgets);
  });

  testWidgets('importing the same files again says which ones changed', (
    tester,
  ) async {
    final h = await _open(tester);
    final c = h.app.campaign!;
    await _check(tester, _fixture('good.txt'));
    await _tap(tester, find.text('Accept all valid new items'));
    await _tap(tester, find.textContaining('Apply '));
    expect(find.textContaining('Imported '), findsOneWidget);
    await _tap(tester, find.text('Import something else'));

    // The same reply again. The sample campaign already held a different
    // Marta, so she still counts as changed; Pell is now identical.
    await _check(tester, _fixture('good.txt'));
    expect(find.textContaining('0 new'), findsWidgets);
    expect(find.textContaining('1 changed'), findsWidgets);
    expect(find.textContaining('1 unchanged'), findsWidgets);
    await _tap(tester, find.text('Discard'));

    // One file with new information.
    final edited = _fixture('good.txt').replaceFirst(
      'A ferry clerk who counts everything twice.',
      'A ferry clerk who now counts everything three times.',
    );
    await _check(tester, edited);
    expect(find.textContaining('2 changed'), findsWidgets);
    expect(find.textContaining('0 unchanged'), findsWidgets);
    await _tap(tester, find.text('Replace all 2 changed'));
    await _tap(tester, find.text('Choose them'));
    expect(find.text('Apply 2 chosen'), findsOneWidget);
    await _tap(tester, find.text('Apply 2 chosen'));
    expect(
      c.repo.index[const EntityRef('npc', 'pell-harrow')]?.summary,
      contains('three times'),
    );
  });

  testWidgets('the prompt tab builds a prompt and measures it', (tester) async {
    final h = await _open(tester);
    expect(find.textContaining('rough estimate'), findsOneWidget);
    expect(find.textContaining('ROLE', findRichText: true), findsWidgets);
    await tester.enterText(
      find.widgetWithText(TextField, 'What do you want?'),
      'Three dockside NPCs',
    );
    await settle(tester);
    expect(h.app.campaign!.studio.prompt, contains('Three dockside NPCs'));
    await _tap(tester, find.text('Save as .md'));
    expect(h.platform.saved.keys, ['campaign-forge-prompt.md']);
    expect(find.text('Send'), findsNothing);
  });

  testWidgets('a good reply is reviewed, accepted, labelled and undone', (
    tester,
  ) async {
    final h = await _open(tester);
    await _check(tester, _fixture('good.txt'));
    final c = h.app.campaign!;
    expect(
      find.textContaining('I assumed the ferry still runs.'),
      findsOneWidget,
    );
    // Nothing is chosen by default.
    expect(find.text('Apply 0 chosen'), findsOneWidget);
    await _tap(tester, find.text('Accept all valid new items'));
    expect(find.text('Apply 0 chosen'), findsNothing);
    await _tap(tester, find.textContaining('Apply '));
    expect(find.textContaining('Imported '), findsOneWidget);
    final id = c.repo.importHistory().single.id;
    final drafts = c.repo.index.entries
        .where((e) => c.repo.provenanceOf(e.ref)?.importId == id)
        .toList();
    expect(drafts, isNotEmpty);

    await _tap(tester, find.text('Open the review queue'));
    await _tap(tester, find.text('Mark all in this import reviewed').first);
    for (final d in drafts) {
      expect(c.repo.originOf(d.ref), Origin.aiReviewed);
    }

    await _tap(tester, find.widgetWithText(ListTile, 'AI Studio'));
    await _tap(tester, find.text('History'));
    await _tap(tester, find.text('Undo this import'));
    await _tap(tester, find.text('Undo import'));
    for (final d in drafts) {
      expect(
        File(p.join(h.samplePath, d.path)).existsSync(),
        isFalse,
        reason: d.path,
      );
    }
  });

  testWidgets('a bad reply shows errors and a fix request', (tester) async {
    final h = await _open(tester);
    await _check(tester, _fixture('bad.txt'));
    expect(find.text('Copy fix request'), findsOneWidget);
    expect(
      h.app.campaign!.studio.fixRequest,
      contains('Reply with corrected file blocks for ONLY these files.'),
    );
    await _tap(tester, find.text('Discard'));
    expect(find.text('Check pasted reply'), findsOneWidget);
  });

  testWidgets('a hostile reply cannot be applied', (tester) async {
    final h = await _open(tester);
    await _check(tester, _fixture('hostile.txt'));
    await _tap(tester, find.text('Accept all valid new items'));
    final c = h.app.campaign!;
    await _tap(tester, find.textContaining('Apply '));
    expect(
      File(p.join(h.samplePath, 'campaign.yaml')).readAsStringSync(),
      isNot(contains('hacked')),
    );
    for (final e in c.repo.index.entries) {
      expect(e.path, startsWith('entities/'));
    }
    expect(
      c.repo.originOf(const EntityRef('npc', 'claims-reviewed')),
      isNot(Origin.aiReviewed),
    );
  });
}
