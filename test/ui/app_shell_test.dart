import 'dart:async';
import 'dart:io';

import 'package:campaign_forge/data/app_settings.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/ui_harness.dart';

/// Brightness the visible page is drawn with.
Brightness _brightness(WidgetTester tester) =>
    Theme.of(tester.element(find.byType(Scaffold).first)).brightness;

/// Presses Ctrl (and Shift) with [key].
Future<void> ctrl(
  WidgetTester tester,
  LogicalKeyboardKey key, {
  bool shift = false,
}) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyEvent(key);
  if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await settle(tester);
}

void main() {
  testWidgets('choosing Dark in settings applies and saves it', (tester) async {
    final h = await Harness.create(tester, theme: ThemeChoice.light);
    await h.pump(tester);
    await tester.tap(find.byTooltip('Settings'));
    await settle(tester);
    await tester.tap(find.text('Dark'));
    await settle(tester);
    expect(_brightness(tester), Brightness.dark);
    expect(
      File('${h.root.path}/settings.json').readAsStringSync(),
      contains('"dark"'),
    );
  });

  testWidgets('keyboard shortcuts', (tester) async {
    final h = await Harness.create(tester, sample: true);
    await h.pump(tester);
    await ctrl(tester, LogicalKeyboardKey.keyL, shift: true);
    expect(_brightness(tester), Brightness.light);
    await ctrl(tester, LogicalKeyboardKey.keyN);
    expect(find.text('Game system'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    await h.openSample(tester);
    await ctrl(tester, LogicalKeyboardKey.keyP, shift: true);
    expect(h.app.campaign?.playersView, isTrue);
    await ctrl(tester, LogicalKeyboardKey.keyK);
    expect(find.text('Search entries and commands'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('a settings save that fails is shown', (tester) async {
    final h = await Harness.create(tester);
    await h.pump(tester);
    // A folder where the file should be makes the save fail.
    Directory('${h.root.path}/settings.json').createSync();
    unawaited(h.app.settings.setTheme(ThemeChoice.light));
    await settle(tester);
    expect(find.textContaining('could not be saved'), findsOneWidget);
    await tester.tap(find.text('Dismiss'));
    await settle(tester);
    expect(find.textContaining('could not be saved'), findsNothing);
  });

  testWidgets('large text does not overflow', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final h = await Harness.create(tester, sample: true);
    await h.pump(tester);
    expect(tester.takeException(), isNull);
    await h.openSample(tester);
    expect(tester.takeException(), isNull);
    // The sidebar scrolls at this size; bring the type into view.
    await tester.scrollUntilVisible(
      find.text('NPC').first,
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('NPC').first);
    await settle(tester);
    expect(tester.takeException(), isNull);
  });
}
