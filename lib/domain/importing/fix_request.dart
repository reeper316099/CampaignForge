/// The message a user copies back to their AI to repair a broken reply.
library;

import '../format/issue.dart';
import 'import_session.dart';

const String _reminder =
    'Some files in your last reply could not be imported. Each file must be '
    'between a "=====FORGE FILE: entities/<folder>/<id>.md=====" line and an '
    '"=====END FORGE FILE=====" line, with YAML front matter between two "---" '
    'lines and every YAML string in double quotes. The id must match the file '
    'name. Line numbers below count from the first line of the file.';

String _line(Issue issue) =>
    '- ${issue.line == null ? '' : 'line ${issue.line}: '}${issue.message}';

/// The message for everything that failed in [session], or '' if nothing did.
/// The same session always gives the same text.
String buildFixRequest(ImportSession session) {
  final failed = session.of(ItemKind.invalid).toList();
  final general = session.issues
      .where((i) => i.severity == Severity.error)
      .toList();
  if (failed.isEmpty && general.isEmpty) return '';
  final parts = [
    _reminder,
    if (general.isNotEmpty)
      'Problems with the reply as a whole (line numbers count from the first '
          'line of the reply):\n${general.map(_line).join('\n')}',
    for (final item in failed)
      [
        'File: ${item.path}',
        ...item.issues.where((i) => i.severity == Severity.error).map(_line),
        if (item.original.isNotEmpty)
          'Original text:\n=====FORGE FILE: ${item.path}=====\n'
              '${item.original.trimRight()}\n=====END FORGE FILE=====',
      ].join('\n'),
    'Reply with corrected file blocks for ONLY these files.',
  ];
  return '${parts.join('\n\n')}\n';
}
