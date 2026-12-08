/// Minimum window size, and remembering position between launches.
library;

import 'dart:async';
import 'dart:ui';

import 'package:nativeapi/nativeapi.dart' show DisplayManager;
import 'package:window_manager/window_manager.dart';

import '../../data/app_settings.dart';
import 'settings_controller.dart';

/// Smallest size the layouts are designed for.
const Size minimumWindowSize = Size(960, 640);

/// Returns the rectangle to restore, or null if the saved one is unusable
/// (too small, or its title bar would be off every screen).
Rect? restorableBounds(WindowBounds? saved, List<Rect> screens) {
  if (saved == null) return null;
  final rect = Rect.fromLTWH(saved.x, saved.y, saved.width, saved.height);
  if (!rect.isFinite ||
      rect.width < minimumWindowSize.width ||
      rect.height < minimumWindowSize.height) {
    return null;
  }
  // The user needs a grabbable strip of the title bar to move the window.
  final titleBar = Rect.fromLTWH(rect.left, rect.top, rect.width, 32);
  final reachable = screens.any((screen) {
    final visible = screen.intersect(titleBar);
    return visible.width >= 120 && visible.height >= 16;
  });
  return reachable ? rect : null;
}

/// Applies the window rules and saves changes as the user moves the window.
void setUpWindow(SettingsController controller) {
  final window =
      WindowManager.instance.getCurrent() ??
      WindowManager.instance.getAll().firstOrNull;
  if (window == null) return;

  window.title = 'Campaign Forge';
  window.minimumSize = minimumWindowSize.toNative();
  final screens = [
    for (final display in DisplayManager.instance.getAll())
      display.workArea.toRect(),
  ];
  final restored = restorableBounds(controller.settings.windowBounds, screens);
  if (restored != null) window.bounds = restored.toNative();

  Timer? pending;
  window.addListener((event) {
    if (event is! WindowMovedEvent && event is! WindowResizedEvent) return;
    // Wait for the drag to settle so we write once, not on every pixel.
    pending?.cancel();
    pending = Timer(const Duration(milliseconds: 500), () {
      if (window.isMaximized) return;
      final r = window.bounds.toRect();
      unawaited(
        controller.setWindowBounds((
          x: r.left,
          y: r.top,
          width: r.width,
          height: r.height,
        )),
      );
    });
  });
}
