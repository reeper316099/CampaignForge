// Fails when a screen strays from the design system: hard-coded colors, spacing
// or radii that are not on the scale, or font sizes set by hand.
//
// Scope: every file under lib/ui except lib/ui/theme (where the values live).
// Escape hatch for a real exception: end the line with `// design-ok: reason`.
import 'dart:io';

import 'package:campaign_forge/ui/theme/scale.dart';

/// One problem found in a file.
typedef Finding = ({String file, int line, String message});

/// Largest SizedBox size treated as spacing; bigger ones are layout widths.
const double _spacingLimit = 64;

/// Checks [text] of [file] and returns what it found.
List<Finding> check(String file, String text) {
  final findings = <Finding>[];
  final lines = text.split('\n');
  int lineOf(int offset) => '\n'.allMatches(text.substring(0, offset)).length;
  void add(int offset, String message) {
    final line = lineOf(offset);
    if (lines[line].contains('design-ok')) return;
    findings.add((file: file, line: line + 1, message: message));
  }

  // Number literals only: `Space.x3` must not count as a 3.
  final numbers = RegExp(r'(?<![\w.])\d+(?:\.\d+)?');
  bool onScale(double v, List<double> allowed) => allowed.contains(v);

  for (final m in RegExp(
    r'Color\(0x|Color\.from(?:ARGB|RGBO)|Colors\.(?!transparent\b)\w+',
  ).allMatches(text)) {
    add(m.start, 'hard-coded color "${m.group(0)}": use ForgeTokens');
  }
  for (final m in RegExp(
    r'EdgeInsets\.\w+\(([^;]*?)\)\s*[,;)]',
    dotAll: true,
  ).allMatches(text)) {
    // Only the argument list up to the matching parenthesis.
    final args = _balanced(text, m.start + m.group(0)!.indexOf('('));
    for (final n in numbers.allMatches(args)) {
      final v = double.parse(n.group(0)!);
      if (!onScale(v, Space.all)) {
        add(m.start, 'spacing $v is off the 4 px scale (use Space.*)');
      }
    }
  }
  for (final m in RegExp(
    r'SizedBox\(\s*((?:(?:width|height):\s*[\d.]+\s*,?\s*)+)',
  ).allMatches(text)) {
    for (final n in numbers.allMatches(m.group(1)!)) {
      final v = double.parse(n.group(0)!);
      if (v <= _spacingLimit && !onScale(v, Space.all)) {
        add(m.start, 'SizedBox size $v is off the 4 px scale (use Space.*)');
      }
    }
  }
  for (final m in RegExp(r'Radius\.circular\(([\d.]+)\)').allMatches(text)) {
    final v = double.parse(m.group(1)!);
    if (!onScale(v, Radii.all)) {
      add(m.start, 'radius $v is not a Radii.* value');
    }
  }
  for (final m in RegExp(r'fontSize:\s*[\d.]+').allMatches(text)) {
    add(m.start, 'font size set by hand: use a Theme.textTheme style');
  }
  return findings;
}

/// The text inside the parentheses that open at [open].
String _balanced(String text, int open) {
  var depth = 0;
  for (var i = open; i < text.length; i++) {
    if (text[i] == '(') depth++;
    if (text[i] == ')' && --depth == 0) return text.substring(open, i);
  }
  return text.substring(open);
}

/// Runs the check over lib/ui.
void main() {
  final findings = <Finding>[];
  for (final f in Directory('lib/ui').listSync(recursive: true)) {
    if (f is! File || !f.path.endsWith('.dart')) continue;
    if (f.path.contains('lib/ui/theme/')) continue;
    findings.addAll(check(f.path, f.readAsStringSync()));
  }
  for (final f in findings) {
    stdout.writeln('${f.file}:${f.line}: ${f.message}');
  }
  stdout.writeln('${findings.length} design problem(s).');
  exitCode = findings.isEmpty ? 0 : 1;
}
