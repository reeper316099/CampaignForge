// Fails if a committed fixture or pack file names something on the IP
// watchlist, or carries a marker of text copied from a published book.
// docs/, the watchlist itself and the attribution/notice files are exempt.
import 'dart:io';

const _roots = ['test/fixtures', 'assets/packs'];
const _exempt = {
  'assets/packs/dnd5e-srd/ip-watchlist.yaml',
  'assets/packs/dnd5e-srd/attribution.md',
};

/// Phrases that suggest text pasted from a book rather than written fresh.
final _markers = <RegExp>[
  RegExp(r"Player.s Handbook", caseSensitive: false),
  RegExp(r"Dungeon Master.s Guide", caseSensitive: false),
  RegExp(r'Monster Manual', caseSensitive: false),
  RegExp(r'©'),
];

List<String> _watchlist() {
  final file = File('assets/packs/dnd5e-srd/ip-watchlist.yaml');
  return [
    for (final line in file.readAsLinesSync())
      if (RegExp(r'^\s*-\s*"([^"]+)"').firstMatch(line) case final m?) m[1]!,
  ];
}

void main() {
  final names = _watchlist();
  if (names.isEmpty) {
    stderr.writeln('The watchlist could not be read.');
    exitCode = 2;
    return;
  }
  final patterns = [
    for (final n in names)
      (
        n,
        RegExp(
          '(^|[^A-Za-z])${RegExp.escape(n)}(\$|[^A-Za-z])',
          caseSensitive: false,
        ),
      ),
  ];
  var problems = 0;
  for (final root in _roots) {
    for (final entity in Directory(root).listSync(recursive: true)) {
      if (entity is! File || _exempt.contains(entity.path)) continue;
      final String text;
      try {
        text = entity.readAsStringSync();
      } on FormatException {
        continue; // pictures and other binary files
      }
      for (final (name, pattern) in patterns) {
        if (pattern.hasMatch(text)) {
          stdout.writeln('${entity.path}: contains watchlist name "$name"');
          problems++;
        }
      }
      for (final marker in _markers) {
        if (marker.hasMatch(text)) {
          stdout.writeln('${entity.path}: contains "${marker.pattern}"');
          problems++;
        }
      }
    }
  }
  stdout.writeln('$problems fixture/pack IP problem(s).');
  exitCode = problems == 0 ? 0 : 1;
}
