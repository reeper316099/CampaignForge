/// WCAG contrast math, kept free of Flutter so scripts and tests can share it.
library;

import 'dart:math' as math;

import 'palette.dart';

/// Converts one 0-255 sRGB channel to linear light, as WCAG defines it.
double _linear(int channel) {
  final c = channel / 255;
  return c <= 0.04045
      ? c / 12.92
      : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
}

/// Relative luminance of a 0xRRGGBB color.
double luminance(int rgb) =>
    0.2126 * _linear((rgb >> 16) & 0xFF) +
    0.7152 * _linear((rgb >> 8) & 0xFF) +
    0.0722 * _linear(rgb & 0xFF);

/// WCAG contrast ratio between two colors, from 1.0 to 21.0.
double contrastRatio(int a, int b) {
  final la = luminance(a);
  final lb = luminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// The color seen when [top] is painted over [bottom] at [opacity].
int blend(int top, int bottom, double opacity) {
  int mix(int shift) =>
      (((top >> shift) & 0xFF) * opacity +
              ((bottom >> shift) & 0xFF) * (1 - opacity))
          .round();
  return (mix(16) << 16) | (mix(8) << 8) | mix(0);
}

/// One foreground/background pair the app draws, with the ratio it must reach.
typedef ContrastPair = ({String name, int fg, int bg, double minimum});

/// Every pair that must pass for a palette (4.5 for text, 3.0 for outlines).
List<ContrastPair> contrastPairs(Palette p) {
  final surfaces = {
    'bg': p.bg,
    'surface': p.surface,
    'surface2': p.surface2,
    'surface3': p.surface3,
  };
  final textColors = {
    'text': p.text,
    'textMuted': p.textMuted,
    'primary': p.primary,
    'secondary': p.secondary,
    'accent': p.accent,
    'success': p.success,
    'warning': p.warning,
    'danger': p.danger,
    'info': p.info,
  };
  final fills = Map.of(textColors)
    ..remove('text')
    ..remove('textMuted');
  final headerEnds = {
    'header start': blend(p.secondary, p.surface, headerTintOpacity),
    'header end': blend(p.primary, p.surface, headerTintOpacity),
  };
  return [
    for (final s in surfaces.entries) ...[
      for (final t in textColors.entries)
        (name: '${t.key} on ${s.key}', fg: t.value, bg: s.value, minimum: 4.5),
      (name: 'border on ${s.key}', fg: p.border, bg: s.value, minimum: 3.0),
    ],
    for (final f in fills.entries)
      (name: 'onFill on ${f.key}', fg: p.onFill, bg: f.value, minimum: 4.5),
    for (final h in headerEnds.entries) ...[
      (name: 'text on ${h.key}', fg: p.text, bg: h.value, minimum: 4.5),
      (
        name: 'textMuted on ${h.key}',
        fg: p.textMuted,
        bg: h.value,
        minimum: 4.5,
      ),
    ],
  ];
}
