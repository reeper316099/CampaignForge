import 'package:campaign_forge/ui/theme/contrast.dart';
import 'package:campaign_forge/ui/theme/palette.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the math matches the WCAG extremes', () {
    expect(contrastRatio(0x000000, 0xFFFFFF), closeTo(21, 0.001));
    expect(contrastRatio(0x777777, 0x777777), closeTo(1, 0.001));
  });

  for (final (name, palette) in [
    ('dark', darkPalette),
    ('light', lightPalette),
  ]) {
    test('every $name theme pair reaches its minimum', () {
      for (final pair in contrastPairs(palette)) {
        expect(
          contrastRatio(pair.fg, pair.bg),
          greaterThanOrEqualTo(pair.minimum),
          reason: pair.name,
        );
      }
    });
  }
}
