/// App root: themes, keyboard shortcuts, menu bar and the current screen.
library;

import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/app_settings.dart';
import '../campaign/campaign_page.dart';
import '../common/banners.dart';
import '../dashboard/dashboard_page.dart';
import '../dashboard/new_campaign_dialog.dart';
import '../theme/theme.dart';
import 'app_controller.dart';
import 'command_palette.dart';
import 'settings_dialog.dart';

/// The whole application below `runApp`.
class CampaignForgeApp extends StatefulWidget {
  /// Creates the app around its controller.
  const CampaignForgeApp({required this.app, super.key});

  /// State and actions.
  final AppController app;

  @override
  State<CampaignForgeApp> createState() => _CampaignForgeAppState();
}

class _CampaignForgeAppState extends State<CampaignForgeApp> {
  // Lets menu items and shortcuts open dialogs from above the Navigator.
  final _navigator = GlobalKey<NavigatorState>();
  final _searchFocus = FocusNode();
  late final AppLifecycleListener _lifecycle;
  bool _dialogOpen = false;

  AppController get _app => widget.app;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      // Catch up on files changed while the window was in the background.
      onResume: () =>
          unawaited(_app.campaign?.rescan() ?? _app.refreshDashboard()),
      // Save as soon as the window loses focus.
      onInactive: () => unawaited(_app.campaign?.draft?.flush()),
      onExitRequested: () async {
        if (!(await _app.campaign?.leaveEntry() ?? true)) {
          return AppExitResponse.cancel;
        }
        await _app.rememberOpenCampaign();
        return AppExitResponse.exit;
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  /// Opens one app-level dialog at a time, however often the key is pressed.
  Future<void> _dialog(Future<void> Function(BuildContext) show) async {
    final context = _navigator.currentState?.overlay?.context;
    if (context == null || _dialogOpen) return;
    _dialogOpen = true;
    await show(context);
    _dialogOpen = false;
  }

  void _openSettings() =>
      unawaited(_dialog((context) => showSettingsDialog(context, _app)));

  /// Flips between light and dark.
  void _toggleTheme() {
    final context = _navigator.currentContext;
    if (context == null) return;
    unawaited(
      _app.settings.toggleTheme(
        currentlyDark: Theme.of(context).brightness == Brightness.dark,
      ),
    );
  }

  void _newCampaign() {
    if (_app.campaign != null) return;
    unawaited(_dialog((context) => showNewCampaignDialog(context, _app)));
  }

  void _openFolder() {
    if (_app.campaign != null) return;
    unawaited(openExistingCampaign(_app));
  }

  void _palette() {
    final campaign = _app.campaign;
    if (campaign == null) {
      _searchFocus.requestFocus();
      return;
    }
    unawaited(
      _dialog(
        (context) => showCommandPalette(
          context,
          campaign,
          onToggleTheme: _toggleTheme,
          onClose: () => unawaited(_app.close()),
        ),
      ),
    );
  }

  void _playersView() => _app.campaign?.togglePlayersView();

  @override
  Widget build(BuildContext context) {
    final mac = defaultTargetPlatform == TargetPlatform.macOS;
    // Cmd on macOS, Ctrl elsewhere.
    SingleActivator key(LogicalKeyboardKey k, {bool shift = false}) =>
        SingleActivator(k, meta: mac, control: !mac, shift: shift);
    final commands = <(String, String, SingleActivator, VoidCallback)>[
      ('File', 'New campaign', key(LogicalKeyboardKey.keyN), _newCampaign),
      (
        'File',
        'Open campaign folder…',
        key(LogicalKeyboardKey.keyO),
        _openFolder,
      ),
      ('View', 'Search', key(LogicalKeyboardKey.keyK), _palette),
      (
        'View',
        'Players view',
        key(LogicalKeyboardKey.keyP, shift: true),
        _playersView,
      ),
      (
        'View',
        'Toggle theme',
        key(LogicalKeyboardKey.keyL, shift: true),
        _toggleTheme,
      ),
    ];
    final settingsKey = key(LogicalKeyboardKey.comma);

    final Widget app = ListenableBuilder(
      listenable: Listenable.merge([_app, _app.settings]),
      builder: (context, _) {
        final reduceMotion = View.of(context)
            .platformDispatcher
            .accessibilityFeatures
            .disableAnimations;
        final campaign = _app.campaign;
        return MaterialApp(
          title: 'Campaign Forge',
          debugShowCheckedModeBanner: false,
          navigatorKey: _navigator,
          theme: buildForgeTheme(Brightness.light),
          darkTheme: buildForgeTheme(Brightness.dark),
          themeMode: switch (_app.settings.settings.theme) {
            ThemeChoice.system => ThemeMode.system,
            ThemeChoice.light => ThemeMode.light,
            ThemeChoice.dark => ThemeMode.dark,
          },
          themeAnimationDuration: reduceMotion ? Duration.zero : forgeMotion,
          builder: (context, child) => Column(
            children: [
              if (_app.settings.problem case final problem?)
                NoticeBanner(
                  message: problem,
                  onAction: _app.settings.dismissProblem,
                ),
              Expanded(child: child ?? const SizedBox.shrink()),
            ],
          ),
          home: campaign == null
              ? DashboardPage(
                  app: _app,
                  onOpenSettings: _openSettings,
                  searchFocus: _searchFocus,
                )
              : CampaignPage(
                  campaign: campaign,
                  onBack: () => unawaited(_app.close()),
                  onPalette: _palette,
                  onOpenSettings: _openSettings,
                  searchFocus: _searchFocus,
                ),
        );
      },
    );

    // macOS shows these in its system menu bar; other systems only need keys.
    if (mac) {
      PlatformMenu menu(String label) => PlatformMenu(
        label: label,
        menus: [
          for (final (group, name, shortcut, run) in commands)
            if (group == label)
              PlatformMenuItem(
                label: name,
                shortcut: shortcut,
                onSelected: run,
              ),
          if (label == 'View')
            const PlatformProvidedMenuItem(
              type: PlatformProvidedMenuItemType.toggleFullScreen,
            ),
        ],
      );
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
                onSelected: _openSettings,
              ),
              const PlatformProvidedMenuItem(
                type: PlatformProvidedMenuItemType.hide,
              ),
              const PlatformProvidedMenuItem(
                type: PlatformProvidedMenuItemType.quit,
              ),
            ],
          ),
          menu('File'),
          menu('View'),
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
        settingsKey: _openSettings,
        for (final (_, _, shortcut, run) in commands) shortcut: run,
      },
      child: Focus(autofocus: true, child: app),
    );
  }
}
