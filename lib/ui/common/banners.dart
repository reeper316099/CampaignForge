/// Messages that stay until dismissed.
library;

import 'package:material_ui/material_ui.dart';

/// A one-line warning with an optional button.
class NoticeBanner extends StatelessWidget {
  /// Creates a banner.
  const NoticeBanner({
    required this.message,
    this.icon = Icons.error_outline,
    this.actionLabel = 'Dismiss',
    this.onAction,
    super.key,
  });

  /// What happened.
  final String message;

  /// Symbol, so the meaning doesn't rest on color.
  final IconData icon;

  /// Button text.
  final String actionLabel;

  /// Button action; no button if null.
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: MaterialBanner(
      leading: Icon(icon),
      content: Text(message, maxLines: 4, overflow: TextOverflow.ellipsis),
      actions: [
        if (onAction == null)
          const SizedBox.shrink()
        else
          TextButton(onPressed: onAction, child: Text(actionLabel)),
      ],
    ),
  );
}
