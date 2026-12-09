/// Startup: block the network, load settings, show the app, set up the window.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'data/app_settings.dart';
import 'data/campaign_library.dart';
import 'data/network_block.dart';
import 'data/pack_source.dart';
import 'ui/shell/app_controller.dart';
import 'ui/shell/app_shell.dart';
import 'ui/shell/settings_controller.dart';
import 'ui/shell/window_setup.dart';

/// App entry point.
Future<void> main() async {
  // First line on purpose: nothing may run before the network is refused.
  installNetworkBlock();
  WidgetsFlutterBinding.ensureInitialized();

  final support = await getApplicationSupportDirectory();
  final documents = await getApplicationDocumentsDirectory();
  final store = SettingsStore(support);
  final loaded = await store.load();
  final controller = SettingsController(
    store,
    loaded.settings,
    warning: loaded.warning,
  );

  final app = AppController(
    settings: controller,
    library: CampaignLibrary(support),
    loadPacks: () =>
        loadAllPacks(rootBundle, Directory(p.join(support.path, 'packs'))),
    defaultFolder: p.join(documents.path, 'Campaign Forge'),
  );
  unawaited(app.start());

  runApp(CampaignForgeApp(app: app));
  // The native window is only guaranteed to exist after the first frame.
  WidgetsBinding.instance.addPostFrameCallback((_) => setUpWindow(controller));
}
