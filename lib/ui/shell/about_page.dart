/// The About page: version, the app's own license, the notice for third-party
/// material (including the SRD attribution) and Flutter's package licenses.
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// The version shown in About; a test keeps it in step with pubspec.yaml.
const String appVersion = '0.1.0';

/// Where the license and notice texts are bundled (the repo's own files).
const String licenseAsset = 'LICENSE';

/// See [licenseAsset].
const String noticeAsset = 'NOTICE.md';

/// Opens the About page.
Future<void> showAboutPage(BuildContext context) => showDialog<void>(
  context: context,
  builder: (context) => const _AboutDialog(),
);

class _AboutDialog extends StatelessWidget {
  const _AboutDialog();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return AlertDialog(
      title: const Text('About Campaign Forge'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Version $appVersion', style: text.titleSmall),
              const SizedBox(height: 8),
              const Text(
                'A local-first campaign notebook. It makes no network '
                'connections and contains no AI: you copy a prompt to the '
                'chatbot of your choice and paste its reply back.',
              ),
              const SizedBox(height: 16),
              const _Document(title: 'License (MIT)', asset: licenseAsset),
              const _Document(
                title: 'Notice: SRD 5.2.1 and other material',
                asset: noticeAsset,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => showLicensePage(
            context: context,
            applicationName: 'Campaign Forge',
            applicationVersion: appVersion,
          ),
          child: const Text('Open-source packages'),
        ),
        TextButton(
          autofocus: true,
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
}

/// A collapsible bundled text file.
class _Document extends StatelessWidget {
  const _Document({required this.title, required this.asset});

  final String title;
  final String asset;

  @override
  Widget build(BuildContext context) => ExpansionTile(
    title: Text(title),
    tilePadding: EdgeInsets.zero,
    childrenPadding: const EdgeInsets.only(bottom: 8),
    expandedCrossAxisAlignment: CrossAxisAlignment.start,
    children: [
      FutureBuilder<String>(
        future: rootBundle.loadString(asset),
        builder: (context, snapshot) => SelectableText(
          snapshot.data ?? (snapshot.hasError ? 'Could not load $asset.' : ''),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
    ],
  );
}
