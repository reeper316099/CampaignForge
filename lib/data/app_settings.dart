/// The app's own settings (not campaign data), stored as `settings.json`.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'atomic_write.dart';

/// Which theme the user picked.
enum ThemeChoice {
  /// Follow the operating system.
  system,

  /// Always light.
  light,

  /// Always dark.
  dark,
}

/// Last window position and size, in logical pixels.
typedef WindowBounds = ({double x, double y, double width, double height});

/// Immutable settings value.
class AppSettings {
  /// Creates settings; the defaults are what a first launch uses.
  const AppSettings({
    this.theme = ThemeChoice.system,
    this.windowBounds,
    this.campaignsFolder,
    this.enabledPacks = const {},
    this.promptWarnChars = 60000,
  });

  /// Reads settings from decoded JSON, ignoring anything with the wrong shape.
  factory AppSettings.fromJson(Map<String, Object?> json) {
    final bounds = json['window'];
    WindowBounds? parsed;
    if (bounds case {
      'x': final num x,
      'y': final num y,
      'width': final num width,
      'height': final num height,
    }) {
      parsed = (
        x: x.toDouble(),
        y: y.toDouble(),
        width: width.toDouble(),
        height: height.toDouble(),
      );
    }
    return AppSettings(
      theme:
          ThemeChoice.values.asNameMap()[json['theme']] ?? ThemeChoice.system,
      windowBounds: parsed,
      campaignsFolder: switch (json['campaignsFolder']) {
        final String s when s.isNotEmpty => s,
        _ => null,
      },
      enabledPacks: switch (json['enabledPacks']) {
        final List<Object?> l => l.whereType<String>().toSet(),
        _ => const {},
      },
      promptWarnChars: switch (json['promptWarnChars']) {
        final int n when n >= 1000 && n <= 10000000 => n,
        _ => 60000,
      },
    );
  }

  /// Chosen theme.
  final ThemeChoice theme;

  /// Saved window rectangle, or null before the first save.
  final WindowBounds? windowBounds;

  /// Where new campaigns go; null means the default folder in Documents.
  final String? campaignsFolder;

  /// User-added packs the user has looked at and switched on.
  final Set<String> enabledPacks;

  /// The prompt size above which the AI Studio warns.
  final int promptWarnChars;

  /// Returns a copy with the given values replaced.
  AppSettings copyWith({
    ThemeChoice? theme,
    WindowBounds? windowBounds,
    String? campaignsFolder,
    Set<String>? enabledPacks,
    int? promptWarnChars,
  }) => AppSettings(
    theme: theme ?? this.theme,
    windowBounds: windowBounds ?? this.windowBounds,
    campaignsFolder: campaignsFolder ?? this.campaignsFolder,
    enabledPacks: enabledPacks ?? this.enabledPacks,
    promptWarnChars: promptWarnChars ?? this.promptWarnChars,
  );

  /// Converts to JSON-ready data.
  Map<String, Object?> toJson() => {
    'theme': theme.name,
    'campaignsFolder': ?campaignsFolder,
    if (enabledPacks.isNotEmpty) 'enabledPacks': enabledPacks.toList()..sort(),
    if (promptWarnChars != 60000) 'promptWarnChars': promptWarnChars,
    if (windowBounds case final b?)
      'window': {'x': b.x, 'y': b.y, 'width': b.width, 'height': b.height},
  };
}

/// Loads and saves [AppSettings] in one folder.
class SettingsStore {
  /// Uses `settings.json` inside [directory].
  SettingsStore(Directory directory)
    : file = File(p.join(directory.path, 'settings.json'));

  /// The settings file.
  final File file;

  Future<void> _queue = Future.value();

  /// Reads settings. A damaged file is set aside (not destroyed) and a warning
  /// explains why defaults are in use.
  Future<({AppSettings settings, String? warning})> load() async {
    if (!await file.exists()) {
      return (settings: const AppSettings(), warning: null);
    }
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map<String, Object?>) {
        return (settings: AppSettings.fromJson(decoded), warning: null);
      }
      throw const FormatException('not a JSON object');
    } on FormatException {
      final aside = '${file.path}.damaged';
      await file.copy(aside);
      return (
        settings: const AppSettings(),
        warning:
            'Settings were unreadable, so defaults are in use. '
            'The old file was copied to $aside.',
      );
    }
  }

  /// Saves settings. Calls are queued so two saves never race each other.
  Future<void> save(AppSettings settings) {
    final text =
        '${const JsonEncoder.withIndent('  ').convert(settings.toJson())}\n';
    final result = _queue.then((_) => atomicWriteString(file, text));
    // A failed save must not block the ones after it.
    _queue = result.catchError((Object _) {});
    return result;
  }
}
