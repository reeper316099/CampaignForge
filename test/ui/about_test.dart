import 'dart:io';

import 'package:campaign_forge/ui/shell/about_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/ui_harness.dart';

void main() {
  test('the version shown in About matches pubspec.yaml', () {
    final line = File('pubspec.yaml')
        .readAsLinesSync()
        .firstWhere((l) => l.startsWith('version:'));
    expect(line.split(':')[1].trim().split('+').first, appVersion);
  });

  testWidgets('About shows the MIT license, the SRD notice and the packages '
      'button', (tester) async {
    final h = await Harness.create(tester);
    await h.pump(tester);
    await tester.tap(find.byTooltip('Settings'));
    await settle(tester);
    await tester.tap(find.text('About and licenses'));
    await settle(tester);
    expect(find.text('Version $appVersion'), findsOneWidget);
    await tester.tap(find.text('License (MIT)'));
    await settle(tester);
    expect(find.textContaining('Permission is hereby granted'), findsOneWidget);
    final notice = find.text('Notice: SRD 5.2.1 and other material');
    await tester.ensureVisible(notice);
    await tester.tap(notice);
    await settle(tester);
    expect(
      find.textContaining('System Reference Document 5.2.1'),
      findsWidgets,
    );
    await tester.tap(find.text('Open-source packages'));
    await settle(tester);
    expect(find.byType(LicensePage), findsOneWidget);
  });
}
