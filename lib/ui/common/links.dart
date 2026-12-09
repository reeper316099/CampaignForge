/// Opening a web link: only three kinds, and always shown in full first.
library;

import 'package:material_ui/material_ui.dart';

import '../shell/platform_services.dart';
import 'dialogs.dart';

/// The link if its scheme is allowed, otherwise null.
Uri? allowedLink(String href) {
  final uri = Uri.tryParse(href.trim());
  return uri != null && const {'http', 'https', 'mailto'}.contains(uri.scheme)
      ? uri
      : null;
}

/// Shows the whole address and opens it only if the user agrees.
Future<void> confirmAndOpen(
  BuildContext context,
  PlatformServices platform,
  String href,
) async {
  final uri = allowedLink(href);
  if (uri == null) {
    await askConfirm(
      context,
      title: 'Link not opened',
      message: 'Only web and email links can be opened:\n\n$href',
      confirm: 'OK',
    );
    return;
  }
  final yes = await askConfirm(
    context,
    title: 'Open this link?',
    message:
        '$uri\n\nLinks written by an AI can go anywhere, so check the address.',
    confirm: 'Open',
  );
  if (yes) await platform.openLink(uri);
}
