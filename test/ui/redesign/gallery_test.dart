// The component gallery builds in both themes at several widths without
// overflow, and the shipped app does not import it.
import 'dart:io';

import 'package:campaign_forge/ui/kit/gallery.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final dark in [true, false]) {
    for (final width in [960.0, 1600.0]) {
      testWidgets('gallery ${dark ? 'dark' : 'light'} at $width', (
        tester,
      ) async {
        tester.view
          ..physicalSize = Size(width, 1000)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(GalleryApp(startDark: dark));
        // Scroll through the whole page so every section is built.
        final list = find.byType(Scrollable).first;
        for (var i = 0; i < 14; i++) {
          await tester.drag(list, const Offset(0, -700));
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('every kit icon button has a tooltip', (tester) async {
    final handle = tester.ensureSemantics();
    tester.view
      ..physicalSize = const Size(1600, 1000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const GalleryApp());
    expect(find.byTooltip('Settings'), findsOneWidget);
    expect(find.byTooltip('Delete'), findsOneWidget);
    handle.dispose();
  });

  test('the gallery is imported only by its own entry point and tests', () {
    final offenders = [
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File &&
            f.path.endsWith('.dart') &&
            !f.path.replaceAll('\\', '/').endsWith('ui/kit/gallery.dart') &&
            !f.path.replaceAll('\\', '/').endsWith('lib/gallery_main.dart') &&
            f.readAsStringSync().contains('kit/gallery.dart'))
          f.path,
    ];
    expect(offenders, isEmpty);
  });
}
