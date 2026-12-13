/// Provenance and visibility labels. Always an icon and words, never color
/// alone.
library;

import 'package:material_ui/material_ui.dart';

import '../../domain/campaign/provenance.dart';
import '../kit/forge_badge.dart';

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

/// Who wrote it.
class ProvenanceBadge extends StatelessWidget {
  /// Creates the badge.
  const ProvenanceBadge(this.origin, {super.key});

  /// Effective origin.
  final Origin origin;

  @override
  Widget build(BuildContext context) {
    final tone = switch (origin) {
      Origin.human => BadgeTone.neutral,
      Origin.aiDraft => BadgeTone.warning,
      Origin.aiReviewed => BadgeTone.success,
      Origin.aiEdited => BadgeTone.info,
    };
    return ForgeBadge(
      label: originLabel(origin),
      icon: originIcon(origin),
      tone: tone,
    );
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
    return playersCanSee
        ? const ForgeBadge(
            label: 'Players',
            icon: Icons.visibility_outlined,
            tone: BadgeTone.accent,
          )
        : const ForgeBadge(label: 'DM only', icon: Icons.lock_outline);
  }
}
