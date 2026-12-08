import 'dart:io';

import 'package:campaign_forge/data/network_block.dart';
import 'package:flutter_test/flutter_test.dart';

final Matcher _blocked = throwsA(isA<NetworkBlockedError>());

void main() {
  setUp(installNetworkBlock);
  tearDown(() {
    HttpOverrides.global = null;
    IOOverrides.global = null;
  });

  test('creating any HttpClient is refused', () {
    expect(HttpClient.new, _blocked);
    expect(() => HttpClient(context: SecurityContext()), _blocked);
  });

  test('plain sockets cannot connect or listen', () {
    // Loopback addresses, so a broken block still never leaves this machine.
    expect(() => Socket.connect('127.0.0.1', 9), _blocked);
    expect(() => Socket.startConnect('127.0.0.1', 9), _blocked);
    expect(() => ServerSocket.bind('127.0.0.1', 0), _blocked);
  });

  test('background isolates started the approved way are blocked', () async {
    final outcome = await runBlockedIsolate(() {
      try {
        HttpClient();
        return 'allowed';
      } on NetworkBlockedError {
        return 'blocked';
      }
    });
    expect(outcome, 'blocked');
  });
}
