/// Whole-campaign actions offered by the dashboard.
library;

import 'dart:io';

import 'package:path/path.dart' as p;

import '../domain/campaign/campaign_model.dart';
import '../domain/format/slug.dart';
import 'campaign_files.dart';

/// The only things in a folder that belong to a campaign. Anything else the
/// user keeps there is never copied or deleted.
const List<String> _ownedFolders = ['entities', 'assets', '.forge'];
const String _infoFile = 'campaign.yaml';

CampaignInfo _readInfo(CampaignFiles files) {
  final source = files.readSync(_infoFile);
  final info = source == null ? null : parseCampaignYaml(source).info;
  if (info == null) {
    throw RefusedFile(_infoFile, 'is missing or damaged');
  }
  return info;
}

/// Copies a folder, skipping links.
Future<void> _copy(Directory from, Directory to) async {
  await to.create(recursive: true);
  await for (final entry in from.list(followLinks: false)) {
    final target = p.join(to.path, p.basename(entry.path));
    if (entry is Directory) {
      await _copy(entry, Directory(target));
    } else if (entry is File) {
      await entry.copy(target);
    }
  }
}

/// Makes a copy beside the original with a new id and title. Backups and trash
/// are not copied. Returns the new folder.
Future<String> duplicateCampaign(String path) async {
  final source = CampaignFiles(path);
  final info = _readInfo(source);
  final parent = p.dirname(source.root);
  final taken = {
    await for (final entry in Directory(parent).list(followLinks: false))
      p.basename(entry.path).toLowerCase(),
  };
  final folder = uniqueSlug(
    slugify('${p.basename(source.root)}-copy'),
    taken.contains,
  );
  final copy = CampaignFiles(p.join(parent, folder));
  await Directory(copy.root).create();
  for (final name in ['entities', 'assets']) {
    final from = source.directory(name);
    if (await from.exists()) await _copy(from, copy.directory(name));
  }
  await copy.directory('.forge').create();
  final provenance = source.file('.forge/provenance.json');
  if (await provenance.exists()) {
    await provenance.copy(copy.file('.forge/provenance.json').path);
  }
  await copy.write(
    _infoFile,
    writeCampaignYaml(
      CampaignInfo(
        id: newUuid(),
        title: '${info.title} (copy)',
        packId: info.packId,
        packVersion: info.packVersion,
        created: DateTime.now().toUtc().toIso8601String(),
        description: info.description,
        cover: info.cover,
        brief: info.brief,
        extra: info.extra,
      ),
    ),
  );
  return copy.root;
}

/// Permanently deletes a campaign's own files, then the folder if that left it
/// empty. Returns the names of anything else that stayed.
Future<List<String>> deleteCampaignFiles(String path) async {
  final files = CampaignFiles(path);
  // Refuse unless this really is a campaign folder.
  _readInfo(files);
  for (final name in _ownedFolders) {
    // A link is removed itself; what it points to is never entered.
    final full = p.join(files.root, name);
    switch (FileSystemEntity.typeSync(full, followLinks: false)) {
      case FileSystemEntityType.link:
        await Link(full).delete();
      case FileSystemEntityType.directory:
        await Directory(full).delete(recursive: true);
      default:
        break;
    }
  }
  await files.delete(_infoFile);
  final root = Directory(files.root);
  final left = [
    await for (final entry in root.list(followLinks: false))
      p.basename(entry.path),
  ];
  // Finder's hidden file shouldn't keep an empty folder alive.
  if (left.every((name) => name == '.DS_Store')) {
    await root.delete(recursive: true);
    return const [];
  }
  return left..sort();
}
