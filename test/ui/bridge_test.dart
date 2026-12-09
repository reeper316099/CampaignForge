import 'dart:io';

import 'package:campaign_forge/domain/format/entity_ref.dart';
import 'package:campaign_forge/domain/format/markdown/model.dart';
import 'package:campaign_forge/domain/format/markdown/normalize.dart';
import 'package:campaign_forge/domain/format/markdown/parser.dart';
import 'package:campaign_forge/domain/format/markdown/writer.dart';
import 'package:campaign_forge/ui/editor/bridge.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/random_markdown.dart';

String _name(EntityRef ref) => 'Name of ${ref.slug}';

/// Sends blocks into the editor's document and back.
List<Block> _through(List<Block> blocks) =>
    blocksFromDocument(documentFromBlocks(blocks, _name));

String _shape(List<Block> blocks) => describeBlocks(normalizeBlocks(blocks));

void main() {
  test('every allowed construct survives the editor', () {
    final source = File('test/fixtures/markdown/every-construct.md')
        .readAsStringSync();
    final body = parseMarkdown(source);
    expect(body.unsupported, isEmpty);
    expect(_shape(_through(body.blocks)), _shape(body.blocks));
    // The file the app would write is the same with or without the editor.
    expect(
      writeMarkdownChecked(_through(body.blocks)),
      writeMarkdownChecked(body.blocks),
    );
  });

  test('5,000 random bodies survive the editor', () {
    for (var seed = 0; seed < 5000; seed++) {
      // Start from what reading a saved file gives.
      final blocks = parseMarkdown(writeMarkdown(RandomMarkdown(seed).body()))
          .blocks;
      expect(_shape(_through(blocks)), _shape(blocks), reason: 'seed $seed');
    }
  });

  test('link text follows edits', () {
    const ref = EntityRef('npc', 'marta');
    final document = documentFromBlocks(const [
      Paragraph([WikiLink(ref), WikiLink(ref, alias: 'her')]),
    ], _name);
    // Untouched links are written as they were.
    final links = wikiLinksIn(blocksFromDocument(document));
    expect(links.map((l) => l.alias), [null, 'her']);
    // Changing the shown text keeps the link and records the new text.
    final delta = document.root.children.first.delta!.toJson();
    (delta.first as Map<String, Object?>)['insert'] = 'the smith';
    document.root.children.first.updateAttributes({'delta': delta});
    expect(wikiLinksIn(blocksFromDocument(document)).first.alias, 'the smith');
  });

  test('an empty body gives one blank line and writes nothing', () {
    final document = documentFromBlocks(const [], _name);
    expect(document.root.children, hasLength(1));
    expect(writeMarkdownChecked(blocksFromDocument(document)), '');
  });
}
