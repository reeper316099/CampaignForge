/// Reads every entity file into index entries, in a background isolate.
library;

import '../domain/campaign/entity_model.dart';
import '../domain/format/issue.dart';
import '../domain/pack/pack_model.dart';
import 'campaign_files.dart';
import 'network_block.dart';

/// Files read so far out of the total.
typedef IndexProgress = ({int done, int total});

/// Everything found by a scan.
typedef ScanResult = ({
  List<EntityEntry> entries,
  List<BrokenFile> broken,
  List<Issue> notices,
});

/// Reads one entity file. Both results are null if the file is gone.
({EntityEntry? entry, BrokenFile? broken}) readEntityFile(
  CampaignFiles files,
  PackDefinition pack,
  String path,
) {
  try {
    final content = files.readSync(path);
    if (content == null) return (entry: null, broken: null);
    return readEntry(
      pack: pack,
      path: path,
      content: content,
      modified: files.file(path).lastModifiedSync(),
    );
  } on RefusedFile catch (e) {
    return (
      entry: null,
      broken: (path: path, issues: [Issue.error('file.refused', e.reason)]),
    );
  } on Exception catch (e) {
    // Such as a permissions problem on one file; the rest still load.
    return (
      entry: null,
      broken: (path: path, issues: [Issue.error('file.read', '$e')]),
    );
  }
}

/// The synchronous scan that runs inside the isolate.
ScanResult scanCampaign(
  String root,
  PackDefinition pack, [
  void Function(IndexProgress)? report,
]) {
  final files = CampaignFiles(root);
  final (:paths, :skipped) = files.listEntities();
  final entries = <EntityEntry>[];
  final broken = <BrokenFile>[];
  for (var i = 0; i < paths.length; i++) {
    final result = readEntityFile(files, pack, paths[i]);
    if (result.entry case final entry?) entries.add(entry);
    if (result.broken case final bad?) broken.add(bad);
    if ((i + 1) % 100 == 0 || i + 1 == paths.length) {
      report?.call((done: i + 1, total: paths.length));
    }
  }
  return (entries: entries, broken: broken, notices: skipped);
}

/// A closure builder at top level, so it captures only sendable values.
ScanResult Function(void Function(IndexProgress)) _scanTask(
  String root,
  PackDefinition pack,
) =>
    (report) => scanCampaign(root, pack, report);

/// Runs [scanCampaign] off the UI thread. Returns null if cancelled.
Future<ScanResult?> scanInBackground(
  String root,
  PackDefinition pack, {
  void Function(IndexProgress)? onProgress,
  CancelToken? cancel,
}) => runBlockedWorker<ScanResult, IndexProgress>(
  _scanTask(root, pack),
  onProgress: onProgress,
  cancel: cancel,
);
