/// Holds the live settings and saves every change.
library;

import 'package:flutter/foundation.dart';

import '../../data/app_settings.dart';

/// A `ChangeNotifier` is an object widgets can listen to and rebuild from.
class SettingsController extends ChangeNotifier {
  /// Starts from already-loaded settings.
  SettingsController(this._store, this._settings, {String? warning})
    : _problem = warning;

  final SettingsStore _store;
  AppSettings _settings;
  String? _problem;
  int _saving = 0;

  /// True while a change is still being written to disk.
  bool get saving => _saving > 0;

  /// Current settings.
  AppSettings get settings => _settings;

  /// A message to show the user if loading or saving failed.
  String? get problem => _problem;

  /// Changes the theme choice.
  Future<void> setTheme(ThemeChoice theme) =>
      _apply(_settings.copyWith(theme: theme));

  /// Switches between light and dark, starting from what is on screen now.
  Future<void> toggleTheme({required bool currentlyDark}) =>
      setTheme(currentlyDark ? ThemeChoice.light : ThemeChoice.dark);

  /// Remembers where the window is.
  Future<void> setWindowBounds(WindowBounds bounds) =>
      _apply(_settings.copyWith(windowBounds: bounds));

  /// Chooses where new campaigns are created.
  Future<void> setCampaignsFolder(String folder) =>
      _apply(_settings.copyWith(campaignsFolder: folder));

  /// Sets the prompt size that triggers a warning in the AI Studio.
  Future<void> setPromptWarnChars(int chars) =>
      _apply(_settings.copyWith(promptWarnChars: chars));

  /// Switches a user-added pack on or off.
  Future<void> setPackEnabled(String id, {required bool enabled}) => _apply(
    _settings.copyWith(
      enabledPacks: {
        ..._settings.enabledPacks.where((p) => p != id),
        if (enabled) id,
      },
    ),
  );

  /// Hides the current problem message.
  void dismissProblem() {
    _problem = null;
    notifyListeners();
  }

  /// Updates the UI at once, then saves; a failed save is reported, not hidden.
  Future<void> _apply(AppSettings next) async {
    _settings = next;
    notifyListeners();
    _saving++;
    try {
      await _store.save(next);
    } on Exception catch (error) {
      _problem = 'Settings could not be saved: $error';
      notifyListeners();
    } finally {
      _saving--;
    }
  }
}
