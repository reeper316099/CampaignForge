import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../support/ui_harness.dart';

Future<void> _menu(WidgetTester tester, String item) async {
  await tester.tap(find.byTooltip('Actions for The Salt Ledger'));
  await settle(tester);
  await tester.tap(find.text(item));
  await settle(tester);
}

void main() {
  testWidgets('empty state explains the loop', (tester) async {
    final h = await Harness.create(tester);
    await h.pump(tester);
    expect(find.text('No campaigns yet'), findsOneWidget);
    expect(find.textContaining('1. Generate'), findsOneWidget);
    expect(find.textContaining('3. Review'), findsOneWidget);
    expect(find.text('New campaign'), findsOneWidget);
  });

  testWidgets('cards, including a missing campaign', (tester) async {
    final h = await Harness.create(tester, sample: true);
    h.list(p.join(h.root.path, 'gone-campaign'));
    await h.pump(tester);
    expect(find.text('The Salt Ledger'), findsOneWidget);
    expect(find.textContaining('harbor town'), findsOneWidget);
    expect(find.text('Not opened yet'), findsOneWidget);
    expect(find.textContaining('Unavailable'), findsOneWidget);
    expect(find.text('Locate…'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'salt');
    await settle(tester);
    expect(find.text('gone-campaign'), findsNothing);
    await tester.enterText(find.byType(TextField), 'zzz');
    await settle(tester);
    expect(find.text('No campaign matches your search'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '');
    await settle(tester);
    await tester.tap(find.text('Remove'));
    await settle(tester);
    expect(find.text('gone-campaign'), findsNothing);
  });

  testWidgets('opening and going back remembers the numbers', (tester) async {
    final h = await Harness.create(tester, sample: true);
    await h.pump(tester);
    await h.openSample(tester);
    expect(find.text('In this campaign'), findsOneWidget);
    await tester.tap(find.byTooltip('All campaigns'));
    await settle(tester, until: () => h.app.campaign == null);
    expect(find.text('13 entries'), findsOneWidget);
    expect(find.text('4 to review'), findsOneWidget);
    expect(find.text('Opened today'), findsOneWidget);
  });

  testWidgets('a new campaign is created and opened', (tester) async {
    final h = await Harness.create(tester);
    await h.pump(tester);
    await tester.tap(find.text('New campaign'));
    await settle(tester);
    await tester.tap(find.text('Create'));
    await settle(tester);
    expect(find.textContaining('Give it a title'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Fresh Start');
    await tester.tap(find.text('Create'));
    await settle(tester, until: () => h.app.campaign != null);
    expect(
      File(p.join(h.root.path, 'campaigns', 'fresh-start', 'campaign.yaml'))
          .existsSync(),
      isTrue,
    );
    // The first pack listed is the 5E one, and its types drive the rail.
    await tester.scrollUntilVisible(
      find.text('Spell'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Spell'), findsOneWidget);
  });

  testWidgets('remove keeps files; delete needs the typed name', (
    tester,
  ) async {
    final h = await Harness.create(tester, sample: true);
    await h.pump(tester);
    final info = File(p.join(h.samplePath, 'campaign.yaml'));
    await _menu(tester, 'Show in folder');
    expect(h.platform.shown, [h.samplePath]);
    await _menu(tester, 'Remove from dashboard');
    expect(find.text('No campaigns yet'), findsOneWidget);
    expect(info.existsSync(), isTrue);

    h.platform.folder = h.samplePath;
    await tester.tap(find.text('Open existing folder'));
    await settle(tester, until: () => h.app.campaign != null);
    await tester.tap(find.byTooltip('All campaigns'));
    await settle(tester, until: () => h.app.campaign == null);

    await _menu(tester, 'Delete files…');
    final button = find.widgetWithText(FilledButton, 'Delete files');
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    await tester.enterText(find.byType(TextField).last, 'The Salt Ledger');
    await settle(tester);
    await tester.tap(button);
    await settle(tester, until: () => !info.existsSync());
    expect(find.text('No campaigns yet'), findsOneWidget);
  });

  testWidgets('a folder that is not a campaign is explained', (tester) async {
    final h = await Harness.create(tester);
    await h.pump(tester);
    h.platform.folder = h.root.path;
    await tester.tap(find.text('Open existing folder'));
    await settle(tester);
    expect(find.textContaining('no campaign.yaml'), findsOneWidget);
  });
}
