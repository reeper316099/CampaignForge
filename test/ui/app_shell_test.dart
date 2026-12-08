import 'dart:io';

import 'package:campaign_forge/data/app_settings.dart';
import 'package:campaign_forge/ui/shell/app_shell.dart';
import 'package:campaign_forge/ui/shell/settings_controller.dart';
import 'package:campaign_forge/ui/shell/window_setup.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Records saves in memory; widget tests can't await real file IO easily.
class _MemoryStore implements SettingsStore {
  final saved = <AppSettings>[];
  bool fail = false;

  @override
  File get file => File('unused');

  @override
  Future<({AppSettings settings, String? warning})> load() async =>
      (settings: const AppSettings(), warning: null);

  @override
  Future<void> save(AppSettings settings) async {
    if (fail) throw const FileSystemException('disk full');
    saved.add(settings);
  }
}

void main() {
  late _MemoryStore store;
  late SettingsController controller;

  setUp(() {
    store = _MemoryStore();
    controller = SettingsController(store, const AppSettings());
  });

  /// Pumps the app at the minimum window size.
  Future<void> pumpApp(WidgetTester tester) async {
    tester.view
      ..physicalSize = minimumWindowSize
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(CampaignForgeApp(controller: controller));
  }

  /// Brightness the visible page is drawn with.
  Brightness brightness(WidgetTester tester) =>
      Theme.of(tester.element(find.byType(Scaffold))).brightness;

  testWidgets('shows the empty dashboard with the three steps', (tester) async {
    await pumpApp(tester);
    expect(find.text('No campaigns yet'), findsOneWidget);
    expect(find.textContaining('1. Generate'), findsOneWidget);
    expect(find.textContaining('3. Review'), findsOneWidget);
  });

  testWidgets('choosing Dark in settings applies and saves it', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(brightness(tester), Brightness.dark);
    expect(store.saved.single.theme, ThemeChoice.dark);
  });

  testWidgets('Ctrl+Shift+L toggles the theme', (tester) async {
    await pumpApp(tester);
    final before = brightness(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(brightness(tester), isNot(before));
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('a failed save is shown and can be dismissed', (tester) async {
    await pumpApp(tester);
    store.fail = true;
    await controller.setTheme(ThemeChoice.light);
    await tester.pumpAndSettle();
    expect(find.textContaining('could not be saved'), findsOneWidget);
    await tester.tap(find.text('Dismiss'));
    await tester.pumpAndSettle();
    expect(find.textContaining('could not be saved'), findsNothing);
  });

  testWidgets('large text does not overflow', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpApp(tester);
    expect(tester.takeException(), isNull);
  });
}
