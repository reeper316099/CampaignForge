/// Compares text to a stored file. Set UPDATE_GOLDENS=1 to rewrite the files.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Fails if [actual] differs from `test/fixtures/<name>`.
void expectTextGolden(String actual, String name) {
  final file = File('test/fixtures/$name');
  if (Platform.environment['UPDATE_GOLDENS'] == '1' || !file.existsSync()) {
    file
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(actual);
    return;
  }
  expect(actual, file.readAsStringSync(), reason: 'differs from $name');
}
