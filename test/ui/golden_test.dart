// Pictures of key screens, compared pixel by pixel. Rendering differs between
// operating systems, so these run on macOS only (locally and in CI). The test
// font draws letters as blocks; layout and color are what is checked.
//
// Update after an intended change: flutter test --update-goldens test/ui
import 'dart:io';

import 'package:campaign_forge/data/app_settings.dart';
import 'package:campaign_forge/ui/campaign/campaign_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/ui_harness.dart';

void main() {
  for (final theme in [ThemeChoice.dark, ThemeChoice.light]) {
    testWidgets('dashboard ${theme.name}', (tester) async {
      final h = await Harness.create(tester, sample: true, theme: theme);
      await h.pump(tester);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/dashboard_${theme.name}.png'),
      );
    }, skip: !Platform.isMacOS);

    testWidgets('entity cards ${theme.name}', (tester) async {
      final h = await Harness.create(tester, sample: true, theme: theme);
      await h.pump(tester);
      await h.openSample(tester);
      h.app.campaign!.go(const TypeSection('npc'));
      await settle(tester);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/entity_cards_${theme.name}.png'),
      );
    }, skip: !Platform.isMacOS);
  }
}
