import 'dart:io';

import 'package:campaign_forge/domain/format/entity_ref.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../support/ui_harness.dart';

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await settle(tester);
}

/// Opens an entry and waits for its page.
Future<void> _open(WidgetTester tester, Harness h, EntityRef ref) async {
  // ignore: unawaited_futures
  h.app.campaign!.openEntry(ref);
  for (var i = 0; i < 40 && find.byTooltip('More').evaluate().isEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
  }
  await settle(tester);
}

/// Waits for the export to finish and report.
Future<void> _done(WidgetTester tester, Harness h) => settle(
  tester,
  until: () {
    final c = h.app.campaign!;
    return !c.exporting && (c.notice != null || c.problem != null);
  },
);

void main() {
  testWidgets('exporting the player pack writes a new folder and says where', (
    tester,
  ) async {
    final h = await Harness.create(tester, sample: true);
    await h.pump(tester);
    await h.openSample(tester);
    final out = Directory(p.join(h.root.path, 'exports'))..createSync();
    h.platform.folder = out.path;

    await _tap(tester, find.text('Export…'));
    expect(find.text('Export campaign'), findsOneWidget);
    expect(find.textContaining('DM notes, DM-only fields'), findsOneWidget);
    await _tap(tester, find.text('Export…').last);
    await _done(tester, h);

    final folders = out.listSync().whereType<Directory>().toList();
    expect(folders, hasLength(1));
    final folder = folders.single.path;
    expect(p.basename(folder), contains('players'));
    expect(
      File(p.join(folder, 'README.md')).readAsStringSync(),
      contains('Player handouts'),
    );
    expect(
      File(p.join(folder, 'entities/npcs/marta-ironvale.md')).existsSync(),
      isTrue,
    );
    expect(find.textContaining('Exported'), findsOneWidget);
    expect(find.text('Show folder'), findsOneWidget);
    await _tap(tester, find.text('Show folder'));
    expect(h.platform.shown, [folder]);

    // A second export never overwrites the first.
    await _tap(tester, find.text('Export…'));
    await _tap(tester, find.text('Export…').last);
    await _done(tester, h);
    expect(out.listSync().whereType<Directory>(), hasLength(2));
  });

  testWidgets('one entry can be saved as a PDF and as Markdown', (
    tester,
  ) async {
    final h = await Harness.create(tester, sample: true);
    await h.pump(tester);
    await h.openSample(tester);
    await _open(tester, h, const EntityRef('npc', 'marta-ironvale'));

    await _tap(tester, find.byTooltip('More'));
    await _tap(tester, find.text('Export…'));
    expect(find.text('Export "Marta Ironvale"'), findsOneWidget);
    await _tap(tester, find.text('PDF'));
    await _tap(tester, find.text('Export…').last);
    await _done(tester, h);
    final pdf = h.platform.savedFiles.entries.single;
    expect(pdf.key, endsWith('.pdf'));
    expect(String.fromCharCodes(pdf.value.take(5)), '%PDF-');

    await _tap(tester, find.byTooltip('More'));
    await _tap(tester, find.text('Export…'));
    await _tap(tester, find.text('Me (GM)'));
    await _tap(tester, find.text('Export…').last);
    await _done(tester, h);
    expect(h.platform.savedFiles.keys.last, 'marta-ironvale.md');
    final markdown = String.fromCharCodes(h.platform.savedFiles.values.last);
    expect(markdown, contains('Marta Ironvale'));
  });

  testWidgets('a DM only entry offers only the GM copy', (tester) async {
    final h = await Harness.create(tester, sample: true);
    await h.pump(tester);
    await h.openSample(tester);
    final dmOnly = h.app.campaign!.repo.index.entries.firstWhere(
      (e) => !e.playersCanSee,
    );
    await _open(tester, h, dmOnly.ref);
    await _tap(tester, find.byTooltip('More'));
    await _tap(tester, find.text('Export…'));
    expect(find.textContaining('not shared with players yet'), findsOneWidget);
    await _tap(tester, find.text('Export…').last);
    await _done(tester, h);
    // It exported the GM copy, so the entry's own text is in the file.
    expect(h.platform.savedFiles.keys.single, endsWith('.md'));
  });
}
