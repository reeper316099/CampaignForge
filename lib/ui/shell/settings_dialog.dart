/// Settings, installed packs and About.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/app_settings.dart';
import '../../data/pack_source.dart';
import '../common/dialogs.dart';
import 'app_controller.dart';

/// The version shown in About; keep in step with pubspec.yaml.
const String appVersion = '0.1.0';

/// Opens the settings dialog.
Future<void> showSettingsDialog(BuildContext context, AppController app) =>
    showDialog<void>(
      context: context,
      builder: (context) => ListenableBuilder(
        listenable: app.settings,
        builder: (context, _) => AlertDialog(
          title: const Text('Settings'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Theme'),
                  const SizedBox(height: 8),
                  SegmentedButton<ThemeChoice>(
                    segments: const [
                      ButtonSegment(
                        value: ThemeChoice.system,
                        icon: Icon(Icons.computer),
                        label: Text('System'),
                      ),
                      ButtonSegment(
                        value: ThemeChoice.light,
                        icon: Icon(Icons.light_mode),
                        label: Text('Light'),
                      ),
                      ButtonSegment(
                        value: ThemeChoice.dark,
                        icon: Icon(Icons.dark_mode),
                        label: Text('Dark'),
                      ),
                    ],
                    selected: {app.settings.settings.theme},
                    onSelectionChanged: (choice) =>
                        unawaited(app.settings.setTheme(choice.first)),
                  ),
                  const SizedBox(height: 16),
                  const Text('Folder for new campaigns'),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          app.campaignsFolder,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      TextButton(
                        onPressed: () async {
                          final folder = await app.platform.pickFolder(
                            confirmLabel: 'Use folder',
                          );
                          if (folder != null) {
                            await app.settings.setCampaignsFolder(folder);
                          }
                        },
                        child: const Text('Change…'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      TextButton.icon(
                        icon: const Icon(Icons.extension_outlined),
                        label: const Text('Game systems'),
                        onPressed: () => unawaited(_showPacks(context, app)),
                      ),
                      TextButton.icon(
                        icon: const Icon(Icons.info_outline),
                        label: const Text('About and licenses'),
                        onPressed: () => showAboutDialog(
                          context: context,
                          applicationName: 'Campaign Forge',
                          applicationVersion: appVersion,
                          children: const [
                            Text(
                              'A local-first campaign notebook. It makes no '
                              'network connections and contains no AI.',
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              autofocus: true,
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close'),
            ),
          ],
        ),
      ),
    );

/// Lists packs. A user-added pack stays off until its contents are accepted.
Future<void> _showPacks(BuildContext context, AppController app) =>
    showDialog<void>(
      context: context,
      builder: (context) => ListenableBuilder(
        listenable: app.settings,
        builder: (context, _) => AlertDialog(
          title: const Text('Game systems'),
          content: SizedBox(
            width: 520,
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final info in app.packs) _packTile(context, app, info),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close'),
            ),
          ],
        ),
      ),
    );

Widget _packTile(BuildContext context, AppController app, PackInfo info) {
  final pack = info.pack;
  final source = info.builtIn ? 'Built in' : 'Added by you';
  if (pack == null) {
    return ListTile(
      leading: const Icon(Icons.error_outline),
      title: Text(info.folder),
      subtitle: Text('$source · Invalid: ${info.problems.take(3).join('; ')}'),
    );
  }
  final enabled =
      info.builtIn || app.settings.settings.enabledPacks.contains(pack.id);
  return ListTile(
    leading: Icon(enabled ? Icons.check_circle_outline : Icons.block),
    title: Text(pack.name),
    subtitle: Text(
      '$source · version ${pack.version} · ${enabled ? 'In use' : 'Off'}'
      '${info.problems.isEmpty ? '' : ' · ${info.problems.length} warning(s)'}',
    ),
    trailing: info.builtIn
        ? null
        : TextButton(
            onPressed: () async {
              if (enabled) {
                await app.settings.setPackEnabled(pack.id, enabled: false);
                return;
              }
              final sure = await askConfirm(
                context,
                title: 'Use "${pack.name}"?',
                message:
                    'It defines these types:\n'
                    '${pack.types.map((t) => '• ${t.label} (${t.fields.length} fields)').join('\n')}\n\n'
                    'License given by the pack: ${pack.license}',
                confirm: 'Use this system',
              );
              if (sure) {
                await app.settings.setPackEnabled(pack.id, enabled: true);
              }
            },
            child: Text(enabled ? 'Turn off' : 'Review and use…'),
          ),
  );
}
