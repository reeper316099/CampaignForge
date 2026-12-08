/// Safety checks for file paths that come from untrusted input.
library;

import 'package:path/path.dart' as p;

import 'slug.dart';

/// Longest allowed single path segment.
const int maxSegmentLength = 100;

/// Result of [checkRelativePath]. A `sealed` class has a fixed set of
/// subtypes, so a `switch` must handle every case.
sealed class PathCheck {
  const PathCheck();
}

/// The path is safe to use inside a campaign folder.
final class SafePath extends PathCheck {
  /// Holds the `/`-separated segments.
  const SafePath(this.segments);

  /// Path parts in order.
  final List<String> segments;

  /// The segments joined with `/`.
  String get path => segments.join('/');
}

/// The path must be rejected.
final class UnsafePath extends PathCheck {
  /// Says why.
  const UnsafePath(this.reason);

  /// Explanation shown to the user.
  final String reason;
}

/// Checks a `/`-separated relative path against every rule, on every OS.
///
/// The rules are the same everywhere so a campaign made on one system opens on
/// another.
PathCheck checkRelativePath(String raw) {
  if (raw.isEmpty) return const UnsafePath('the path is empty');
  if (raw.runes.any((c) => c < 0x20 || (c >= 0x7F && c <= 0x9F))) {
    return const UnsafePath('control characters are not allowed');
  }
  if (raw.startsWith(r'\\') || raw.startsWith('//')) {
    return const UnsafePath('network (UNC) paths are not allowed');
  }
  if (raw.contains(r'\')) {
    return const UnsafePath('backslashes are not allowed; use /');
  }
  if (raw.startsWith('/')) {
    return const UnsafePath('absolute paths are not allowed');
  }
  if (RegExp('^[A-Za-z]:').hasMatch(raw)) {
    return const UnsafePath('drive letters are not allowed');
  }
  final segments = raw.split('/');
  for (final segment in segments) {
    if (segment.isEmpty) return const UnsafePath('empty path segment');
    if (segment == '.' || segment == '..') {
      return const UnsafePath('"." and ".." segments are not allowed');
    }
    if (segment.length > maxSegmentLength) {
      return const UnsafePath('a name is longer than 100 characters');
    }
    if (segment.endsWith('.') || segment.endsWith(' ')) {
      return const UnsafePath('names cannot end with a dot or a space');
    }
    if (RegExp('[<>:"|?*]').hasMatch(segment)) {
      return const UnsafePath('names cannot contain < > : " | ? *');
    }
    // Windows treats "con.md" and "CON .txt" as the CON device too.
    final stem = segment.split('.').first.trimRight();
    if (windowsReservedName.hasMatch(stem)) {
      return UnsafePath('"$stem" is a reserved name on Windows');
    }
  }
  return SafePath(segments);
}

/// Joins a checked path onto [root] and confirms the result stays inside it.
///
/// Returns null if the path is unsafe or would escape (the "zip-slip" attack).
/// This is a text check; refusing symlinks is the file layer's job.
String? resolveInside(String root, String relative, {p.Context? context}) {
  final paths = context ?? p.context;
  final check = checkRelativePath(relative);
  if (check is! SafePath) return null;
  final base = paths.normalize(paths.absolute(root));
  final joined = paths.normalize(paths.joinAll([base, ...check.segments]));
  return paths.isWithin(base, joined) ? joined : null;
}

/// Returns the paths that collide with an earlier one when case is ignored.
List<String> caseInsensitiveDuplicates(Iterable<String> paths) {
  final seen = <String>{};
  return [
    for (final path in paths)
      if (!seen.add(path.toLowerCase())) path,
  ];
}
