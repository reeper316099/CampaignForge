/// Refuses network access from Dart code in this app.
///
/// What this covers and what it does not is written down in `docs/SECURITY.md`.
library;

import 'dart:io';
import 'dart:isolate';

/// Thrown when any code tries to open a network connection.
class NetworkBlockedError extends Error {
  /// Records which operation was refused.
  NetworkBlockedError(this.operation);

  /// The blocked call, for the error message.
  final String operation;

  @override
  String toString() =>
      'NetworkBlockedError: $operation is not allowed. '
      'Campaign Forge never uses the network.';
}

/// Makes every `HttpClient()` fail. This also stops `Image.network`.
class _DenyHttpOverrides extends HttpOverrides {
  /// Refuses to build a client at all, so no request can even start.
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      throw NetworkBlockedError('HttpClient');
}

/// Makes plain TCP connects and listens fail.
///
/// `base`/`final` class modifiers limit who may subclass; IOOverrides is
/// declared so that subclasses must use one of them.
final class _DenyIOOverrides extends IOOverrides {
  /// Refuses `Socket.connect`.
  @override
  Future<Socket> socketConnect(
    Object? host,
    int port, {
    Object? sourceAddress,
    int sourcePort = 0,
    Duration? timeout,
  }) => throw NetworkBlockedError('Socket.connect');

  /// Refuses `Socket.startConnect`.
  @override
  Future<ConnectionTask<Socket>> socketStartConnect(
    Object? host,
    int port, {
    Object? sourceAddress,
    int sourcePort = 0,
  }) => throw NetworkBlockedError('Socket.startConnect');

  /// Refuses `ServerSocket.bind`, so the app never listens either.
  @override
  Future<ServerSocket> serverSocketBind(
    Object? address,
    int port, {
    int backlog = 0,
    bool v6Only = false,
    bool shared = false,
  }) => throw NetworkBlockedError('ServerSocket.bind');
}

/// Installs the block for the current isolate. Call before anything else.
void installNetworkBlock() {
  HttpOverrides.global = _DenyHttpOverrides();
  IOOverrides.global = _DenyIOOverrides();
}

/// Runs [work] on a background isolate that has the same network block.
///
/// An isolate is a separate Dart thread with its own memory, so the overrides
/// set in `main` do not carry over. All background work must go through here.
Future<T> runBlockedIsolate<T>(T Function() work) => Isolate.run(() {
  installNetworkBlock();
  return work();
});
