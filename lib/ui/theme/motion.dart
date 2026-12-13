/// Durations and curves for every animation.
library;

import 'package:flutter/animation.dart';

/// Durations and curves. Nothing animates longer than [slow].
abstract final class Motion {
  /// Hover and press feedback.
  static const Duration fast = Duration(milliseconds: 120);

  /// Most transitions.
  static const Duration base = Duration(milliseconds: 160);

  /// Panels, theme change.
  static const Duration slow = Duration(milliseconds: 220);

  /// Things arriving.
  static const Curve out = Curves.easeOutCubic;

  /// Things moving between two places.
  static const Curve inOut = Curves.easeInOutCubic;
}
