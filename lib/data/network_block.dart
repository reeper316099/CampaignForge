/// Refuses network access from Dart code in this app.
///
/// What this covers and what it does not is written down in `docs/SECURITY.md`.
library;

import 'dart:async';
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
Future<T> runBlockedIsolate<T>(FutureOr<T> Function() work) => Isolate.run(() {
  installNetworkBlock();
  return work();
});

/// Lets the caller stop a background task.
class CancelToken {
  final Completer<void> _done = Completer<void>();

  /// Asks the task to stop.
  void cancel() {
    if (!_done.isCompleted) _done.complete();
  }

  /// True once [cancel] was called.
  bool get isCancelled => _done.isCompleted;
}

/// A progress message from a worker.
class _Progress<P> {
  _Progress(this.value);
  final P value;
}

/// A worker's result.
class _Done<T> {
  _Done(this.value);
  final T value;
}

/// Entry point of a worker isolate: block the network, run, send the result.
void _workerMain<T, P>(
  (SendPort, T Function(void Function(P) report)) message,
) {
  installNetworkBlock();
  final (port, work) = message;
  port.send(_Done<T>(work((value) => port.send(_Progress<P>(value)))));
}

/// Like [runBlockedIsolate], with progress reports and cancellation.
///
/// Returns null if cancelled. [work] must not capture objects that can't be
/// sent to another isolate, such as open files or widgets.
Future<T?> runBlockedWorker<T, P>(
  T Function(void Function(P) report) work, {
  void Function(P value)? onProgress,
  CancelToken? cancel,
}) async {
  if (cancel?.isCancelled ?? false) return null;
  final port = ReceivePort();
  // The exit message is null and errors arrive as a list on the same port.
  final isolate = await Isolate.spawn(
    _workerMain<T, P>,
    (port.sendPort, work),
    onExit: port.sendPort,
    onError: port.sendPort,
  );
  if (cancel != null) {
    unawaited(
      cancel._done.future.then(
        (_) => isolate.kill(priority: Isolate.immediate),
      ),
    );
  }
  try {
    await for (final Object? message in port) {
      switch (message) {
        case _Progress<P>(:final value):
          onProgress?.call(value);
        case _Done<T>(:final value):
          return (cancel?.isCancelled ?? false) ? null : value;
        case final List<Object?> error:
          throw StateError('background task failed: ${error.firstOrNull}');
        case null:
          return null;
        default:
          break;
      }
    }
    return null;
  } finally {
    port.close();
  }
}
