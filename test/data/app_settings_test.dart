import 'dart:io';

import 'package:campaign_forge/data/app_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  late SettingsStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('cf_settings');
    store = SettingsStore(dir);
  });
  tearDown(() => dir.delete(recursive: true));

  test('a first launch uses defaults without a warning', () async {
    final loaded = await store.load();
    expect(loaded.settings.theme, ThemeChoice.system);
    expect(loaded.settings.windowBounds, isNull);
    expect(loaded.warning, isNull);
  });

  test('theme and window bounds survive a save and load', () async {
    const bounds = (x: 10.0, y: 20.0, width: 1200.0, height: 800.0);
    await store.save(
      const AppSettings(theme: ThemeChoice.dark, windowBounds: bounds),
    );
    final loaded = await store.load();
    expect(loaded.settings.theme, ThemeChoice.dark);
    expect(loaded.settings.windowBounds, bounds);
  });

  test('a damaged file is kept aside and reported', () async {
    await store.file.writeAsString('{ not json');
    final loaded = await store.load();
    expect(loaded.settings.theme, ThemeChoice.system);
    expect(loaded.warning, contains('.damaged'));
    expect(
      await File('${store.file.path}.damaged').readAsString(),
      '{ not json',
    );
  });

  test('wrong value types fall back to defaults', () {
    final settings = AppSettings.fromJson({
      'theme': 7,
      'window': {'x': 'left'},
    });
    expect(settings.theme, ThemeChoice.system);
    expect(settings.windowBounds, isNull);
  });

  test('overlapping saves finish in order', () async {
    await Future.wait([
      for (final theme in [ThemeChoice.light, ThemeChoice.dark])
        store.save(AppSettings(theme: theme)),
    ]);
    expect((await store.load()).settings.theme, ThemeChoice.dark);
  });
}
