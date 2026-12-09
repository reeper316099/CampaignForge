/// A small line and field diff, so an update can be read before accepting it.
library;

import '../format/yaml_writer.dart';

/// What happened to a line.
enum DiffKind {
  /// Unchanged.
  same,

  /// Only in the old text.
  removed,

  /// Only in the new text.
  added,
}

/// One line of a diff.
typedef DiffLine = ({DiffKind kind, String text});

/// Beyond this many comparisons the whole text is shown as replaced.
const int _maxCells = 4000000;

/// Lines of [before] and [after], using the longest common subsequence.
List<DiffLine> diffLines(String before, String after) {
  final a = before.trimRight().isEmpty
      ? <String>[]
      : before.trimRight().split('\n');
  final b = after.trimRight().isEmpty
      ? <String>[]
      : after.trimRight().split('\n');
  if (a.length * b.length > _maxCells) {
    return [
      for (final line in a) (kind: DiffKind.removed, text: line),
      for (final line in b) (kind: DiffKind.added, text: line),
    ];
  }
  // length[i][j] is the common length of a from i and b from j.
  final length = List.generate(
    a.length + 1,
    (_) => List.filled(b.length + 1, 0),
  );
  for (var i = a.length - 1; i >= 0; i--) {
    for (var j = b.length - 1; j >= 0; j--) {
      length[i][j] = a[i] == b[j]
          ? length[i + 1][j + 1] + 1
          : length[i + 1][j] >= length[i][j + 1]
          ? length[i + 1][j]
          : length[i][j + 1];
    }
  }
  final out = <DiffLine>[];
  var i = 0;
  var j = 0;
  while (i < a.length || j < b.length) {
    if (i < a.length && j < b.length && a[i] == b[j]) {
      out.add((kind: DiffKind.same, text: a[i]));
      i++;
      j++;
    } else if (i < a.length &&
        (j >= b.length || length[i + 1][j] >= length[i][j + 1])) {
      out.add((kind: DiffKind.removed, text: a[i++]));
    } else {
      out.add((kind: DiffKind.added, text: b[j++]));
    }
  }
  return out;
}

/// One front matter key that differs; null means the key is absent.
typedef FieldChange = ({String key, String? before, String? after});

/// Keys whose values differ, old keys first.
List<FieldChange> diffFields(
  Map<String, Object?> before,
  Map<String, Object?> after,
) {
  String? text(Map<String, Object?> map, String key) =>
      map.containsKey(key) ? writeYaml({key: map[key]}).trimRight() : null;
  return [
    for (final key in {...before.keys, ...after.keys})
      if (text(before, key) != text(after, key))
        (key: key, before: text(before, key), after: text(after, key)),
  ];
}
