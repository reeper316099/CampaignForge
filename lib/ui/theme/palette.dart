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
  bg: 0x14111A,
  surface: 0x1D1826,
  surface2: 0x262033,
  text: 0xEDE8F5,
  textMuted: 0xA79FB8,
  border: 0x74659F,
  primary: 0xE8743B,
  secondary: 0x9074FF,
  accent: 0x2DD4BF,
  success: 0x4ADE80,
  warning: 0xFBBF24,
  danger: 0xF87171,
  info: 0x60A5FA,
  onFill: 0x14111A,
  shadow: 0x000000,
);

/// Light theme.
const Palette lightPalette = Palette(
  bg: 0xFAF7F2,
  surface: 0xFFFFFF,
  surface2: 0xF1ECE4,
  text: 0x1F1B2E,
  textMuted: 0x5E5870,
  border: 0x9A845F,
  primary: 0xB24B18,
  secondary: 0x5B3FE0,
  accent: 0x0C776E,
  success: 0x147B3A,
  warning: 0x995D07,
  danger: 0xB91C1C,
  info: 0x1D4ED8,
  onFill: 0xFFFFFF,
  shadow: 0x3A2F20,
);
