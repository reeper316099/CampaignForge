// Writes a synthetic campaign for speed tests and demos. All text is made up.
//
// Usage: dart run tool/gen_campaign.dart <empty folder> [count]
import 'dart:io';
import 'dart:math';

const _words = [
  'amber', 'brine', 'cinder', 'drift', 'ember', 'fallow', 'gloam', 'harbor', //
  'iron', 'juniper', 'kettle', 'lantern', 'moss', 'nettle', 'orchard', 'peat',
  'quarry', 'rush', 'slate', 'thistle', 'umber', 'vellum', 'willow', 'yarrow',
];

const _types = [
  ('npc', 'npcs'),
  ('location', 'locations'),
  ('faction', 'factions'),
  ('note', 'notes'),
];

/// Fills [root] with `campaign.yaml` and [count] linked entities.
void generateCampaign(String root, {int count = 2000, int seed = 1}) {
  final random = Random(seed);
  String word() => _words[random.nextInt(_words.length)];
  String sentence() => List.generate(12, (_) => word()).join(' ');
  String refOf(int i) => '${_types[i % _types.length].$1}/entry-$i';

  Directory(root).createSync(recursive: true);
  File('$root/campaign.yaml').writeAsStringSync(
    'forge: 1\nid: "00000000-0000-4000-8000-000000000000"\n'
    'title: "Synthetic"\npack: "generic"\npack_version: 1\n'
    'created: "2026-01-01T00:00:00Z"\ndescription: "Generated test data"\n',
  );
  for (final (_, folder) in _types) {
    Directory('$root/entities/$folder').createSync(recursive: true);
  }
  for (var i = 0; i < count; i++) {
    final (type, folder) = _types[i % _types.length];
    final links = [
      for (var n = 0; n < 3; n++) '"${refOf(random.nextInt(count))}"',
    ];
    final body = [
      for (var n = 0; n < 4; n++) '${sentence()}.',
      'See [[${refOf(random.nextInt(count))}]].',
      '> [!dm]\n> ${sentence()}.',
    ].join('\n\n');
    File('$root/entities/$folder/entry-$i.md').writeAsStringSync(
      '---\nforge: 1\ntype: "$type"\nid: "entry-$i"\n'
      'name: "${word()} ${word()} $i"\nsummary: "${sentence()}"\n'
      'tags: ["${word()}", "${word()}"]\nvisibility: "dm"\n'
      'links: [${links.join(', ')}]\n---\n$body\n',
    );
  }
}

/// Command line entry point.
void main(List<String> args) {
  if (args.isEmpty) {
    stderr.writeln('usage: dart run tool/gen_campaign.dart <folder> [count]');
    exitCode = 64;
    return;
  }
  final target = Directory(args[0]);
  // Refuse to write into a folder that already holds something.
  if (target.existsSync() && target.listSync().isNotEmpty) {
    stderr.writeln('${args[0]} is not empty');
    exitCode = 73;
    return;
  }
  generateCampaign(
    args[0],
    count: int.tryParse(args.elementAtOrNull(1) ?? '') ?? 2000,
  );
}
