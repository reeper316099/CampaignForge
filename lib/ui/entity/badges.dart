/// Provenance and visibility labels. Always an icon and words, never color
/// alone.
library;

import 'package:material_ui/material_ui.dart';

import '../../domain/campaign/provenance.dart';
import '../theme/tokens.dart';

/// Words for each origin.
String originLabel(Origin origin) => switch (origin) {
  Origin.human => 'Human',
  Origin.aiDraft => 'AI draft',
  Origin.aiReviewed => 'AI reviewed',
  Origin.aiEdited => 'AI edited',
};

/// Icon for each origin.
IconData originIcon(Origin origin) => switch (origin) {
  Origin.human => Icons.person_outline,
  Origin.aiDraft => Icons.auto_awesome,
  Origin.aiReviewed => Icons.verified_outlined,
  Origin.aiEdited => Icons.draw_outlined,
};

class _Badge extends StatelessWidget {
  const _Badge(this.icon, this.label, this.color);

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
    decoration: BoxDecoration(
      border: Border.all(color: color),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ),
      ],
    ),
  );
}

/// Who wrote it.
class ProvenanceBadge extends StatelessWidget {
  /// Creates the badge.
  const ProvenanceBadge(this.origin, {super.key});

  /// Effective origin.
  final Origin origin;

  @override
  Widget build(BuildContext context) {
    final t = ForgeTokens.of(context);
    final color = switch (origin) {
      Origin.human => t.textMuted,
      Origin.aiDraft => t.warning,
      Origin.aiReviewed => t.success,
      Origin.aiEdited => t.info,
    };
    return _Badge(originIcon(origin), originLabel(origin), color);
  }
}

/// Who may see it.
class VisibilityBadge extends StatelessWidget {
  /// Creates the badge.
  const VisibilityBadge({required this.playersCanSee, super.key});

  /// False means DM only.
  final bool playersCanSee;

  @override
  Widget build(BuildContext context) {
    final t = ForgeTokens.of(context);
    return playersCanSee
        ? _Badge(Icons.visibility_outlined, 'Players', t.accent)
        : _Badge(Icons.lock_outline, 'DM only', t.textMuted);
  }
}
