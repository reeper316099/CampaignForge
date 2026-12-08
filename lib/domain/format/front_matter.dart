/// Splits an entity file into front matter and Markdown body.
library;

import 'issue.dart';
import 'yaml_subset.dart';

/// Text with line endings normalized, plus notes about what changed.
typedef NormalizedText = ({String text, List<Issue> notes});

/// Removes a byte-order mark and converts CRLF/CR to LF, reporting both.
NormalizedText normalizeText(String input) {
  final notes = <Issue>[];
  var text = input;
  if (text.startsWith('﻿')) {
    text = text.substring(1);
    notes.add(const Issue.info('text.bom', 'removed a byte-order mark'));
  }
  if (text.contains('\r')) {
    text = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    notes.add(const Issue.info('text.crlf', 'converted line endings to LF'));
  }
  return (text: text, notes: notes);
}

/// A split and parsed file. [data] is null when the front matter was unusable.
class FrontMatterDocument {
  /// Creates the result.
  const FrontMatterDocument({
    required this.data,
    required this.keyLines,
    required this.body,
    required this.bodyLine,
    required this.issues,
  });

  /// Parsed mapping, or null on error.
  final Map<String, Object?>? data;

  /// 1-based line of each top-level key.
  final Map<String, int> keyLines;

  /// Markdown after the closing `---`, without leading blank lines.
  final String body;

  /// 1-based line where [body] starts.
  final int bodyLine;

  /// Errors and notes.
  final List<Issue> issues;
}

/// Parses `---`, YAML, `---`, body. Broken YAML is reported, never guessed at.
FrontMatterDocument parseFrontMatter(String input) {
  final (:text, :notes) = normalizeText(input);
  final lines = text.split('\n');
  FrontMatterDocument fail(Issue issue) => FrontMatterDocument(
    data: null,
    keyLines: const {},
    body: '',
    bodyLine: 1,
    issues: [...notes, issue],
  );

  if (lines.first.trimRight() != '---') {
    return fail(
      const Issue.error(
        'frontmatter.missing',
        'the file must start with a "---" line',
        line: 1,
      ),
    );
  }
  final end = lines.indexWhere((l) => l.trimRight() == '---', 1);
  if (end < 0) {
    return fail(
      const Issue.error(
        'frontmatter.unclosed',
        'no closing "---" line was found',
        line: 1,
      ),
    );
  }
  var start = end + 1;
  while (start < lines.length && lines[start].trim().isEmpty) {
    start++;
  }
  final body = lines.sublist(start).join('\n');
  switch (parseYamlSubset(lines.sublist(1, end).join('\n'), firstLine: 2)) {
    case YamlOk(:final data, :final keyLines):
      return FrontMatterDocument(
        data: data,
        keyLines: keyLines,
        body: body,
        bodyLine: start + 1,
        issues: notes,
      );
    case YamlRejected(:final issue):
      return fail(issue);
  }
}
