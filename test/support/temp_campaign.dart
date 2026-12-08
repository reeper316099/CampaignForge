/// Throwaway campaigns for data layer tests.
library;

import 'dart:io';

import 'package:campaign_forge/data/campaign_repo.dart';
import 'package:campaign_forge/data/transaction.dart';
import 'package:campaign_forge/domain/pack/pack_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'packs.dart';

/// The shipped generic pack.
final PackDefinition genericPack = shippedPack('generic');

/// A folder deleted after the test.
Directory tempFolder() {
  final dir = Directory.systemTemp.createTempSync('forge_test_');
  addTearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });
  return dir;
}

/// A fresh empty campaign.
Future<CampaignRepo> newCampaign() async {
  final repo = await CampaignRepo.create(
    parent: tempFolder(),
    pack: genericPack,
    title: 'Test Campaign',
  );
  addTearDown(repo.close);
  return repo;
}

/// Writes a file behind the app's back.
void writeRaw(CampaignRepo repo, String path, String content) {
  final file = File(p.join(repo.files.root, path));
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(content);
}

/// Reads a file directly, or null.
String? readRaw(CampaignRepo repo, String path) {
  final file = File(p.join(repo.files.root, path));
  return file.existsSync() ? file.readAsStringSync() : null;
}

/// A minimal NPC file.
String npc(String id, {String extra = '', String body = ''}) =>
    '---\nforge: 1\ntype: "npc"\nid: "$id"\nname: "Name $id"\n'
    'summary: "About $id"\n$extra---\n$body';

/// Opens the folder again, as after restarting the app.
Future<CampaignRepo> reopen(
  CampaignRepo repo, {
  FaultHook? fault,
  DateTime Function()? now,
}) async {
  final result = await CampaignRepo.open(
    repo.files.root,
    (_) => genericPack,
    fault: fault,
    now: now,
  );
  final opened = switch (result) {
    Opened(:final repo) => repo,
    OpenFailed(:final issues) => throw StateError('$issues'),
    OpenCancelled() => throw StateError('cancelled'),
  };
  addTearDown(opened.close);
  return opened;
}
