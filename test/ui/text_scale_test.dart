// Every main screen at 150% and 200% text size: nothing may overflow or throw.
import 'package:campaign_forge/domain/format/entity_ref.dart';
import 'package:campaign_forge/ui/campaign/campaign_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/ui_harness.dart';

void main() {
  for (final scale in [1.5, 2.0]) {
    testWidgets('every screen holds together at ${scale * 100}% text', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final h = await Harness.create(tester, sample: true);
      await h.pump(tester);
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await h.openSample(tester);
      final c = h.app.campaign!;

      Future<void> check(String screen) async {
        await settle(tester);
        final error = tester.takeException();
        expect(error, isNull, reason: '$screen at $scale: $error');
      }

      for (final (name, section) in <(String, Section)>[
        ('overview', const OverviewSection()),
        ('npc list', const TypeSection('npc')),
        ('review', const ReviewSection()),
        ('stubs', const StubsSection()),
        ('trash', const TrashSection()),
        ('AI Studio', const StudioSection()),
      ]) {
        c.go(section);
        await check(name);
      }
      for (final tab in ['Import', 'History', 'Prompt']) {
        await tester.tap(find.text(tab).first);
        await check('studio $tab');
      }
      // ignore: unawaited_futures
      c.openEntry(const EntityRef('npc', 'marta-ironvale'));
      await check('entity page');
      await tester.tap(find.byTooltip('More'));
      await check('entity menu');
      await tester.tap(find.text('Export…'));
      await check('export dialog');
    });
  }
}
