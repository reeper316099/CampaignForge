import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../support/ui_harness.dart';

Future<Harness> _open(WidgetTester tester) async {
  final h = await Harness.create(tester, sample: true);
  await h.pump(tester);
  await h.openSample(tester);
  return h;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  // Scrolling takes effect on the next frame; tapping before it misses.
  await tester.pump();
  await tester.tap(finder);
  await settle(tester);
}

/// Scrolls the overview until [finder] is built and visible.
Future<void> _scrollTo(
  WidgetTester tester,
  Finder finder, {
  double by = 200,
}) async {
  await tester.scrollUntilVisible(
    finder,
    by,
    // The side rail is the first scrollable; the page is the second.
    scrollable: find.byType(Scrollable).at(1),
  );
  await settle(tester);
}

/// The rail entry with [label].
Finder _rail(String label) => find.widgetWithText(ListTile, label).first;

String _read(Harness h, String path) =>
    File(p.join(h.samplePath, path)).readAsStringSync();

void main() {
  testWidgets('overview shows counts, missing links and the check', (
    tester,
  ) async {
    await _open(tester);
    expect(find.text('NPC: 5'), findsOneWidget);
    await _scrollTo(tester, find.textContaining('location/lamp-house'));
    expect(find.textContaining('does not exist'), findsOneWidget);
  });

  testWidgets('lists filter, search, sort and switch layout', (tester) async {
    final h = await _open(tester);
    final c = h.app.campaign!;
    await _tap(tester, _rail('NPC'));
    expect(find.text('NPC (5)'), findsOneWidget);
    expect(find.text('Marta Ironvale'), findsOneWidget);
    expect(find.text('DM only'), findsWidgets);

    await tester.enterText(find.byType(TextField).first, 'ledger');
    await settle(tester);
    expect(find.textContaining('(1)'), findsOneWidget);
    await _tap(tester, find.text('Clear filters'));

    await _tap(tester, find.text('Tags'));
    await _tap(tester, find.widgetWithText(CheckboxMenuButton, 'harbor'));
    expect(c.entries.map((e) => e.name), [
      'Captain Bramble',
      'Marta Ironvale',
      'Odo Fennick',
    ]);
    await _tap(tester, find.text('Tags'));
    await _tap(tester, find.text('Clear filters'));

    await _tap(tester, find.text('Visibility'));
    await _tap(tester, find.widgetWithText(CheckboxMenuButton, 'DM only'));
    expect(c.entries.map((e) => e.name), ['Odo Fennick', 'The Tallyman']);
    await _tap(tester, find.text('Visibility'));
    await _tap(tester, find.text('Clear filters'));

    await _tap(tester, find.byTooltip('Show as a list'));
    expect(find.byType(ListView), findsWidgets);
    expect(c.grid, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('bulk tag, trash and restore', (tester) async {
    final h = await _open(tester);
    await _tap(tester, _rail('NPC'));
    await _tap(tester, find.byType(Checkbox).first);
    expect(find.text('1 selected'), findsOneWidget);

    await _tap(tester, find.text('Add tag'));
    await tester.enterText(find.byType(TextField).last, 'Bad Tag');
    await _tap(tester, find.text('Apply'));
    expect(find.textContaining('lowercase'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'regular');
    await _tap(tester, find.text('Apply'));
    const path = 'entities/npcs/captain-bramble.md';
    expect(_read(h, path), contains('"regular"'));

    await _tap(tester, find.widgetWithText(OutlinedButton, 'Trash'));
    await _tap(tester, find.text('Move to trash'));
    expect(File(p.join(h.samplePath, path)).existsSync(), isFalse);
    expect(find.text('Captain Bramble'), findsNothing);

    // The sidebar is one scrolling list; Trash is at its end.
    await tester.scrollUntilVisible(
      _rail('Trash'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await settle(tester);
    await _tap(tester, _rail('Trash'));
    expect(find.text('npc/captain-bramble'), findsOneWidget);
    await _tap(tester, find.text('Restore'));
    expect(File(p.join(h.samplePath, path)).existsSync(), isTrue);
    expect(find.text('The trash is empty'), findsOneWidget);
  });

  testWidgets('review queue and creating an entry', (tester) async {
    final h = await _open(tester);
    final c = h.app.campaign!;
    await _tap(tester, _rail('Review'));
    expect(c.entries, hasLength(4));
    await _tap(tester, find.text('Mark all reviewed'));
    expect(find.text('Nothing waiting for review'), findsOneWidget);
    expect(c.reviewCount, 0);

    await _tap(tester, _rail('Faction'));
    await _tap(tester, find.text('New Faction'));
    await tester.enterText(find.byType(TextField).last, 'Bell Wardens');
    await _tap(tester, find.text('Create'));
    expect(find.text('Bell Wardens'), findsOneWidget);
    expect(_read(h, 'entities/factions/bell-wardens.md'), contains('"dm"'));
  });

  testWidgets('the brief is edited and saved', (tester) async {
    final h = await _open(tester);
    await _scrollTo(tester, find.text('Edit brief'));
    await _tap(tester, find.text('Edit brief'));
    await tester.enterText(
      find.widgetWithText(TextField, 'Tone'),
      'Foggy and quiet',
    );
    await _scrollTo(tester, find.text('Save brief'), by: -200);
    await _tap(tester, find.text('Save brief'));
    expect(_read(h, 'campaign.yaml'), contains('tone: "Foggy and quiet"'));
    expect(find.text('Tone: Foggy and quiet'), findsOneWidget);
  });

  testWidgets('players view never shows or finds DM-only content', (
    tester,
  ) async {
    const secret = 'zzsecret';
    final h = await Harness.create(tester, sample: true);
    // The secret sits everywhere players must not see it.
    void write(String path, String text) {
      File(p.join(h.samplePath, path))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(text);
    }

    write(
      'entities/npcs/hidden-one.md',
      '---\nforge: 1\ntype: "npc"\nid: "hidden-one"\nname: "$secret name"\n'
          'summary: "$secret summary"\ntags: ["$secret"]\n'
          'visibility: "dm"\nlinks: ["npc/open-one"]\n---\n$secret body\n',
    );
    write(
      'entities/npcs/open-one.md',
      '---\nforge: 1\ntype: "npc"\nid: "open-one"\nname: "Aaron Open"\n'
          'summary: "Friendly"\nvisibility: "players"\n'
          'links: ["npc/hidden-one"]\nsecrets: "$secret field"\n---\n'
          'Hello.\n\n> [!dm]\n> $secret block\n',
    );
    await h.pump(tester);
    await h.openSample(tester);
    final leak = find.textContaining(secret, skipOffstage: false);
    expect(leak, findsWidgets);

    await _tap(tester, find.text('Players view'));
    expect(leak, findsNothing);
    expect(find.textContaining('DM-only entries'), findsOneWidget);
    for (final hidden in ['Review', 'Trash', 'Stubs', 'Campaign brief']) {
      expect(find.text(hidden), findsNothing);
    }

    await _tap(tester, _rail('NPC'));
    expect(leak, findsNothing);
    expect(find.byType(Checkbox), findsNothing);
    expect(find.text('New NPC'), findsNothing);

    // The entry page shows only what players may see.
    await _tap(tester, find.text('Aaron Open'));
    expect(find.textContaining('Hello.', findRichText: true), findsOneWidget);
    expect(leak, findsNothing);
    expect(find.textContaining('Linked from'), findsNothing);
    expect(find.byType(TextFormField), findsNothing);
    await _tap(tester, find.byTooltip('Back to the list'));

    // Searching for the secret must not even reveal that something matched.
    await tester.enterText(find.byType(TextField).first, secret);
    await settle(tester);
    expect(h.app.campaign!.entries, isEmpty);
    await _tap(tester, find.byTooltip('Command palette'));
    await tester.enterText(find.byType(TextField).last, secret);
    await settle(tester);
    expect(find.text('No matches'), findsOneWidget);
  });

  testWidgets('the command palette jumps with the keyboard', (tester) async {
    final h = await _open(tester);
    await _tap(tester, find.byTooltip('Command palette'));
    await tester.enterText(find.byType(TextField).last, 'wren');
    await settle(tester);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect('${h.app.campaign!.draft?.ref}', 'npc/sister-wren');
  });
}
