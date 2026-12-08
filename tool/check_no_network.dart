// Fails if app code uses something the runtime network block cannot stop.
import 'dart:io';

/// Patterns banned in `lib/`, each with the reason shown to the developer.
final Map<RegExp, String> _banned = {
  RegExp(r'\b(Raw)?SecureSocket\b'): 'TLS sockets bypass the network block',
  RegExp(r'\bSecureServerSocket\b'): 'TLS servers bypass the network block',
  RegExp(r'\bRaw(Server|Datagram)?Socket\b'): 'raw sockets bypass the block',
  RegExp(r'\bWebSocket\b'): 'no network connections',
  RegExp(r'\bInternetAddress\.lookup\b'): 'DNS lookups bypass the block',
  RegExp(r'\bNetworkImage\b|\bImage\.network\b'): 'no remote images',
  RegExp(r'package:http/'): 'no HTTP client packages',
  RegExp(r'\bIsolate\.(run|spawn)\b|\bcompute\('):
      'use runBlockedIsolate so the new isolate is blocked too',
  RegExp(r'\b(Http|IO)Overrides\.(global\s*=|runZoned|runWithIOOverrides)'):
      'only network_block.dart may change overrides',
};

/// The one file allowed to touch isolates and overrides.
const String _allowedFile = 'network_block.dart';

/// Returns one message per banned use found in [source].
List<String> findViolations(String path, String source) {
  if (path.endsWith(_allowedFile)) return const [];
  final lines = source.split('\n');
  return [
    for (var i = 0; i < lines.length; i++)
      if (!lines[i].trimLeft().startsWith('//'))
        for (final rule in _banned.entries)
          if (rule.key.hasMatch(lines[i])) '$path:${i + 1}: ${rule.value}',
  ];
}

/// Scans every Dart file under `lib/`.
void main() {
  final problems = [
    for (final file in Directory('lib').listSync(recursive: true))
      if (file is File && file.path.endsWith('.dart'))
        ...findViolations(file.path, file.readAsStringSync()),
  ];
  problems.forEach(stdout.writeln);
  stdout.writeln('${problems.length} network rule violation(s).');
  exitCode = problems.isEmpty ? 0 : 1;
}
