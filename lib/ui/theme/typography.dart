/// The type scale: one list of named styles, used through `Theme.textTheme`.
library;

import 'package:material_ui/material_ui.dart';

/// Family for body and UI text. Null means the system font until the bundled
/// family is added to `pubspec.yaml` (see docs/DESIGN.md).
const String? bodyFontFamily = null;

/// Family for display headings. Null means the same as the body family.
const String? headingFontFamily = null;

/// Digits that line up in columns (counts, dates, sizes).
const List<FontFeature> tabularFigures = [FontFeature.tabularFigures()];

/// Builds the text theme.
///
/// Role names: display = [TextTheme.headlineLarge], page title =
/// [TextTheme.headlineMedium], section = [TextTheme.titleLarge], card title =
/// [TextTheme.titleMedium], body = [TextTheme.bodyMedium], caption =
/// [TextTheme.bodySmall], overline = [TextTheme.labelSmall].
TextTheme buildForgeTextTheme(Color color, Color muted) {
  TextStyle style(
    double size,
    FontWeight weight, {
    double height = 1.4,
    double spacing = 0,
    bool heading = false,
    Color? tint,
  }) => TextStyle(
    fontFamily: heading
        ? (headingFontFamily ?? bodyFontFamily)
        : bodyFontFamily,
    fontSize: size,
    fontWeight: weight,
    height: height / 1,
    letterSpacing: spacing,
    color: tint ?? color,
  );
  return TextTheme(
    displayLarge: style(48, FontWeight.w600, height: 1.1, heading: true),
    headlineLarge: style(40, FontWeight.w600, height: 1.1, heading: true),
    headlineMedium: style(32, FontWeight.w600, height: 1.15, heading: true),
    headlineSmall: style(24, FontWeight.w600, height: 1.2, heading: true),
    titleLarge: style(20, FontWeight.w600, height: 1.25, heading: true),
    titleMedium: style(16, FontWeight.w600, height: 1.3),
    titleSmall: style(14, FontWeight.w600, height: 1.3),
    bodyLarge: style(16, FontWeight.w400, height: 1.5),
    bodyMedium: style(14, FontWeight.w400, height: 1.45),
    bodySmall: style(12, FontWeight.w400, height: 1.4, tint: muted),
    labelLarge: style(14, FontWeight.w600, height: 1.3),
    labelMedium: style(12, FontWeight.w600, height: 1.3),
    labelSmall: style(
      11,
      FontWeight.w600,
      height: 1.3,
      spacing: 0.9,
      tint: muted,
    ),
  );
}

/// Monospace text for ids, diffs and prompts (a fixed 12 px).
const TextStyle forgeMono = TextStyle(fontFamily: 'monospace', fontSize: 12);
