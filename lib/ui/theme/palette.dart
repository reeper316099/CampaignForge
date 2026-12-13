/// Raw color values for both themes.
///
/// Plain integers with no Flutter import, so `tool/check_contrast.dart` can read
/// the exact same numbers the app draws with.
library;

/// Opacity of the header gradient laid over the surface color.
const double headerTintOpacity = 0.18;

/// One theme's colors as 0xRRGGBB integers.
class Palette {
  /// Creates a palette; every color is required so a theme can't be half-defined.
  const Palette({
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.surface3,
    required this.line,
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
  });

  /// Window background.
  final int bg;

  /// Card and dialog background.
  final int surface;

  /// Nested or hovered surface.
  final int surface2;

  /// Hover and pressed surfaces, the third layer of depth.
  final int surface3;

  /// Quiet separators (decorative; controls use [border], which reaches 3:1).
  final int line;

  /// Main text.
  final int text;

  /// Secondary text.
  final int textMuted;

  /// Outlines of cards and controls.
  final int border;

  /// Ember: main actions.
  final int primary;

  /// Arcane: secondary emphasis.
  final int secondary;

  /// Teal: highlights.
  final int accent;

  /// Positive state.
  final int success;

  /// Advisory state.
  final int warning;

  /// Error or destructive state.
  final int danger;

  /// Neutral information.
  final int info;

  /// Text drawn on top of any of the filled colors above.
  final int onFill;

  /// Shadow base color.
  final int shadow;
}

/// Dark theme (the default look).
const Palette darkPalette = Palette(
  bg: 0x15111A,
  surface: 0x1E1824,
  surface2: 0x292130,
  surface3: 0x352B3F,
  line: 0x322A3C,
  text: 0xF1EAF6,
  textMuted: 0xB6ACC4,
  border: 0x8274A0,
  primary: 0xF08A4B,
  secondary: 0xA892FF,
  accent: 0x3DDCC8,
  success: 0x4ADE80,
  warning: 0xFBBF24,
  danger: 0xF87171,
  info: 0x60A5FA,
  onFill: 0x1A1014,
  shadow: 0x000000,
);

/// Light theme.
const Palette lightPalette = Palette(
  bg: 0xF7F1E8,
  surface: 0xFFFDF9,
  surface2: 0xEFE6D8,
  surface3: 0xE6DACA,
  line: 0xE7DCCB,
  text: 0x231C2B,
  textMuted: 0x5C5368,
  border: 0x836F4C,
  primary: 0xA0400C,
  secondary: 0x5B3FE0,
  accent: 0x0A6C62,
  success: 0x126F2E,
  warning: 0x844F05,
  danger: 0xB91C1C,
  info: 0x1D4ED8,
  onFill: 0xFFFFFF,
  shadow: 0x3A2F20,
);
