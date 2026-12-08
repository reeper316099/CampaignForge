import 'dart:io';

import 'package:campaign_forge/data/atomic_write.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  late File target;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('cf_atomic');
    target = File('${dir.path}/nested/entity.md');
  });
  tearDown(() => dir.delete(recursive: true));

  /// Names of everything left next to the target.
  List<String> leftovers() => [
    for (final e in target.parent.listSync()) e.uri.pathSegments.last,
  ];

  test('creates folders, writes, then replaces', () async {
    await atomicWriteString(target, 'one');
    await atomicWriteString(target, 'two ✓');
    expect(await target.readAsString(), 'two ✓');
    expect(leftovers(), ['entity.md']);
  });

  test('a crash before the rename keeps the old file whole', () async {
    await atomicWriteString(target, 'original');
    await expectLater(
      atomicWriteString(
        target,
        'half-finished',
        beforeRename: () async => throw const FileSystemException('crash'),
      ),
      throwsA(isA<FileSystemException>()),
    );
    expect(await target.readAsString(), 'original');
    expect(leftovers(), ['entity.md']);
  });
}
