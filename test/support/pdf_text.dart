/// Reads the text back out of a PDF made without compression.
///
/// The PDF library writes letters as glyph numbers, with a table per font that
/// says which letter each number is. This reads those tables and the drawing
/// commands, which is enough to check what a PDF says. It reads only what this
/// app's PDFs contain.
library;

import 'dart:convert';
import 'dart:typed_data';

/// All text in [pdf], in drawing order, one drawing command per line.
String pdfText(Uint8List pdf) {
  final source = latin1.decode(pdf);
  final objects = <int, String>{};
  for (final m in RegExp(
    r'(\d+) 0 obj(.*?)endobj',
    dotAll: true,
  ).allMatches(source)) {
    objects[int.parse(m.group(1)!)] = m.group(2)!;
  }

  Map<int, String> readCmap(String body) {
    final map = <int, String>{};
    for (final block in RegExp(
      r'beginbfchar(.*?)endbfchar',
      dotAll: true,
    ).allMatches(body)) {
      for (final pair in RegExp(
        r'<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>',
      ).allMatches(block.group(1)!)) {
        map[int.parse(pair.group(1)!, radix: 16)] = _utf16(pair.group(2)!);
      }
    }
    for (final block in RegExp(
      r'beginbfrange(.*?)endbfrange',
      dotAll: true,
    ).allMatches(body)) {
      for (final r in RegExp(
        r'<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>',
      ).allMatches(block.group(1)!)) {
        final from = int.parse(r.group(1)!, radix: 16);
        final to = int.parse(r.group(2)!, radix: 16);
        final start = int.parse(r.group(3)!, radix: 16);
        for (var c = from; c <= to; c++) {
          map[c] = String.fromCharCode(start + c - from);
        }
      }
    }
    return map;
  }

  // Font name (such as F6) to its glyph table.
  final fonts = <String, Map<int, String>>{};
  for (final body in objects.values) {
    final name = RegExp(r'/Name/(F\d+)').firstMatch(body)?.group(1);
    final cmap = RegExp(r'/ToUnicode (\d+) 0 R').firstMatch(body)?.group(1);
    if (name == null || cmap == null) continue;
    fonts[name] = readCmap(objects[int.parse(cmap)] ?? '');
  }

  final out = StringBuffer();
  final command = RegExp(
    r'/(F\d+) [\d.]+ Tf|\[((?:<[0-9A-Fa-f]*>|[-\d. ]+)*)\]\s*TJ',
  );
  for (final body in objects.values) {
    if (!body.contains(' Tf')) continue;
    var font = <int, String>{};
    for (final m in command.allMatches(body)) {
      if (m.group(1) != null) {
        font = fonts[m.group(1)!] ?? {};
        continue;
      }
      final line = StringBuffer();
      for (final hex in RegExp(r'<([0-9A-Fa-f]*)>').allMatches(m.group(2)!)) {
        final digits = hex.group(1)!;
        for (var i = 0; i + 4 <= digits.length; i += 4) {
          line.write(
            font[int.parse(digits.substring(i, i + 4), radix: 16)] ?? '?',
          );
        }
      }
      out.writeln(line);
    }
  }
  return out.toString();
}

String _utf16(String hex) {
  final units = [
    for (var i = 0; i + 4 <= hex.length; i += 4)
      int.parse(hex.substring(i, i + 4), radix: 16),
  ];
  return String.fromCharCodes(units);
}
