// Prints every theme contrast ratio and fails if any pair is below its minimum.
import 'dart:io';

import 'package:campaign_forge/ui/theme/contrast.dart';
import 'package:campaign_forge/ui/theme/palette.dart';

/// Runs the check; pass `--all` to list passing pairs too.
void main(List<String> args) {
  var failures = 0;
  for (final (theme, palette) in [
    ('dark', darkPalette),
    ('light', lightPalette),
  ]) {
    for (final pair in contrastPairs(palette)) {
      final ratio = contrastRatio(pair.fg, pair.bg);
      final ok = ratio >= pair.minimum;
      if (!ok) failures++;
      if (!ok || args.contains('--all')) {
        stdout.writeln(
          '${ok ? "PASS" : "FAIL"} $theme ${pair.name}: '
          '${ratio.toStringAsFixed(2)} (needs ${pair.minimum})',
        );
      }
    }
  }
  stdout.writeln('$failures failing pair(s).');
  exitCode = failures == 0 ? 0 : 1;
}
