import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('domain code imports no Flutter, UI or file system libraries', () {
    final banned = RegExp(
      r'''^(import|export) ['"](package:flutter|package:material_ui|dart:ui|dart:io)''',
      multiLine: true,
    );
    final offenders = [
      for (final file in Directory('lib/domain').listSync(recursive: true))
        if (file is File && banned.hasMatch(file.readAsStringSync())) file.path,
    ];
    expect(offenders, isEmpty);
  });
}
