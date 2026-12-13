/// Builds the Material theme from the design tokens.
library;

import 'package:material_ui/material_ui.dart';

import 'motion.dart';
import 'palette.dart';
import 'scale.dart';
import 'tokens.dart';
import 'typography.dart';

/// Standard length of UI transitions.
const Duration forgeMotion = Motion.slow;

/// Returns the light or dark theme.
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
    surfaceContainerHigh: t.surface3,
    secondaryContainer: t.surface2,
    onSecondaryContainer: t.text,
    outline: t.border,
    outlineVariant: t.line,
    shadow: t.shadow,
  );
  RoundedRectangleBorder shape(double radius) =>
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius));
  // A 2 px accent ring around whatever has keyboard focus. Not color alone:
  // the ring also changes the outline's width.
  BorderSide? ring(Set<WidgetState> states, [BorderSide? rest]) =>
      states.contains(WidgetState.focused)
      ? BorderSide(color: t.accent, width: 2)
      : rest;
  final baseSide = BorderSide(color: t.border);
  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: t.bg,
    fontFamily: bodyFontFamily,
    textTheme: buildForgeTextTheme(t.text, t.textMuted),
    focusColor: t.accent.withValues(alpha: 0.30),
    hoverColor: t.surface3.withValues(alpha: 0.60),
    dividerColor: t.line,
    dividerTheme: DividerThemeData(color: t.line, space: 1, thickness: 1),
    dialogTheme: DialogThemeData(
      backgroundColor: t.surface,
      shape: shape(Radii.lg),
      elevation: 0,
    ),
    cardTheme: CardThemeData(
      color: t.surface,
      elevation: 0,
      shape: shape(Radii.md),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thickness: const WidgetStatePropertyAll(8),
      radius: const Radius.circular(Radii.pill),
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => t.textMuted.withValues(
          alpha: s.contains(WidgetState.hovered) ? 0.70 : 0.40,
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(shape(Radii.md)),
        side: WidgetStateProperty.resolveWith(ring),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(shape(Radii.md)),
        side: WidgetStateProperty.resolveWith((s) => ring(s, baseSide)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(shape(Radii.md)),
        side: WidgetStateProperty.resolveWith(ring),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(side: WidgetStateProperty.resolveWith(ring)),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? t.onFill : t.textMuted,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? t.primary : t.surface3,
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? t.primary : t.border,
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? t.primary : null,
      ),
      checkColor: WidgetStatePropertyAll(t.onFill),
      side: BorderSide(color: t.border, width: 1.5),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? t.primary : t.border,
      ),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: t.primary,
      inactiveTrackColor: t.surface3,
      thumbColor: t.primary,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: t.primary,
      linearTrackColor: t.surface3,
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: t.text,
      unselectedLabelColor: t.textMuted,
      indicatorColor: t.primary,
      dividerColor: t.line,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: t.surface3,
      actionTextColor: t.accent,
      shape: shape(Radii.md),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        side: WidgetStateProperty.resolveWith((s) => ring(s, baseSide)),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? t.surface2 : null,
        ),
      ),
    ),
    chipTheme: ChipThemeData(side: baseSide, shape: const StadiumBorder()),
    popupMenuTheme: PopupMenuThemeData(
      color: t.surface2,
      shape: shape(Radii.md),
      elevation: 0,
    ),
    extensions: [t],
  );
  // Built from the merged text theme so the font family is always set.
  return base.copyWith(
    snackBarTheme: base.snackBarTheme.copyWith(
      contentTextStyle: base.textTheme.bodyMedium?.copyWith(color: t.text),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: t.surface3,
        borderRadius: BorderRadius.circular(Radii.sm),
        border: Border.all(color: t.border),
      ),
      textStyle: base.textTheme.bodySmall?.copyWith(color: t.text),
      waitDuration: const Duration(milliseconds: 400),
    ),
  );
}
