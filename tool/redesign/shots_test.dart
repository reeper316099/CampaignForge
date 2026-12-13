// Writes "before/after" screenshots of every main screen, in both themes, from
// the bundled demo campaign only (never real data).
//
// Not part of the normal suite. Run in the background:
//   SHOTS_DIR=scratch/redesign/before flutter test tool/redesign/shots_test.dart
// Real Roboto is loaded so letters are readable (the default test font draws
// blocks).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:campaign_forge/data/app_settings.dart';
import 'package:campaign_forge/domain/format/entity_ref.dart';
import 'package:campaign_forge/ui/campaign/campaign_controller.dart';
import 'package:campaign_forge/ui/kit/gallery.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../test/support/ui_harness.dart';

Future<void> _loadFonts() async {
  // The app's own fonts, with the weights declared in pubspec.yaml.
  for (final (family, files) in <(String, List<String>)>[
    (
      'Inter',
      [
        'inter/Inter-Regular.ttf',
        'inter/Inter-Italic.ttf',
        'inter/Inter-SemiBold.ttf',
        'inter/Inter-Bold.ttf',
      ],
    ),
    (
      'Fraunces',
      [
        'fraunces/Fraunces72pt-Regular.ttf',
        'fraunces/Fraunces72pt-Italic.ttf',
        'fraunces/Fraunces72pt-SemiBold.ttf',
      ],
    ),
  ]) {
    final loader = FontLoader(family);
    for (final f in files) {
      final data = File('assets/fonts/$f').readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(data)));
    }
    await loader.load();
  }
  // Icons: the font ships with the Flutter SDK (found via FLUTTER_ROOT).
  final root = Platform.environment['FLUTTER_ROOT'];
  final icons = File(
    '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (root != null && icons.existsSync()) {
    final iconLoader = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())));
    await iconLoader.load();
  }
}

void main() {
  final dir = Platform.environment['SHOTS_DIR'] ?? 'scratch/redesign/before';
  setUpAll(_loadFonts);

  for (final theme in [ThemeChoice.dark, ThemeChoice.light]) {
    testWidgets('screenshots ${theme.name}', (tester) async {
      final h = await Harness.create(tester, sample: true, theme: theme);
      await h.pump(tester);
      tester.view.physicalSize = const Size(1600, 1000);
      addTearDown(tester.view.reset);
      await settle(tester);

      Future<void> shot(String name) async {
        await settle(tester);
        final element = tester.element(find.byType(MaterialApp));
        await tester.runAsync(() async {
          final ui.Image image = await captureImage(element);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          final file = File('$dir/$name-${theme.name}.png')
            ..parent.createSync(recursive: true);
          file.writeAsBytesSync(bytes!.buffer.asUint8List());
        });
      }

      await shot('01-dashboard');
      await tester.tap(find.byTooltip('Settings'));
      await shot('02-settings');
      await tester.tap(find.text('About and licenses'));
      await shot('03-about');
      await tester.tap(find.byType(TextButton).last);
      await settle(tester);
      await tester.tapAt(const Offset(5, 5));
      await settle(tester);

      await h.openSample(tester);
      final c = h.app.campaign!;
      await shot('10-overview');
      for (final (name, section) in <(String, Section)>[
        ('11-npc-list', const TypeSection('npc')),
        ('12-location-list', const TypeSection('location')),
        ('13-review', const ReviewSection()),
        ('14-stubs', const StubsSection()),
        ('15-trash', const TrashSection()),
        ('16-studio-prompt', const StudioSection()),
      ]) {
        c.go(section);
        await shot(name);
      }
      await tester.tap(find.text('Import'));
      await shot('17-studio-import');
      await tester.tap(find.text('History'));
      await shot('18-studio-history');

      // ignore: unawaited_futures
      c.openEntry(const EntityRef('npc', 'marta-ironvale'));
      await shot('20-entry');
      await tester.tap(find.byTooltip('More'));
      await shot('21-entry-menu');
      await tester.tapAt(const Offset(5, 5));
      await settle(tester);

      c.togglePlayersView();
      await shot('30-players-view');
      c.togglePlayersView();
      await settle(tester);
      await tester.tap(find.byTooltip('Command palette'));
      await shot('31-command-palette');
    });
  }

  for (final dark in [true, false]) {
    testWidgets('gallery ${dark ? 'dark' : 'light'}', (tester) async {
      // Tall enough that the whole page is built and captured at once.
      tester.view
        ..physicalSize = const Size(1400, 4600)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(GalleryApp(startDark: dark));
      await tester.pump(const Duration(milliseconds: 500));
      final element = tester.element(find.byType(MaterialApp));
      await tester.runAsync(() async {
        final image = await captureImage(element);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        final file = File('$dir/gallery-${dark ? 'dark' : 'light'}.png')
          ..parent.createSync(recursive: true);
        file.writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    });
  }
}
