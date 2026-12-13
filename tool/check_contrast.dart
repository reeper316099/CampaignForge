// Prints every theme contrast ratio and fails if any pair is below its minimum.
import 'dart:io';

import 'package:campaign_forge/ui/theme/contrast.dart';
import 'package:campaign_forge/ui/theme/palette.dart';

/// Runs the check; pass `--all` to list passing pairs too.
void main(List<String> args) {
  if (args.contains('--markdown')) {
    _markdown();
    return;
  }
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

/// Prints every pair of both themes as a Markdown table (for docs).
void _markdown() {
  for (final (theme, palette) in [
    ('Dark', darkPalette),
    ('Light', lightPalette),
  ]) {
    stdout.writeln('\n### $theme\n');
    stdout.writeln('| Pair | Ratio | Needs | Result |');
    stdout.writeln('|---|---|---|---|');
    for (final pair in contrastPairs(palette)) {
      final ratio = contrastRatio(pair.fg, pair.bg);
      stdout.writeln(
        '| ${pair.name} | ${ratio.toStringAsFixed(2)} | ${pair.minimum} | '
        '${ratio >= pair.minimum ? 'pass' : 'FAIL'} |',
      );
    }
  }
}
