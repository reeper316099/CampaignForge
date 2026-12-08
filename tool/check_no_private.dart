// Fails if anything from the local-only folders has been committed.
import 'dart:io';

/// Folders that must never be tracked by git.
const List<String> _private = ['private-fixtures/', 'reference/', 'scratch/'];

/// Asks git for tracked files and reports any inside a private folder.
void main() {
  final result = Process.runSync('git', ['ls-files']);
  if (result.exitCode != 0) {
    stderr.writeln('git ls-files failed: ${result.stderr}');
    exitCode = 2;
    return;
  }
  final leaked = '${result.stdout}'
      .split('\n')
      .where((path) => _private.any(path.startsWith))
      .toList();
  leaked.forEach(stdout.writeln);
  stdout.writeln('${leaked.length} private file(s) tracked.');
  exitCode = leaked.isEmpty ? 0 : 1;
}
