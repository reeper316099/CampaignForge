/// App root: themes, keyboard shortcuts, menu bar and problem banner.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/app_settings.dart';
import '../dashboard/dashboard_page.dart';
import '../theme/theme.dart';
import 'settings_controller.dart';
import 'settings_dialog.dart';

/// The whole application below `runApp`.
class CampaignForgeApp extends StatefulWidget {
  /// Creates the app around loaded settings.
  const CampaignForgeApp({required this.controller, super.key});

  /// Live settings.
  final SettingsController controller;

  @override
  State<CampaignForgeApp> createState() => _CampaignForgeAppState();
}

class _CampaignForgeAppState extends State<CampaignForgeApp> {
  // Lets menu items and shortcuts open dialogs from above the Navigator.
  final _navigator = GlobalKey<NavigatorState>();
  bool _settingsOpen = false;

  /// Opens settings once, even if the shortcut is pressed repeatedly.
  Future<void> _openSettings() async {
    final context = _navigator.currentContext;
    if (context == null || _settingsOpen) return;
    _settingsOpen = true;
    await showSettingsDialog(context, widget.controller);
    _settingsOpen = false;
  }

  /// Flips between light and dark.
  void _toggleTheme() {
    final context = _navigator.currentContext;
    if (context == null) return;
    unawaited(
      widget.controller.toggleTheme(
        currentlyDark: Theme.of(context).brightness == Brightness.dark,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mac = defaultTargetPlatform == TargetPlatform.macOS;
    // Cmd on macOS, Ctrl elsewhere.
    SingleActivator key(LogicalKeyboardKey k, {bool shift = false}) =>
        SingleActivator(k, meta: mac, control: !mac, shift: shift);
    final settingsKey = key(LogicalKeyboardKey.comma);
    final themeKey = key(LogicalKeyboardKey.keyL, shift: true);

    final Widget app = ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final reduceMotion = View.of(context)
            .platformDispatcher
            .accessibilityFeatures
            .disableAnimations;
        return MaterialApp(
          title: 'Campaign Forge',
          debugShowCheckedModeBanner: false,
          navigatorKey: _navigator,
          theme: buildForgeTheme(Brightness.light),
          darkTheme: buildForgeTheme(Brightness.dark),
          themeMode: switch (widget.controller.settings.theme) {
            ThemeChoice.system => ThemeMode.system,
            ThemeChoice.light => ThemeMode.light,
            ThemeChoice.dark => ThemeMode.dark,
          },
          themeAnimationDuration: reduceMotion ? Duration.zero : forgeMotion,
          builder: (context, child) => Column(
            children: [
              if (widget.controller.problem case final problem?)
                MaterialBanner(
                  leading: const Icon(Icons.error_outline),
                  content: Text(problem),
                  actions: [
                    TextButton(
                      onPressed: widget.controller.dismissProblem,
                      child: const Text('Dismiss'),
                    ),
                  ],
                ),
              Expanded(child: child ?? const SizedBox.shrink()),
            ],
          ),
          home: DashboardPage(onOpenSettings: () => unawaited(_openSettings())),
        );
      },
    );

    // macOS shows these in its system menu bar; other systems only need keys.
    if (mac) {
      return PlatformMenuBar(
        menus: [
          PlatformMenu(
            label: 'Campaign Forge',
            menus: [
              const PlatformProvidedMenuItem(
                type: PlatformProvidedMenuItemType.about,
              ),
              PlatformMenuItem(
                label: 'Settings…',
                shortcut: settingsKey,
                onSelected: () => unawaited(_openSettings()),
              ),
              const PlatformProvidedMenuItem(
                type: PlatformProvidedMenuItemType.hide,
              ),
              const PlatformProvidedMenuItem(
                type: PlatformProvidedMenuItemType.quit,
              ),
            ],
          ),
          PlatformMenu(
            label: 'View',
            menus: [
              PlatformMenuItem(
                label: 'Toggle theme',
                shortcut: themeKey,
                onSelected: _toggleTheme,
              ),
              const PlatformProvidedMenuItem(
                type: PlatformProvidedMenuItemType.toggleFullScreen,
              ),
            ],
          ),
          const PlatformMenu(
            label: 'Window',
            menus: [
              PlatformProvidedMenuItem(
                type: PlatformProvidedMenuItemType.minimizeWindow,
              ),
              PlatformProvidedMenuItem(
                type: PlatformProvidedMenuItemType.zoomWindow,
              ),
            ],
          ),
        ],
        child: app,
      );
    }
    return CallbackShortcuts(
      bindings: {
        settingsKey: () => unawaited(_openSettings()),
        themeKey: _toggleTheme,
      },
      child: Focus(autofocus: true, child: app),
    );
  }
}
