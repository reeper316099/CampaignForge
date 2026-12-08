/// The settings dialog.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/app_settings.dart';
import 'settings_controller.dart';

/// Opens the settings dialog.
Future<void> showSettingsDialog(
  BuildContext context,
  SettingsController controller,
) => showDialog<void>(
  context: context,
  builder: (context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => AlertDialog(
      title: const Text('Settings'),
      content: Column(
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
            selected: {controller.settings.theme},
            onSelectionChanged: (choice) =>
                unawaited(controller.setTheme(choice.first)),
          ),
        ],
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
