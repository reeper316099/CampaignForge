/// The numbers every screen is built from: spacing and radii. Pure Dart, so
/// `tool/check_design.dart` can read them.
///
/// Spacing sits on a 4 px grid. `tool/check_design.dart` fails the build when a
/// screen uses a spacing or radius value that is not listed here.
library;

/// Spacing on a 4 px grid.
abstract final class Space {
  /// Hairline gap.
  static const double hair = 2;

  /// Tight: icon to label.
  static const double xs = 4;

  /// Small: between related controls.
  static const double sm = 8;

  /// Medium: inside compact cards.
  static const double md = 12;

  /// Default padding.
  static const double lg = 16;

  /// Roomy padding.
  static const double xl = 20;

  /// Section gap.
  static const double x2 = 24;

  /// Large gap.
  static const double x3 = 32;

  /// Page margin.
  static const double x4 = 40;

  /// Hero gap.
  static const double x5 = 48;

  /// Largest step.
  static const double x6 = 64;

  /// Every allowed value, for the design check.
  static const List<double> all = [
    0,
    hair,
    xs,
    sm,
    md,
    lg,
    xl,
    x2,
    x3,
    x4,
    x5,
    x6,
  ];
}

/// Corner radii.
abstract final class Radii {
  /// Chips, small controls.
  static const double xs = 4;

  /// Inputs, buttons.
  static const double sm = 8;

  /// Cards, menus.
  static const double md = 12;

  /// Panels, dialogs.
  static const double lg = 18;

  /// Hero surfaces.
  static const double xl = 24;

  /// Fully round.
  static const double pill = 99;

  /// Every allowed value, for the design check.
  static const List<double> all = [xs, sm, md, lg, xl, pill];
}
