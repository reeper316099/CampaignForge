/// Builds the Material theme from the design tokens.
library;

import 'package:material_ui/material_ui.dart';

import 'palette.dart';
import 'tokens.dart';

/// Standard length of UI transitions.
const Duration forgeMotion = Duration(milliseconds: 200);

/// Returns the light or dark theme. Uses the system font.
ThemeData buildForgeTheme(Brightness brightness) {
  final t = ForgeTokens.fromPalette(
    brightness == Brightness.dark ? darkPalette : lightPalette,
  );
  final scheme = ColorScheme(
    brightness: brightness,
    primary: t.primary,
    onPrimary: t.onFill,
    secondary: t.secondary,
    onSecondary: t.onFill,
    tertiary: t.accent,
    onTertiary: t.onFill,
    error: t.danger,
    onError: t.onFill,
    surface: t.surface,
    onSurface: t.text,
    onSurfaceVariant: t.textMuted,
    surfaceContainerHighest: t.surface2,
    secondaryContainer: t.surface2,
    onSecondaryContainer: t.text,
    outline: t.border,
    outlineVariant: t.border,
    shadow: t.shadow,
  );
  final shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(t.radius),
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: t.bg,
    focusColor: t.accent.withValues(alpha: 0.30),
    dialogTheme: DialogThemeData(backgroundColor: t.surface, shape: shape),
    extensions: [t],
  );
}
