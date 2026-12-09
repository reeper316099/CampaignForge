import 'dart:io';

import 'package:appflowy_editor/appflowy_editor.dart' as af;
import 'package:campaign_forge/domain/format/entity_ref.dart';
import 'package:campaign_forge/ui/common/campaign_image.dart';
import 'package:campaign_forge/ui/common/links.dart';
import 'package:campaign_forge/ui/editor/body_editor.dart';
import 'package:campaign_forge/ui/editor/bridge.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../support/ui_harness.dart';

const _marta = EntityRef('npc', 'marta-ironvale');
const _martaPath = 'entities/npcs/marta-ironvale.md';

Future<Harness> _open(
  WidgetTester tester, [
  EntityRef ref = _marta,
  void Function(Harness h)? before,
]) async {
  final h = await Harness.create(tester, sample: true);
  before?.call(h);
  await h.pump(tester);
  await h.openSample(tester);
  // Not awaited: it starts work that only moves while `settle` runs.
  // ignore: unawaited_futures
  h.app.campaign!.openEntry(ref);
  await settle(tester);
  return h;
}

String _read(Harness h, [String path = _martaPath]) =>
    File(p.join(h.samplePath, path)).readAsStringSync();

void _write(Harness h, String path, String text) =>
    File(p.join(h.samplePath, path))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(text);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await settle(tester);
}

af.EditorState _editor(WidgetTester tester) =>
    tester.state<BodyEditorState>(find.byType(BodyEditor)).editor;

void _cursor(af.EditorState editor, List<int> path, int offset) =>
    editor.selection = af.Selection.collapsed(
      af.Position(path: path, offset: offset),
    );

void main() {
  testWidgets('edits to the header are saved and keep the body', (
    tester,
  ) async {
    final h = await _open(tester);
    final before = _read(h).split('---\n').last;
    expect(find.text('Saved'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Marta Ironvale'),
      'Marta Ironhand',
    );
    await tester.pump();
    expect(find.text('Unsaved'), findsOneWidget);
    await settle(tester);
    expect(find.text('Saved'), findsOneWidget);
    expect(_read(h), contains('name: "Marta Ironhand"'));
    expect(_read(h), endsWith(before));

    await _tap(tester, find.widgetWithText(FilterChip, 'Players'));
    expect(_read(h), contains('visibility: "dm"'));
  });

  testWidgets('pack fields are edited through the generated form', (
    tester,
  ) async {
    final h = await _open(tester);
    await _tap(tester, find.text('Details'));
    await tester.enterText(find.widgetWithText(TextField, 'Role'), 'Smith');
    await settle(tester);
    expect(_read(h), contains('role: "Smith"'));
  });

  testWidgets('the body shows names for links and saves what is typed', (
    tester,
  ) async {
    final h = await _open(tester);
    expect(
      find.textContaining('night tide at Saltmarrow', findRichText: true),
      findsOneWidget,
    );
    final editor = _editor(tester);
    _cursor(editor, [0], 0);
    // ignore: unawaited_futures
    editor.insertTextAtCurrentSelection('Old ');
    await settle(tester);
    expect(_read(h), contains('Old Marta works the night tide at'));
    expect(_read(h), contains('[[location/saltmarrow]]'));
    expect(_read(h), contains('> [!dm]\n> She marks every blade'));
  });

  testWidgets('a DM box cannot be broken open by keys or selections', (
    tester,
  ) async {
    await _open(tester);
    final editor = _editor(tester);
    final box = editor.document.root.children[1];
    expect(box.type, ForgeBlock.dm);

    _cursor(editor, [1, 0], 0);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await settle(tester);
    expect(editor.document.root.children[1].type, ForgeBlock.dm);
    expect(
      editor.document.root.children[0].delta!.toPlainText(),
      isNot(contains('She marks')),
    );

    // A selection from public text into the box stops at the edge.
    editor.selection = af.Selection(
      start: af.Position(path: [0], offset: 2),
      end: af.Position(path: [1, 0], offset: 3),
    );
    await tester.pump();
    expect(editor.selection!.end.path, [0]);
    // And one starting inside cannot reach out.
    editor.selection = af.Selection(
      start: af.Position(path: [1, 0], offset: 3),
      end: af.Position(path: [0], offset: 2),
    );
    await tester.pump();
    expect(editor.selection!.end.path, [1, 0]);

    // Selecting right across a whole box and deleting it never spills the
    // secret into public text.
    _cursor(editor, [0], 0);
    final after = editor.document.root.children.length;
    // ignore: unawaited_futures
    editor.apply(
      editor.transaction..insertNode([after], af.paragraphNode(text: 'tail')),
    );
    await settle(tester);
    editor.selection = af.Selection(
      start: af.Position(path: [0], offset: 2),
      end: af.Position(path: [after], offset: 2),
    );
    await tester.pump();
    // ignore: unawaited_futures
    editor.deleteSelection(editor.selection!);
    await settle(tester);
    for (final node in editor.document.root.children) {
      if (node.type == ForgeBlock.dm) continue;
      expect(node.delta?.toPlainText() ?? '', isNot(contains('She marks')));
      expect(node.children, isEmpty);
    }
  });

  testWidgets('typing two brackets links to an entry', (tester) async {
    final h = await _open(tester);
    final editor = _editor(tester);
    final end = editor.document.root.children[0].delta!.length;
    _cursor(editor, [0], end);
    // ignore: unawaited_futures
    editor.insertTextAtCurrentSelection('[');
    await settle(tester);
    final bracket = tester
        .widget<af.AppFlowyEditor>(find.byType(af.AppFlowyEditor))
        .characterShortcutEvents
        .firstWhere((e) => e.character == '[');
    // ignore: unawaited_futures
    bracket.execute(editor);
    await settle(tester);
    await tester.enterText(
      find.widgetWithText(TextField, 'Search entries'),
      'wren',
    );
    await settle(tester);
    await _tap(tester, find.widgetWithText(ListTile, 'Sister Wren'));
    expect(_read(h), contains('[[npc/sister-wren]]'));
    expect(_read(h), isNot(contains(r'\[')));
  });

  testWidgets('leaving at once still saves', (tester) async {
    final h = await _open(tester);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Marta Ironvale'),
      'Quick',
    );
    await _tap(tester, find.byTooltip('Back to the list'));
    expect(h.app.campaign!.draft, isNull);
    expect(_read(h), contains('name: "Quick"'));
  });

  testWidgets('a change on disk asks before overwriting', (tester) async {
    final h = await _open(tester);
    _write(h, _martaPath, _read(h).replaceFirst('night tide', 'day shift'));
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Marta Ironvale'),
      'Marta Ironhand',
    );
    await settle(tester);
    expect(find.text('This file changed outside the app'), findsOneWidget);
    expect(_read(h), contains('day shift'));
    expect(_read(h), isNot(contains('Ironhand')));

    await _tap(tester, find.text('View both'));
    expect(find.text('On disk'), findsOneWidget);
    await _tap(tester, find.text('Take disk version'));
    expect(find.textContaining('day shift', findRichText: true), findsWidgets);
    expect(find.text('Saved'), findsOneWidget);
  });

  testWidgets('backlinks, missing links and stubs', (tester) async {
    final h = await _open(
      tester,
      _marta,
      (h) => _write(
        h,
        'entities/notes/pointer.md',
        '---\nforge: 1\ntype: "note"\nid: "pointer"\nname: "Pointer note"\n'
            '---\nSee [[npc/marta-ironvale]] and [[npc/nobody-yet]].\n',
      ),
    );
    // The side panel's list is the last scrollable on the page.
    await tester.scrollUntilVisible(
      find.text('Pointer note'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await settle(tester);
    await _tap(tester, find.widgetWithText(ListTile, 'Pointer note'));
    await tester.scrollUntilVisible(
      find.text('Create stub'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await _tap(tester, find.text('Create stub'));
    expect(
      _read(h, 'entities/npcs/nobody-yet.md'),
      contains('Stub created for missing link'),
    );
    expect(find.text('Create stub'), findsNothing);
  });

  testWidgets('images are added, shown and refused safely', (tester) async {
    final h = await _open(tester);
    final good = File(p.join(h.root.path, 'Anvil photo.png'))
      ..writeAsBytesSync(img.encodePng(img.Image(width: 8, height: 8)));
    final bad = File(p.join(h.root.path, 'evil.png'))
      ..writeAsStringSync('<svg onload="alert(1)"/>');

    h.platform.images = [bad.path];
    await _tap(tester, find.text('Add image'));
    expect(find.textContaining('only PNG'), findsOneWidget);
    expect(_read(h), isNot(contains('images:')));
    await _tap(tester, find.text('Dismiss'));

    h.platform.images = [good.path];
    await _tap(tester, find.text('Add image'));
    expect(_read(h), contains('assets/npcs/anvil-photo.png'));
    expect(_read(h), contains('"portrait"'));
    expect(find.byType(CampaignImage), findsOneWidget);

    h.platform.clipboard = img.encodePng(img.Image(width: 4, height: 4));
    await _tap(tester, find.text('Paste image'));
    expect(_read(h), contains('assets/npcs/marta-ironvale.png'));
  });

  testWidgets('a body Markdown cannot hold is read only', (tester) async {
    final h = await _open(
      tester,
      _marta,
      (h) => _write(
        h,
        _martaPath,
        '---\nforge: 1\ntype: "npc"\nid: "marta-ironvale"\nname: "Marta"\n'
        '---\n| a | b |\n|---|---|\n| 1 | 2 |\n',
      ),
    );
    expect(find.textContaining('The body is read only'), findsOneWidget);
    expect(_editor(tester).editable, isFalse);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Marta'),
      'Martha',
    );
    await settle(tester);
    expect(_read(h), contains('| a | b |\n|---|---|\n| 1 | 2 |\n'));
  });

  testWidgets('creatures show a stat block with an edit switch', (
    tester,
  ) async {
    final h = await Harness.create(tester);
    final creature = h.addCreatureCampaign();
    await h.pump(tester);
    await _tap(tester, find.text('Five'));
    // ignore: unawaited_futures
    h.app.campaign!.openEntry(const EntityRef('creature', 'tide-hound'));
    await settle(tester);

    expect(find.text('Stat block'), findsOneWidget);
    expect(find.text('STR'), findsOneWidget);
    expect(find.text('13'), findsOneWidget);
    expect(find.textContaining('Armor Class', findRichText: true), findsOne);
    expect(find.widgetWithText(TextField, 'Armor Class *'), findsNothing);
    await _tap(tester, find.text('Edit stats'));
    await tester.enterText(
      find.widgetWithText(TextField, 'Armor Class *'),
      'twelve',
    );
    await settle(tester);
    expect(find.text('Whole number'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Armor Class *'),
      '14',
    );
    await settle(tester);
    final saved = creature.readAsStringSync();
    expect(saved, contains('ac: 14'));
    expect(saved, contains('It smells of rope.'));
  });

  testWidgets('a campaign cover is set and shown on its card', (tester) async {
    final h = await _open(tester);
    // ignore: unawaited_futures
    h.app.campaign!.leaveEntry();
    await settle(tester);
    final picture = File(p.join(h.root.path, 'harbor.png'))
      ..writeAsBytesSync(img.encodePng(img.Image(width: 8, height: 4)));
    h.platform.images = [picture.path];
    await _tap(tester, find.text('Choose cover image…'));
    expect(
      _read(h, 'campaign.yaml'),
      contains('cover: "assets/covers/harbor.png"'),
    );
    await _tap(tester, find.byTooltip('All campaigns'));
    expect(find.byType(CampaignImage), findsOneWidget);
  });

  testWidgets('delete and change id from the menu', (tester) async {
    final h = await _open(tester);
    await _tap(tester, find.byTooltip('More'));
    await _tap(tester, find.text('Change id…'));
    await tester.enterText(find.byType(TextField).last, 'marta');
    await _tap(tester, find.text('Change'));
    expect('${h.app.campaign!.draft?.ref}', 'npc/marta');
    await _tap(tester, find.byTooltip('More'));
    await _tap(tester, find.text('Move to trash'));
    await _tap(tester, find.widgetWithText(FilledButton, 'Move to trash'));
    expect(h.app.campaign!.draft, isNull);
    expect(
      File(p.join(h.samplePath, 'entities/npcs/marta.md')).existsSync(),
      isFalse,
    );
  });

  testWidgets('a pasted remote image is never fetched or saved', (
    tester,
  ) async {
    final h = await _open(tester);
    final editor = _editor(tester);
    // ignore: unawaited_futures
    editor.apply(
      editor.transaction
        ..insertNode([0], af.imageNode(url: 'https://example.com/x.png')),
    );
    await settle(tester);
    expect(find.text('Remote images are not allowed.'), findsOneWidget);
    expect(find.byType(Image), findsNothing);
    // The app's network block would have thrown if anything had tried.
    expect(tester.takeException(), isNull);
    expect(_read(h), isNot(contains('example.com')));
  });

  test('only web and mail links can be opened', () {
    for (final ok in ['https://e.com/a', 'http://e.com', 'mailto:a@e.com']) {
      expect(allowedLink(ok), isNotNull, reason: ok);
    }
    for (final bad in [
      'file:///etc/passwd',
      'javascript:alert(1)',
      'data:text/html,x',
      'smb://host/share',
      'e.com',
      '',
    ]) {
      expect(allowedLink(bad), isNull, reason: bad);
    }
  });
}
