// Redesign safety net: main screens must lay out without overflow from the
// smallest allowed window up to a large monitor.
import 'package:campaign_forge/domain/format/entity_ref.dart';
import 'package:campaign_forge/ui/campaign/campaign_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/ui_harness.dart';

void main() {
  for (final size in [
    const Size(960, 640),
    const Size(1280, 800),
    const Size(2560, 1440),
  ]) {
    testWidgets('screens hold together at ${size.width}x${size.height}', (
      tester,
    ) async {
      final h = await Harness.create(tester, sample: true);
      await h.pump(tester);
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      await settle(tester);
      expect(tester.takeException(), isNull, reason: 'dashboard');

      await h.openSample(tester);
      final c = h.app.campaign!;
      Future<void> check(String name) async {
        await settle(tester);
        final error = tester.takeException();
        expect(error, isNull, reason: '$name at $size: $error');
      }

      for (final (name, section) in <(String, Section)>[
        ('overview', const OverviewSection()),
        ('npc list', const TypeSection('npc')),
        ('location list', const TypeSection('location')),
        ('review', const ReviewSection()),
        ('stubs', const StubsSection()),
        ('trash', const TrashSection()),
        ('studio', const StudioSection()),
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
      await check('entry page');
    });
  }
}
