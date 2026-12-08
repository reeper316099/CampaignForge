/// One problem found while reading untrusted or hand-edited content.
library;

/// How serious an [Issue] is.
enum Severity {
  /// The item cannot be accepted.
  error,

  /// Allowed, but the user should look.
  warning,

  /// Something was normalized or ignored.
  info,
}

/// A message about a file, with the line number when known.
class Issue {
  /// Creates an issue. [code] is a stable id used by tests and fix requests.
  const Issue(this.severity, this.code, this.message, {this.line});

  /// Shorthand for an error.
  const Issue.error(this.code, this.message, {this.line})
    : severity = Severity.error;

  /// Shorthand for a warning.
  const Issue.warning(this.code, this.message, {this.line})
    : severity = Severity.warning;

  /// Shorthand for an informational note.
  const Issue.info(this.code, this.message, {this.line})
    : severity = Severity.info;

  /// Seriousness.
  final Severity severity;

  /// Stable machine-readable id, such as `yaml.alias`.
  final String code;

  /// Human-readable explanation.
  final String message;

  /// 1-based line in the file, if known.
  final int? line;

  /// Formats the issue for logs and test failures.
  @override
  String toString() =>
      '${severity.name} $code${line == null ? '' : ' (line $line)'}: $message';
}

/// True if any issue in [issues] blocks acceptance.
bool hasErrors(Iterable<Issue> issues) =>
    issues.any((i) => i.severity == Severity.error);
