import 'package:flutter_test/flutter_test.dart';

import '../../tool/check_no_network.dart';

void main() {
  test('flags each thing the runtime block cannot stop', () {
    for (final line in [
      'await SecureSocket.connect(host, 443);',
      'await RawSocket.connect(host, 80);',
      'await RawDatagramSocket.bind(a, 0);',
      'await WebSocket.connect(url);',
      'Image.network(url)',
      "import 'package:http/http.dart';",
      'await Isolate.run(work);',
      'HttpOverrides.global = null;',
    ]) {
      expect(findViolations('lib/x.dart', line), isNotEmpty, reason: line);
    }
  });

  test('ignores comments, ordinary code and the block itself', () {
    expect(findViolations('lib/x.dart', '// RawSocket is banned'), isEmpty);
    expect(findViolations('lib/x.dart', 'runBlockedIsolate(work);'), isEmpty);
    expect(
      findViolations('lib/data/network_block.dart', 'Isolate.run(work);'),
      isEmpty,
    );
  });
}
