import 'dart:ui';

import 'package:campaign_forge/ui/shell/window_setup.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const screens = [Rect.fromLTWH(0, 0, 1920, 1080)];

  /// Shorthand for a saved rectangle.
  ({double x, double y, double width, double height}) at(
    double x,
    double y, [
    double width = 1200,
    double height = 800,
  ]) => (x: x, y: y, width: width, height: height);

  test('restores a rectangle that is on screen', () {
    expect(
      restorableBounds(at(100, 100), screens),
      const Rect.fromLTWH(100, 100, 1200, 800),
    );
  });

  test('refuses nothing saved, tiny, or unreachable rectangles', () {
    expect(restorableBounds(null, screens), isNull);
    expect(restorableBounds(at(0, 0, 400, 300), screens), isNull);
    expect(restorableBounds(at(3000, 100), screens), isNull);
    expect(restorableBounds(at(100, -200), screens), isNull);
    expect(restorableBounds(at(double.nan, 0), screens), isNull);
    expect(restorableBounds(at(100, 100), const []), isNull);
  });

  test('accepts a window on a second screen to the left', () {
    const two = [...screens, Rect.fromLTWH(-1920, 0, 1920, 1080)];
    expect(restorableBounds(at(-1800, 50), two), isNotNull);
  });
}
