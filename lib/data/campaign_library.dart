/// The list of campaigns shown on the dashboard, stored as `campaigns.json`.
///
/// Listing reads only each campaign's small `campaign.yaml`. Entries, images and
/// provenance are not touched until the user opens that campaign, so the counts
/// shown are the ones remembered from the last time it was open.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../domain/campaign/campaign_model.dart';
import '../domain/campaign/provenance.dart';
import 'atomic_write.dart';
import 'campaign_files.dart';
import 'campaign_repo.dart';

/// Numbers remembered from the last time a campaign was open.
typedef CampaignStats = ({Map<String, int> counts, int toReview});

/// What `campaigns.json` keeps for one campaign.
class _Record {
  _Record(this.path, {this.title, this.lastOpened, this.stats});

  final String path;
  String? title;
  DateTime? lastOpened;
  CampaignStats? stats;

  Map<String, Object?> toJson() => {
    'path': path,
    'title': ?title,
    'lastOpened': ?lastOpened?.toUtc().toIso8601String(),
    'counts': ?stats?.counts,
    'toReview': ?stats?.toReview,
  };

  static _Record? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final path = json['path'];
    if (path is! String || path.isEmpty) return null;
    final counts = json['counts'];
    final toReview = json['toReview'];
    return _Record(
      path,
      title: switch (json['title']) {
        final String s => s,
        _ => null,
      },
      lastOpened: switch (json['lastOpened']) {
        final String s => DateTime.tryParse(s),
        _ => null,
      },
      stats: counts is Map<String, Object?> && toReview is int
          ? (
              counts: {
                for (final e in counts.entries)
                  if (e.value case final int n) e.key: n,
              },
              toReview: toReview,
            )
          : null,
    );
  }
}

/// One dashboard card.
class CampaignCard {
  /// Creates a card.
  const CampaignCard({
    required this.path,
    required this.title,
    this.info,
    this.problem,
    this.lastOpened,
    this.stats,
  });

  /// Campaign folder.
  final String path;

  /// From `campaign.yaml`, else the remembered title, else the folder name.
  final String title;

  /// Contents of `campaign.yaml`, or null when there is a [problem].
  final CampaignInfo? info;

  /// Why the campaign can't be read, such as a moved folder.
  final String? problem;

  /// When it was last opened.
  final DateTime? lastOpened;

  /// Remembered numbers, or null if never opened here.
  final CampaignStats? stats;
}

/// Reads and updates the campaign list in one app data folder.
class CampaignLibrary {
  /// Uses `campaigns.json` inside [directory].
  CampaignLibrary(Directory directory, {DateTime Function()? now})
    : file = File(p.join(directory.path, 'campaigns.json')),
      _now = now ?? DateTime.now;

  /// The list file.
  final File file;

  final DateTime Function() _now;
  Future<void> _queue = Future.value();

  /// Set if the list was damaged and had to be set aside.
  String? warning;

  Future<List<_Record>> _read() async {
    if (!await file.exists()) return [];
    try {
      final json = jsonDecode(await file.readAsString());
      if (json is List<Object?>) {
        return [for (final item in json) ?_Record.fromJson(item)];
      }
      throw const FormatException('not a list');
    } on FormatException {
      final aside = '${file.path}.damaged';
      await file.copy(aside);
      warning =
          'The campaign list was unreadable. Your campaign folders are not '
          'affected; add them again. The old list was copied to $aside.';
      return [];
    }
  }

  /// Applies [edit] to the stored list; calls are queued so none are lost.
  Future<void> _update(void Function(List<_Record> records) edit) {
    final result = _queue.then((_) async {
      final records = await _read();
      edit(records);
      await atomicWriteString(
        file,
        '${const JsonEncoder.withIndent('  ').convert([for (final r in records) r.toJson()])}\n',
      );
    });
    _queue = result.catchError((Object _) {});
    return result;
  }

  static _Record _find(List<_Record> records, String path) {
    final full = p.normalize(p.absolute(path));
    for (final record in records) {
      if (p.equals(record.path, full)) return record;
    }
    final record = _Record(full);
    records.add(record);
    return record;
  }

  /// Every listed campaign. Reads one small file per campaign and nothing else.
  Future<List<CampaignCard>> cards() async {
    await _queue;
    return [for (final record in await _read()) _card(record)];
  }

  CampaignCard _card(_Record record) {
    CampaignInfo? info;
    String? problem;
    try {
      if (!Directory(record.path).existsSync()) {
        problem = 'the folder was not found';
      } else {
        final source = CampaignFiles(record.path).readSync('campaign.yaml');
        if (source == null) {
          problem = 'there is no campaign.yaml in the folder';
        } else {
          info = parseCampaignYaml(source).info;
          if (info == null) problem = 'campaign.yaml is damaged';
        }
      }
    } on RefusedFile catch (e) {
      problem = '$e';
    } on FileSystemException catch (e) {
      problem = e.message;
    }
    return CampaignCard(
      path: record.path,
      title: info?.title ?? record.title ?? p.basename(record.path),
      info: info,
      problem: problem,
      lastOpened: record.lastOpened,
      stats: record.stats,
    );
  }

  /// Lists a campaign folder, if it isn't listed already.
  Future<void> add(String path) => _update((records) => _find(records, path));

  /// Takes a campaign off the list. Its files are not touched.
  Future<void> remove(String path) => _update(
    (records) => records.removeWhere(
      (r) => p.equals(r.path, p.normalize(p.absolute(path))),
    ),
  );

  /// Remembers an open campaign's numbers. Call after opening it, with [opened]
  /// true, and again before closing it.
  Future<void> remember(CampaignRepo repo, {bool opened = false}) {
    final title = repo.info.title;
    final stats = (
      counts: repo.index.countsByType,
      toReview: repo.index.entries
          .where((e) => repo.originOf(e.ref) == Origin.aiDraft)
          .length,
    );
    return _update((records) {
      final record = _find(records, repo.files.root)
        ..title = title
        ..stats = stats;
      if (opened) record.lastOpened = _now();
    });
  }
}
