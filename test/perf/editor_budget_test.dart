import 'package:campaign_forge/domain/format/markdown/parser.dart';
import 'package:campaign_forge/domain/format/markdown/writer.dart';
import 'package:campaign_forge/ui/editor/bridge.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // The work between a pause in typing and the file being written. It runs on
  // the UI thread, so it decides whether a very long entry stutters on save.
  test('a 20,000-word body converts and saves quickly enough', () {
    final paragraph = [
      for (var i = 0; i < 100; i++) i % 20 == 0 ? '**bold**' : 'word',
    ].join(' ');
    final source = List.filled(200, paragraph).join('\n\n');
    final load = Stopwatch()..start();
    final document = documentFromBlocks(
      parseMarkdown(source).blocks,
      (ref) => ref.slug,
    );
    load.stop();
    final save = Stopwatch()..start();
    final text = writeMarkdownChecked(blocksFromDocument(document));
    save.stop();
    // ignore: avoid_print
    print(
      '20k words: load ${load.elapsedMilliseconds} ms, '
      'save ${save.elapsedMilliseconds} ms',
    );
    expect(text, isNotNull);
    // Generous, because test mode is several times slower than a release build.
    expect(save.elapsedMilliseconds, lessThan(2000));
  });
}
