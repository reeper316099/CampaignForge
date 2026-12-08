/// Startup: block the network, load settings, show the app, set up the window.
library;

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'data/app_settings.dart';
import 'data/network_block.dart';
import 'ui/shell/app_shell.dart';
import 'ui/shell/settings_controller.dart';
import 'ui/shell/window_setup.dart';

/// App entry point.
Future<void> main() async {
  // First line on purpose: nothing may run before the network is refused.
  installNetworkBlock();
  WidgetsFlutterBinding.ensureInitialized();

  final store = SettingsStore(await getApplicationSupportDirectory());
  final loaded = await store.load();
  final controller = SettingsController(
    store,
    loaded.settings,
    warning: loaded.warning,
  );

  runApp(CampaignForgeApp(controller: controller));
  // The native window is only guaranteed to exist after the first frame.
  WidgetsBinding.instance.addPostFrameCallback((_) => setUpWindow(controller));
}
