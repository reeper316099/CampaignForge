// Redesign safety net: every destination, dialog and action that exists today
// must stay reachable, wherever the redesign moves it. Finders use visible
// labels and tooltips (what a user sees), never widget types or positions.
import 'package:campaign_forge/domain/format/entity_ref.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/ui_harness.dart';

void main() {
  testWidgets('dashboard: every control is reachable', (tester) async {
    final h = await Harness.create(tester, sample: true);
    await h.pump(tester);
    expect(find.text('Search campaigns'), findsWidgets);
    expect(find.text('Recent'), findsOneWidget);
    expect(find.text('Name'), findsOneWidget);
    expect(find.text('New campaign'), findsWidgets);
    expect(find.byTooltip('Open existing folder'), findsOneWidget);
    expect(find.byTooltip('Settings'), findsOneWidget);
    expect(find.text('The Salt Ledger'), findsOneWidget);
    expect(find.byTooltip('Actions for The Salt Ledger'), findsOneWidget);

    await tester.tap(find.text('Name'));
    await settle(tester);
    await tester.tap(find.text('Recent'));
    await settle(tester);
  });

  testWidgets('settings, game systems and about open from the dashboard', (
    tester,
  ) async {
    final h = await Harness.create(tester, sample: true);
    await h.pump(tester);
    await tester.tap(find.byTooltip('Settings'));
    await settle(tester);
    for (final label in [
      'Theme',
      'System',
      'Light',
      'Dark',
      'Folder for new campaigns',
      'Change…',
      'Game systems',
      'About and licenses',
    ]) {
      expect(find.text(label), findsWidgets, reason: label);
    }
    await tester.tap(find.text('Game systems'));
    await settle(tester);
    expect(find.text('Game systems'), findsWidgets);
    await tester.tap(find.text('Close').last);
    await settle(tester);
    await tester.tap(find.text('About and licenses'));
    await settle(tester);
    expect(find.textContaining('Notice'), findsWidgets);
    expect(find.textContaining('License'), findsWidgets);
  });

  testWidgets('campaign: every section and type is reachable', (tester) async {
    final h = await Harness.create(tester, sample: true);
    await h.pump(tester);
    // Tall enough that the whole rail is on screen (it scrolls below ~800 px).
    tester.view.physicalSize = const Size(1280, 1000);
    await h.openSample(tester);
    final c = h.app.campaign!;

    // Top bar actions.
    expect(find.byTooltip('All campaigns'), findsOneWidget);
    expect(find.byTooltip('Command palette'), findsOneWidget);
    expect(find.text('Players view'), findsWidgets);
    expect(find.byTooltip('Settings'), findsOneWidget);

    // Rail sections by label.
    for (final label in [
      'Overview',
      'Stubs',
      'Trash',
      'AI Studio',
      'Review',
    ]) {
      await tester.tap(find.widgetWithText(ListTile, label).first);
      await settle(tester);
      expect(tester.takeException(), isNull, reason: label);
    }
    // Every entry type in the pack has a destination that opens its list.
    for (final type in c.repo.pack.types) {
      await tester.tap(find.widgetWithText(ListTile, type.label).first);
      await settle(tester);
      expect(
        find.textContaining(type.label),
        findsWidgets,
        reason: '${type.label} list',
      );
    }
  });

  testWidgets('AI Studio: every tab is reachable', (tester) async {
    final h = await Harness.create(tester, sample: true);
    await h.pump(tester);
    await h.openSample(tester);
    await tester.tap(find.widgetWithText(ListTile, 'AI Studio').first);
    await settle(tester);
    for (final tab in ['Prompt', 'Import', 'History']) {
      await tester.tap(find.text(tab).first);
      await settle(tester);
      expect(tester.takeException(), isNull, reason: tab);
    }
    await tester.tap(find.text('Import'));
    await settle(tester);
    for (final label in [
      'Check pasted reply',
      'Choose .md or text file…',
      'Choose zip…',
      'Choose folder…',
    ]) {
      expect(find.text(label), findsWidgets, reason: label);
    }
  });

  testWidgets('entry page: actions, menu and side panel are reachable', (
    tester,
  ) async {
    final h = await Harness.create(tester, sample: true);
    await h.pump(tester);
    tester.view.physicalSize = const Size(1600, 1300);
    await h.openSample(tester);
    // Not awaited: its work only moves while `settle` runs.
    // ignore: unawaited_futures
    h.app.campaign!.openEntry(const EntityRef('npc', 'marta-ironvale'));
    await settle(tester);
    expect(find.text('Marta Ironvale'), findsWidgets);
    expect(find.byTooltip('Back to the list'), findsWidgets);
    expect(find.byTooltip('Who can see this entry'), findsOneWidget);
    expect(find.text('Details'), findsWidgets);
    expect(find.text('Tag'), findsWidgets);
    expect(find.text('Add image'), findsOneWidget);
    expect(find.text('Paste image'), findsOneWidget);
    expect(find.text('Copy prompt'), findsWidgets);
    // "Create stub" needs a dangling link; map_test.dart covers it.
    expect(find.text('Linked from'), findsOneWidget);

    await tester.tap(find.byTooltip('More'));
    await settle(tester);
    for (final item in ['Export…', 'Change id…', 'Move to trash']) {
      expect(find.text(item), findsOneWidget, reason: item);
    }
  });

  testWidgets('command palette opens from the top bar and jumps', (
    tester,
  ) async {
    final h = await Harness.create(tester, sample: true);
    await h.pump(tester);
    await h.openSample(tester);
    await tester.tap(find.byTooltip('Command palette'));
    await settle(tester);
    expect(find.byType(TextField), findsWidgets);
    await tester.enterText(find.byType(TextField).last, 'marta');
    await settle(tester);
    expect(find.textContaining('Marta'), findsWidgets);
  });
}
