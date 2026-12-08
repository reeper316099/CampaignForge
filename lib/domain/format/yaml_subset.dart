/// Reads the restricted YAML allowed in Forge files.
///
/// Allowed: maps, lists, strings, numbers, booleans, null. Rejected: anchors,
/// aliases, tags, directives, several documents, duplicate keys, and anything
/// too large or too deeply nested.
library;

// package:yaml has no public way to see anchors or tags, so this uses its
// scanner (tokenizer). The version is pinned exactly in pubspec.yaml and the
// security tests fail if the behavior changes.
// ignore_for_file: implementation_imports
import 'dart:convert';

import 'package:yaml/src/scanner.dart';
import 'package:yaml/src/token.dart';
import 'package:yaml/yaml.dart';

import 'issue.dart';

/// Largest accepted front matter, in UTF-8 bytes.
const int maxYamlBytes = 64 * 1024;

/// Deepest accepted nesting.
const int maxYamlDepth = 20;

/// A parsed mapping, or the reason it was refused.
sealed class YamlResult {
  const YamlResult();
}

/// Successful parse.
final class YamlOk extends YamlResult {
  /// Holds plain Dart values and where each top-level key was written.
  const YamlOk(this.data, this.keyLines);

  /// Only `Map<String, Object?>`, `List<Object?>`, String, num, bool, null.
  final Map<String, Object?> data;

  /// 1-based line of each top-level key.
  final Map<String, int> keyLines;
}

/// Failed parse.
final class YamlRejected extends YamlResult {
  /// Holds the single reason.
  const YamlRejected(this.issue);

  /// Why it was refused.
  final Issue issue;
}

/// Internal signal used to stop walking a document.
class _Refused implements Exception {
  _Refused(this.issue);
  final Issue issue;
}

/// Parses [source] as one mapping. [firstLine] is the file line where the YAML
/// begins, so error line numbers point into the whole file.
YamlResult parseYamlSubset(String source, {int firstLine = 1}) {
  Issue error(String code, String message, [int? zeroBasedLine]) => Issue.error(
    code,
    message,
    line: zeroBasedLine == null ? null : firstLine + zeroBasedLine,
  );

  if (utf8.encode(source).length > maxYamlBytes) {
    return YamlRejected(error('yaml.size', 'front matter is over 64 KB'));
  }
  try {
    _screenTokens(source, error);
    final node = loadYamlNode(source);
    if (node is YamlScalar && node.value == null) {
      return const YamlOk({}, {});
    }
    if (node is! YamlMap) {
      return YamlRejected(error('yaml.not-map', 'expected "key: value" lines'));
    }
    final data = <String, Object?>{};
    final lines = <String, int>{};
    for (final entry in node.nodes.entries) {
      final keyNode = entry.key as YamlNode;
      final key = _stringKey(keyNode, error);
      data[key] = _plain(entry.value, 1, error);
      lines[key] = firstLine + keyNode.span.start.line;
    }
    return YamlOk(data, lines);
  } on _Refused catch (refused) {
    return YamlRejected(refused.issue);
  } on YamlException catch (e) {
    return YamlRejected(error('yaml.syntax', e.message, e.span?.start.line));
  } on FormatException catch (e) {
    return YamlRejected(error('yaml.syntax', e.message));
  }
}

/// Refuses forbidden constructs and runaway nesting before the real parser
/// runs, so hostile input never reaches its recursive code.
void _screenTokens(
  String source,
  Issue Function(String, String, [int?]) error,
) {
  final scanner = Scanner(source);
  var depth = 0;
  var documents = 0;
  while (true) {
    final token = scanner.scan();
    final line = token.span.start.line;
    switch (token.type) {
      case TokenType.streamEnd:
        return;
      case TokenType.anchor:
      case TokenType.alias:
        throw _Refused(
          error(
            'yaml.alias',
            'anchors (&) and aliases (*) are not allowed',
            line,
          ),
        );
      case TokenType.tag:
      case TokenType.tagDirective:
      case TokenType.versionDirective:
        throw _Refused(
          error('yaml.tag', 'tags and directives are not allowed', line),
        );
      case TokenType.documentStart:
      case TokenType.documentEnd:
        if (++documents > 0) {
          throw _Refused(
            error('yaml.documents', 'only one YAML document is allowed', line),
          );
        }
      case TokenType.blockSequenceStart:
      case TokenType.blockMappingStart:
      case TokenType.flowSequenceStart:
      case TokenType.flowMappingStart:
        if (++depth > maxYamlDepth) {
          throw _Refused(
            error('yaml.depth', 'nesting is deeper than 20 levels', line),
          );
        }
      case TokenType.blockEnd:
      case TokenType.flowSequenceEnd:
      case TokenType.flowMappingEnd:
        depth--;
      case TokenType.streamStart:
      case TokenType.blockEntry:
      case TokenType.flowEntry:
      case TokenType.key:
      case TokenType.value:
      case TokenType.scalar:
        break;
    }
  }
}

/// Requires mapping keys to be plain strings.
String _stringKey(YamlNode node, Issue Function(String, String, [int?]) error) {
  final value = node is YamlScalar ? node.value : null;
  if (value is String) return value;
  throw _Refused(error('yaml.key', 'keys must be text', node.span.start.line));
}

/// Converts parser nodes into plain Dart values, re-checking depth.
Object? _plain(
  YamlNode node,
  int depth,
  Issue Function(String, String, [int?]) error,
) {
  if (depth > maxYamlDepth) {
    throw _Refused(
      error(
        'yaml.depth',
        'nesting is deeper than 20 levels',
        node.span.start.line,
      ),
    );
  }
  switch (node) {
    case YamlMap():
      return <String, Object?>{
        for (final entry in node.nodes.entries)
          _stringKey(entry.key as YamlNode, error): _plain(
            entry.value,
            depth + 1,
            error,
          ),
      };
    case YamlList():
      return <Object?>[
        for (final child in node.nodes) _plain(child, depth + 1, error),
      ];
    default:
      final value = node.value;
      if (value == null || value is String || value is bool) return value;
      if (value is num && value.isFinite) return value;
      throw _Refused(
        error('yaml.value', 'unsupported value', node.span.start.line),
      );
  }
}
