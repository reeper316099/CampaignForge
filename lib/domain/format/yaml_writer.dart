/// Writes front matter deterministically: the same data always gives the same
/// text. Strings are always double-quoted. YAML comments are not preserved.
library;

/// Keys that can be written without quotes.
final RegExp _plainKey = RegExp(r'^[A-Za-z_][A-Za-z0-9_-]*$');

/// Words YAML would read as something other than a string key.
const Set<String> _reservedWords = {
  'true', 'false', 'null', 'True', 'False', 'Null', 'TRUE', 'FALSE', 'NULL', //
};

/// Quotes and escapes a string.
String quoteYaml(String value) {
  final out = StringBuffer('"');
  for (final rune in value.runes) {
    switch (rune) {
      case 0x22:
        out.write(r'\"');
      case 0x5C:
        out.write(r'\\');
      case 0x0A:
        out.write(r'\n');
      case 0x0D:
        out.write(r'\r');
      case 0x09:
        out.write(r'\t');
      default:
        // Control characters and line separators must be escaped.
        if (rune < 0x20 ||
            (rune >= 0x7F && rune <= 0x9F) ||
            rune == 0x2028 ||
            rune == 0x2029 ||
            rune == 0xFEFF) {
          out.write('\\u${rune.toRadixString(16).padLeft(4, '0')}');
        } else {
          out.writeCharCode(rune);
        }
    }
  }
  out.write('"');
  return out.toString();
}

/// Formats a mapping key.
String _key(String key) =>
    _plainKey.hasMatch(key) && !_reservedWords.contains(key)
    ? key
    : quoteYaml(key);

/// True for values that fit on one line.
bool _isScalar(Object? v) => v == null || v is String || v is num || v is bool;

/// True if a collection is short and simple enough for `[..]` / `{..}` style.
bool _isFlow(Object? v) => switch (v) {
  final List<Object?> l => l.every(_isScalar),
  final Map<String, Object?> m => m.isEmpty,
  _ => true,
};

/// One-line form of a scalar or simple collection.
String _inline(Object? v) => switch (v) {
  null => 'null',
  final String s => quoteYaml(s),
  final bool b => '$b',
  final num n => '$n',
  final List<Object?> l => '[${l.map(_inline).join(', ')}]',
  final Map<String, Object?> m =>
    '{${m.entries.map((e) => '${_key(e.key)}: ${_inline(e.value)}').join(', ')}}',
  _ => throw ArgumentError.value(v, 'value', 'not representable in YAML'),
};

/// Writes `key: value` lines for [map] at [indent] spaces.
void _writeMap(StringBuffer out, Map<String, Object?> map, int indent) {
  final pad = ' ' * indent;
  for (final MapEntry(:key, :value) in map.entries) {
    if (_isFlow(value)) {
      out.writeln('$pad${_key(key)}: ${_inline(value)}');
    } else {
      out.writeln('$pad${_key(key)}:');
      _writeBlock(out, value, indent + 2);
    }
  }
}

/// Writes a nested list or map on its own lines.
void _writeBlock(StringBuffer out, Object? value, int indent) {
  final pad = ' ' * indent;
  if (value is Map<String, Object?>) {
    _writeMap(out, value, indent);
  } else if (value is List<Object?>) {
    for (final item in value) {
      // Maps of simple values read best on one line: - {ref: "..", rel: ".."}
      if (_isScalar(item) ||
          (item is Map<String, Object?> && item.values.every(_isScalar)) ||
          (item is List<Object?> && item.every(_isScalar))) {
        out.writeln('$pad- ${_inline(item)}');
      } else {
        out.writeln('$pad-');
        _writeBlock(out, item, indent + 2);
      }
    }
  }
}

/// Serializes [map] in its own key order.
String writeYaml(Map<String, Object?> map) {
  final out = StringBuffer();
  _writeMap(out, map, 0);
  return out.toString();
}
