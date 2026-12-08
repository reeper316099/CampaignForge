/// Notices edits made outside the app.
library;

import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:watcher/watcher.dart';

/// Batches file system events for one campaign.
class CampaignWatcher {
  /// Watches [root]; events closer together than [quiet] arrive as one batch.
  CampaignWatcher(this.root, {this.quiet = const Duration(milliseconds: 300)});

  /// Campaign folder.
  final String root;

  /// How long things must be calm before a batch is sent.
  final Duration quiet;

  final StreamController<Set<String>> _batches = StreamController.broadcast();
  final Set<String> _pending = {};
  StreamSubscription<WatchEvent>? _events;
  Timer? _timer;

  /// Relative paths that changed.
  Stream<Set<String>> get batches => _batches.stream;

  /// False once watching has failed; the UI then offers a Refresh button.
  bool get isWatching => _events != null;

  /// Starts watching. Returns false if the system can't watch this folder.
  Future<bool> start() async {
    try {
      // Events report real paths, so compare against the real path.
      final real = await Directory(root).resolveSymbolicLinks();
      final watcher = DirectoryWatcher(real);
      _events = watcher.events.listen(
        (event) => _add(p.relative(event.path, from: real)),
        onError: (Object _) => unawaited(_cancel()),
      );
      await watcher.ready.timeout(const Duration(seconds: 10));
      return isWatching;
    } on Exception {
      await _cancel();
      return false;
    }
  }

  /// Queues a change if it is a file the app cares about.
  void _add(String relative) {
    final path = p.posix.joinAll(p.split(relative));
    final hidden = p.posix.basename(path).startsWith('.');
    final wanted =
        path == 'campaign.yaml' ||
        (path.startsWith('entities/') && !path.endsWith('.tmp'));
    if (hidden || !wanted) return;
    _pending.add(path);
    _timer?.cancel();
    _timer = Timer(quiet, () {
      _batches.add(Set.of(_pending));
      _pending.clear();
    });
  }

  Future<void> _cancel() async {
    final events = _events;
    _events = null;
    await events?.cancel();
  }

  /// Stops watching for good.
  Future<void> stop() async {
    _timer?.cancel();
    await _cancel();
    await _batches.close();
  }
}
