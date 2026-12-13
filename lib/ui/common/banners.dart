/// Messages that stay until dismissed.
library;

import 'package:material_ui/material_ui.dart';

import '../kit/forge_badge.dart';
import '../theme/scale.dart';
import '../theme/tokens.dart';

/// A one-line message with a colored edge, an icon and an optional button.
///
/// The tone sets the color; the icon and words carry the meaning too.
class NoticeBanner extends StatelessWidget {
  /// Creates a banner.
  const NoticeBanner({
    required this.message,
    this.icon = Icons.error_outline,
    this.tone = BadgeTone.danger,
    this.actionLabel = 'Dismiss',
    this.onAction,
    super.key,
  });

  /// What happened.
  final String message;

  /// Symbol, so the meaning doesn't rest on color.
  final IconData icon;

  /// Color of the edge and icon.
  final BadgeTone tone;

  /// Button text.
  final String actionLabel;

  /// Button action; no button if null.
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final t = ForgeTokens.of(context);
    final color = toneColor(t, tone);
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(
          Space.lg,
          Space.sm,
          Space.sm,
          Space.sm,
        ),
        decoration: BoxDecoration(
          color: t.surface2,
          border: Border(
            left: BorderSide(color: color, width: 4),
            bottom: BorderSide(color: t.line),
          ),
        ),
        child: Row(
          children: [
            Icon(icon, color: color),
            const SizedBox(width: Space.md),
            Expanded(
              child: Text(
                message,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (onAction != null)
              TextButton(onPressed: onAction, child: Text(actionLabel)),
          ],
        ),
      ),
    );
  }
}
