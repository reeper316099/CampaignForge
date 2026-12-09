// Pictures of key screens, compared pixel by pixel. Rendering differs between
// operating systems, so these run on macOS only (locally and in CI). The test
// font draws letters as blocks; layout and color are what is checked.
//
// Update after an intended change: flutter test --update-goldens test/ui
import 'dart:io';
import 'dart:typed_data';

import 'package:campaign_forge/data/app_settings.dart';
import 'package:campaign_forge/domain/format/entity_ref.dart';
import 'package:campaign_forge/ui/campaign/campaign_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/ui_harness.dart';

/// The share of pixels allowed to differ. Edge smoothing varies a little
/// between macOS versions (up to 0.014% seen on CI); real layout changes are far
/// larger.
const double _tolerance = 0.0005;

class _TolerantComparator extends LocalFileComparator {
  _TolerantComparator(super.testFile);

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final result = await GoldenFileComparator.compareLists(
      imageBytes,
      await getGoldenBytes(golden),
    );
    if (result.passed || result.diffPercent <= _tolerance) {
      result.dispose();
      return true;
    }
    final message = await generateFailureOutput(result, golden, basedir);
    result.dispose();
    throw FlutterError(message);
  }
}

void main() {
  setUpAll(() {
    final base = (goldenFileComparator as LocalFileComparator).basedir;
    goldenFileComparator = _TolerantComparator(
      base.resolve('golden_test.dart'),
    );
  });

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

    testWidgets('stat block ${theme.name}', (tester) async {
      final h = await Harness.create(tester, theme: theme);
      h.addCreatureCampaign();
      await h.pump(tester);
      await tester.tap(find.text('Five'));
      await settle(tester, until: () => h.app.campaign != null);
      // Not awaited: its work only moves while `settle` runs.
      // ignore: unawaited_futures
      h.app.campaign!.openEntry(const EntityRef('creature', 'tide-hound'));
      await settle(tester);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/stat_block_${theme.name}.png'),
      );
    }, skip: !Platform.isMacOS);

    testWidgets('import report ${theme.name}', (tester) async {
      final h = await Harness.create(tester, sample: true, theme: theme);
      await h.pump(tester);
      tester.view.physicalSize = const Size(1600, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await h.openSample(tester);
      h.app.campaign!.go(const StudioSection());
      await settle(tester);
      await tester.tap(find.text('Import'));
      await settle(tester);
      await tester.enterText(
        find.byType(TextField).first,
        File('test/fixtures/ai-responses/bad.txt').readAsStringSync(),
      );
      await tester.pump();
      await tester.tap(find.text('Check pasted reply'));
      await settle(tester);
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
      await tester.pump(const Duration(milliseconds: 600));
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/import_report_${theme.name}.png'),
      );
    }, skip: !Platform.isMacOS);
  }
}
