import 'dart:io';

import 'package:campaign_forge/data/backups.dart';
import 'package:campaign_forge/data/campaign_files.dart';
import 'package:campaign_forge/data/transaction.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../support/temp_campaign.dart';

void main() {
  late CampaignFiles files;
  late Backups backups;

  setUp(() {
    files = CampaignFiles(tempFolder().path);
    backups = Backups(files);
    for (final (name, text) in [('a.md', 'a1'), ('b.md', 'b1')]) {
      File(p.join(files.root, name)).writeAsStringSync(text);
    }
  });

  const changes = <String, String?>{'a.md': 'a2', 'c.md': 'c2', 'b.md': null};

  List<String?> state() => [
    for (final name in ['a.md', 'b.md', 'c.md']) files.readSync(name),
  ];

  /// Stops after [after] files without rolling back, like a killed process.
  Future<void> crash(String after) => expectLater(
    applyChanges(
      files,
      backups,
      'test',
      changes,
      fault: (path) async {
        if (path == after) throw StateError('crash');
      },
      rollBackOnError: false,
    ),
    throwsStateError,
  );

  test('applies every change and leaves no note behind', () async {
    await applyChanges(files, backups, 'test', changes);
    expect(state(), ['a2', null, 'c2']);
    expect(files.exists('.forge/pending.json'), isFalse);
    expect(await recoverChanges(files, backups), isEmpty);
  });

  for (final at in ['a.md', 'c.md', 'b.md']) {
    test('a crash before writing $at is undone at next open', () async {
      await crash(at);
      final issues = await recoverChanges(files, backups);
      expect(state(), ['a1', 'b1', null]);
      expect(issues.single.code, 'recovery.done');
      expect(await recoverChanges(files, backups), isEmpty);
    });
  }

  test('recovery keeps edits made after the crash', () async {
    await crash('b.md');
    await files.write('a.md', 'typed by hand');
    final issues = await recoverChanges(files, backups);
    expect(state(), ['typed by hand', 'b1', null]);
    expect(issues.map((i) => i.code), ['recovery.kept', 'recovery.done']);
  });
}
