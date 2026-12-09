/// Finds where a Markdown file belongs when it was not saved in the campaign's
/// own layout (a folder of notes, a zip of exported files, one lone file).
library;

import '../pack/pack_model.dart';

final RegExp _headerLine = RegExp(r'^(type|id):\s*"?([^"\s]+)"?\s*$');
final RegExp _safeId = RegExp(r'^[A-Za-z0-9][A-Za-z0-9_-]*$');

/// `entities/<plural>/<id>.md` for a file whose front matter names a type of
/// [pack] and an id, or null when it does not.
String? entityPathFor(PackDefinition pack, String text) {
  final body = text.startsWith('﻿') ? text.substring(1) : text;
  final lines = body.replaceAll('\r\n', '\n').split('\n');
  if (lines.isEmpty || lines.first.trim() != '---') return null;
  String? type;
  String? id;
  for (final line in lines.skip(1)) {
    if (line.trim() == '---') break;
    final m = _headerLine.firstMatch(line);
    if (m == null) continue;
    if (m[1] == 'type') type = m[2];
    if (m[1] == 'id') id = m[2];
  }
  final def = type == null ? null : pack.type(type);
  if (def == null || id == null || !_safeId.hasMatch(id)) return null;
  return 'entities/${def.plural}/$id.md';
}
