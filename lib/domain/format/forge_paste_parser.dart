/// Parses one pasted AI reply that holds many files (Forge Paste format).
library;

import 'dart:convert';

import 'front_matter.dart';
import 'issue.dart';
import 'paths.dart';
import 'slug.dart';

/// Most files accepted in one paste.
const int maxPasteFiles = 200;

/// Largest accepted paste, in UTF-8 bytes.
const int maxPasteBytes = 2 * 1024 * 1024;

final RegExp _header = RegExp(r'^=====FORGE FILE: (.+?)=====\s*$');
final RegExp _footer = RegExp(r'^=====END FORGE FILE=====\s*$');
final RegExp _fence = RegExp(r'^\s{0,3}(`{3,}|~{3,})[^`]*$');

/// One file found in the paste.
class PasteFile {
  /// Creates a file entry.
  const PasteFile({
    required this.path,
    required this.content,
    required this.headerLine,
    required this.issues,
  });

  /// Path from the header line.
  final String path;

  /// File text, ending with a newline.
  final String content;

  /// 1-based line of the header in the pasted text.
  final int headerLine;

  /// Problems with this file's wrapper or path.
  final List<Issue> issues;
}

/// Everything found in a paste.
class PasteResult {
  /// Creates the result.
  const PasteResult({
    required this.files,
    required this.notes,
    required this.issues,
  });

  /// Files in the order written.
  final List<PasteFile> files;

  /// Text outside file blocks, shown to the user as "AI notes".
  final String notes;

  /// Problems with the paste as a whole.
  final List<Issue> issues;
}

/// Straightens curly quotes; used only on delimiter lines, never on content.
String _straighten(String line) =>
    line.replaceAll(RegExp('[‘’]'), "'").replaceAll(RegExp('[“”]'), '"');

/// True if [line] closes a code fence that was opened with [opener].
bool _closes(String line, String opener) {
  final t = line.trim();
  return t.length >= opener.length && t.split('').every((c) => c == opener[0]);
}

/// Removes a code fence that wraps [lines] completely, ignoring blank edges.
/// Returns null if they aren't wrapped.
({int first, int last})? _wrappingFence(List<String> lines) {
  final first = lines.indexWhere((l) => l.trim().isNotEmpty);
  final last = lines.lastIndexWhere((l) => l.trim().isNotEmpty);
  if (first < 0 || last <= first) return null;
  final open = _fence.firstMatch(lines[first]);
  if (open == null) return null;
  // Safe: group 1 is not optional in the pattern, so a match always has it.
  return _closes(lines[last], open.group(1)!)
      ? (first: first, last: last)
      : null;
}

/// Checks that a header path is one the pack allows.
List<Issue> _checkPath(String path, Set<String> folders, int line) {
  Issue bad(String why) =>
      Issue.error('paste.path', 'rejected "$path": $why', line: line);
  switch (checkRelativePath(path)) {
    case UnsafePath(:final reason):
      return [bad(reason)];
    case SafePath(:final segments):
      if (segments.length != 3 || segments[0] != 'entities') {
        return [bad('only entities/<type>/<id>.md files can be pasted')];
      }
      if (!folders.contains(segments[1])) {
        return [bad('"${segments[1]}" is not a type folder in this system')];
      }
      final name = segments[2];
      if (!name.endsWith('.md') ||
          !isValidSlug(name.substring(0, name.length - 3))) {
        return [bad('the file name must be a lowercase-id.md')];
      }
      return const [];
  }
}

/// Parses [input]. [typeFolders] are the plural folder names the pack allows.
PasteResult parseForgePaste(String input, {required Set<String> typeFolders}) {
  if (input.length > maxPasteBytes ||
      utf8.encode(input).length > maxPasteBytes) {
    return const PasteResult(
      files: [],
      notes: '',
      issues: [Issue.error('paste.size', 'the paste is larger than 2 MB')],
    );
  }
  final (:text, notes: normalizations) = normalizeText(input);
  final issues = <Issue>[...normalizations];
  var lines = text.split('\n');
  var offset = 0;

  bool isHeader(String l) => _header.hasMatch(_straighten(l));
  bool isFooter(String l) => _footer.hasMatch(_straighten(l));

  // The whole reply inside one code fence: unwrap only if every delimiter is
  // between the two fence lines.
  final whole = _wrappingFence(lines);
  if (whole != null &&
      lines.sublist(whole.first, whole.last).any(isHeader) &&
      !lines.take(whole.first).any(isHeader)) {
    offset = whole.first + 1;
    lines = lines.sublist(offset, whole.last);
    issues.add(
      const Issue.info(
        'paste.fenced-reply',
        'removed a code fence around the reply',
      ),
    );
  }

  final files = <PasteFile>[];
  final outside = <String>[];
  final seen = <String>{};
  var count = 0;

  var i = 0;
  while (i < lines.length) {
    final line = lines[i];
    final header = _header.firstMatch(_straighten(line));
    if (header == null) {
      if (isFooter(line)) {
        issues.add(
          Issue.warning(
            'paste.stray-end',
            'an END line has no matching FILE line',
            line: offset + i + 1,
          ),
        );
      } else {
        outside.add(line);
      }
      i++;
      continue;
    }
    // Safe: group 1 is not optional in the pattern, so a match always has it.
    final path = header.group(1)!.trim();
    final headerLine = offset + i + 1;
    var end = i + 1;
    while (end < lines.length &&
        !isFooter(lines[end]) &&
        !isHeader(lines[end])) {
      end++;
    }
    if (end >= lines.length || !isFooter(lines[end])) {
      issues.add(
        Issue.error(
          'paste.unterminated',
          '"$path" has no "=====END FORGE FILE=====" line',
          line: headerLine,
        ),
      );
      i = end;
      continue;
    }
    if (++count > maxPasteFiles) {
      return PasteResult(
        files: const [],
        notes: '',
        issues: [
          ...issues,
          const Issue.error(
            'paste.too-many',
            'more than 200 files in one paste',
          ),
        ],
      );
    }

    final fileIssues = List.of(_checkPath(path, typeFolders, headerLine));
    var body = lines.sublist(i + 1, end);
    final fence = _wrappingFence(body);
    if (fence != null &&
        body.take(fence.first).every((l) => l.trim().isEmpty)) {
      body = body.sublist(fence.first + 1, fence.last);
      fileIssues.add(
        Issue.info(
          'paste.fenced-file',
          'removed a code fence around "$path"',
          line: headerLine,
        ),
      );
    }
    if (!seen.add(path.toLowerCase())) {
      fileIssues.add(
        Issue.error(
          'paste.duplicate',
          '"$path" appears more than once (case is ignored)',
          line: headerLine,
        ),
      );
    }
    final content = '${body.join('\n').trimRight()}\n';
    files.add(
      PasteFile(
        path: path,
        content: content,
        headerLine: headerLine,
        issues: fileIssues,
      ),
    );
    i = end + 1;
  }

  return PasteResult(
    files: files,
    notes: outside.join('\n').trim(),
    issues: issues,
  );
}
