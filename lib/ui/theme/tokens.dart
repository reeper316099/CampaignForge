/// Design tokens as a Flutter `ThemeExtension` (the equivalent of CSS
/// variables: widgets ask the theme for them by name).
library;

import 'package:material_ui/material_ui.dart';

import 'palette.dart';

/// Turns a 0xRRGGBB value into an opaque [Color].
Color _opaque(int rgb) => Color(0xFF000000 | rgb);

/// Named colors and shapes for the current theme.
class ForgeTokens extends ThemeExtension<ForgeTokens> {
  /// Creates the full token set.
  const ForgeTokens({
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.text,
    required this.textMuted,
    required this.border,
    required this.primary,
    required this.secondary,
    required this.accent,
    required this.success,
    required this.warning,
    required this.danger,
    required this.info,
    required this.onFill,
    required this.shadow,
    this.radius = 14,
  });

  /// Builds tokens from raw palette numbers.
  factory ForgeTokens.fromPalette(Palette p) => ForgeTokens(
    bg: _opaque(p.bg),
    surface: _opaque(p.surface),
    surface2: _opaque(p.surface2),
    text: _opaque(p.text),
    textMuted: _opaque(p.textMuted),
    border: _opaque(p.border),
    primary: _opaque(p.primary),
    secondary: _opaque(p.secondary),
    accent: _opaque(p.accent),
    success: _opaque(p.success),
    warning: _opaque(p.warning),
    danger: _opaque(p.danger),
    info: _opaque(p.info),
    onFill: _opaque(p.onFill),
    shadow: _opaque(p.shadow),
  );

  /// Window background.
  final Color bg;

  /// Card background.
  final Color surface;

  /// Nested surface.
  final Color surface2;

  /// Main text.
  final Color text;

  /// Secondary text.
  final Color textMuted;

  /// Outlines.
  final Color border;

  /// Ember.
  final Color primary;

  /// Arcane.
  final Color secondary;

  /// Teal.
  final Color accent;

  /// Positive state.
  final Color success;

  /// Advisory state.
  final Color warning;

  /// Error state.
  final Color danger;

  /// Information state.
  final Color info;

  /// Text on filled colors.
  final Color onFill;

  /// Shadow base.
  final Color shadow;

  /// Corner radius of cards.
  final double radius;

  /// The tokens of the surrounding theme.
  static ForgeTokens of(BuildContext context) =>
      // Safe: buildForgeTheme always registers this extension.
      Theme.of(context).extension<ForgeTokens>()!;

  /// The soft shadow used under cards.
  List<BoxShadow> get cardShadow => [
    BoxShadow(
      color: shadow.withValues(alpha: 0.18),
      blurRadius: 24,
      offset: const Offset(0, 8),
    ),
  ];

  /// Required by ThemeExtension; only the radius is ever overridden.
  @override
  ForgeTokens copyWith({double? radius}) => ForgeTokens(
    bg: bg,
    surface: surface,
    surface2: surface2,
    text: text,
    textMuted: textMuted,
    border: border,
    primary: primary,
    secondary: secondary,
    accent: accent,
    success: success,
    warning: warning,
    danger: danger,
    info: info,
    onFill: onFill,
    shadow: shadow,
    radius: radius ?? this.radius,
  );

  /// Blends two token sets so theme changes animate smoothly.
  @override
  ForgeTokens lerp(ForgeTokens? other, double t) {
    if (other == null) return this;
    // Safe: both inputs are non-null, so Color.lerp cannot return null.
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return ForgeTokens(
      bg: mix(bg, other.bg),
      surface: mix(surface, other.surface),
      surface2: mix(surface2, other.surface2),
      text: mix(text, other.text),
      textMuted: mix(textMuted, other.textMuted),
      border: mix(border, other.border),
      primary: mix(primary, other.primary),
      secondary: mix(secondary, other.secondary),
      accent: mix(accent, other.accent),
      success: mix(success, other.success),
      warning: mix(warning, other.warning),
      danger: mix(danger, other.danger),
      info: mix(info, other.info),
      onFill: mix(onFill, other.onFill),
      shadow: mix(shadow, other.shadow),
      radius: radius + (other.radius - radius) * t,
    );
  }
}
