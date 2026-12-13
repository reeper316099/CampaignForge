/// Small labels: status, provenance, visibility. Always icon plus words, never
/// color alone.
library;

import 'package:material_ui/material_ui.dart';

import '../theme/scale.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';

/// Which semantic color a badge uses.
enum BadgeTone {
  /// Plain information.
  neutral,

  /// Highlight (teal).
  accent,

  /// Positive.
  success,

  /// Needs attention.
  warning,

  /// Error.
  danger,

  /// Informational blue.
  info,

  /// Arcane purple (AI).
  secondary,
}

/// The color a [BadgeTone] draws with.
Color toneColor(ForgeTokens t, BadgeTone tone) => switch (tone) {
  BadgeTone.neutral => t.textMuted,
  BadgeTone.accent => t.accent,
  BadgeTone.success => t.success,
  BadgeTone.warning => t.warning,
  BadgeTone.danger => t.danger,
  BadgeTone.info => t.info,
  BadgeTone.secondary => t.secondary,
};

/// An outlined pill with an icon and a label.
class ForgeBadge extends StatelessWidget {
  /// Creates a badge.
  const ForgeBadge({
    required this.label,
    this.icon,
    this.tone = BadgeTone.neutral,
    super.key,
  });

  /// Words.
  final String label;

  /// Symbol, so meaning never rests on color.
  final IconData? icon;

  /// Color.
  final BadgeTone tone;

  @override
  Widget build(BuildContext context) {
    final t = ForgeTokens.of(context);
    final color = toneColor(t, tone);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.sm,
        vertical: Space.hair,
      ),
      decoration: BoxDecoration(
        border: Border.all(color: color),
        borderRadius: BorderRadius.circular(Radii.sm),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: Space.xs),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: t.text, letterSpacing: 0),
            ),
          ),
        ],
      ),
    );
  }
}

/// A round avatar with initials, for people and entries without a picture.
class ForgeAvatar extends StatelessWidget {
  /// Creates an avatar.
  const ForgeAvatar(this.name, {this.size = 40, super.key});

  /// Name the initials come from.
  final String name;

  /// Diameter.
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = ForgeTokens.of(context);
    final initials = name
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w[0].toUpperCase())
        .join();
    return Semantics(
      label: name,
      excludeSemantics: true,
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: t.surface2,
          borderRadius: BorderRadius.circular(Radii.md),
          border: Border.all(color: t.line),
        ),
        child: Text(
          initials,
          style: Theme.of(context).textTheme.titleSmall
              ?.copyWith(color: t.primary, fontFamily: headingFontFamily),
        ),
      ),
    );
  }
}
