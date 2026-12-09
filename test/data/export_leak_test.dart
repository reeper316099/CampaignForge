// The leak test: a made-up campaign hides a unique secret word in every place a
// secret can live, and no player-safe output may contain any of them.
//
// Every secret starts with "qzx". The test also exports for the DM, where the
// secrets must show up: that proves the scanner can actually see them.
import 'dart:io';
import 'dart:typed_data';

import 'package:campaign_forge/data/campaign_export.dart';
import 'package:campaign_forge/data/campaign_repo.dart';
import 'package:campaign_forge/domain/export/export_core.dart';
import 'package:campaign_forge/domain/export/pdf_writer.dart';
import 'package:campaign_forge/domain/format/entity_ref.dart';
import 'package:campaign_forge/domain/pack/pack_loader.dart';
import 'package:campaign_forge/domain/pack/pack_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

import '../support/packs.dart';
import '../support/pdf_text.dart';

const attributionText = 'Test attribution: made with open rules.';

/// Every secret and where it hides.
const secrets = <String, String>{
  'qzxbody': 'a [!dm] block in a visible entry',
  'qzxdmimagealt': 'alt text of a picture inside a [!dm] block',
  'qzxnpcsecret': 'dm_only text field (npc secret)',
  'qzxmotive': 'dm_only text field (npc motivation)',
  'qzxstring': 'dm_only string field',
  'qzxtext': 'dm_only text field (dossier)',
  'qzxlist': 'dm_only list field',
  'qzxobject': 'dm_only object field',
  'qzxmapval': 'dm_only map field value',
  'qzxmapkey': 'dm_only map field key',
  'qzxrefslug': 'dm_only ref field',
  'qzxenum': 'dm_only enum field',
  'qzxpinlabel': 'label of a DM only pin',
  'qzxpinnote': 'note of a DM only pin',
  'qzxpinref': 'link of a DM only pin',
  'qzxpinunset': 'pin with no visibility set',
  'qzxcaption': 'caption of a picture on a DM only entry',
  'qzxhiddenimg': 'file name of a picture on a DM only entry',
  'qzxdmimage': 'file name of a picture inside a [!dm] block',
  'qzxlinklabel': 'label of a link to a DM only entry',
  'qzxalias': 'label of a link inside a field',
  'qzxhiddenplace': 'id of a DM only entry (file name and links)',
  'qzxhiddenname': 'name of a DM only entry',
  'qzxsummary': 'summary of a DM only entry linked from a shared one',
  'qzxtagvis': 'tag on a shared entry',
  'qzxhiddentag': 'tag on a DM only entry',
  'qzxunknownvalue': 'unknown front matter key',
  'qzximgprompt': 'image prompt',
  'qzxforge': 'a file inside .forge/',
  'qzxlocref': 'non-secret ref field pointing at a DM only entry',
};

String _png() => 'png';

Uint8List _pngBytes() => Uint8List.fromList(
  img.encodePng(
    img.fill(
      img.Image(width: 8, height: 8),
      color: img.ColorRgb8(10, 120, 200),
    ),
  ),
);

PackDefinition _leakPack() {
  final files = readPackFiles('generic');
  files['pack.yaml'] = files['pack.yaml']!.replaceFirst(
    'types: [',
    'attribution: "attribution.md"\ntypes: ["dossier", ',
  );
  files['attribution.md'] = attributionText;
  files['types/dossier.yaml'] = '''
key: "dossier"
label: "Dossier"
plural: "dossiers"
icon: "note"
view: "generic"
list_columns: ["name"]
validators: []
fields:
  - {key: "open_text", label: "Open", kind: "text"}
  - {key: "s_string", label: "S string", kind: "string", dm_only: true}
  - {key: "s_text", label: "S text", kind: "text", dm_only: true}
  - {key: "s_list", label: "S list", kind: "list<string>", dm_only: true}
  - key: "s_object"
    label: "S object"
    kind: "object"
    dm_only: true
    fields:
      - {key: "inner", label: "Inner", kind: "string"}
  - {key: "s_map", label: "S map", kind: "map<string,string>", dm_only: true}
  - {key: "s_ref", label: "S ref", kind: "ref", dm_only: true}
  - {key: "s_enum", label: "S enum", kind: "enum", values: ["plain", "qzxenum"], dm_only: true}
example:
  front_matter:
    forge: 1
    type: "dossier"
    id: "example"
    name: "Example"
    summary: "Example."
    visibility: "dm"
  body: |
    Example.
''';
  return switch (loadPack(files)) {
    PackLoaded(:final pack) => pack,
    PackRejected(:final errors) => throw StateError(errors.join('\n')),
  };
}

void _write(String root, String path, String text) {
  File(p.join(root, path))
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(text);
}

/// Builds the made-up campaign on disk and returns its folder.
Future<String> _campaign(Directory tmp, PackDefinition pack) async {
  final repo = await CampaignRepo.create(
    parent: tmp,
    pack: pack,
    title: 'Leak Lab',
  );
  final root = repo.files.root;
  await repo.close();
  for (final name in ['visible', 'qzxhiddenimg', 'qzxdmimage']) {
    File(p.join(root, 'assets', 'images', '$name.${_png()}'))
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(_pngBytes());
  }
  _write(root, '.forge/history.json', '{"note": "qzxforge"}');
  _write(root, 'entities/npcs/marta.md', '''
---
forge: 1
type: "npc"
id: "marta"
name: "Visible Marta"
summary: "Smith of the quay."
tags: ["qzxtagvis"]
visibility: "players"
role: "Smith"
appearance: "Wears medals from [[location/qzxhiddenplace|qzxalias]]."
motivation: "qzxmotive"
secret: "qzxnpcsecret"
location: "location/qzxlocref"
qzxunknownkey: "qzxunknownvalue"
image_prompt: "qzximgprompt"
images:
  - {file: "assets/images/visible.png", caption: "Marta at the forge", alt: "A smith"}
---
Visible body words.

> [!dm]
> qzxbody
>
> ![qzxdmimagealt](assets/images/qzxdmimage.png)

Marta knows [[npc/bob]] and [[location/qzxhiddenplace|qzxlinklabel]].
''');
  _write(root, 'entities/npcs/bob.md', '''
---
forge: 1
type: "npc"
id: "bob"
name: "Visible Bob"
summary: "Friendly."
visibility: "players"
---
Bob waves.
''');
  _write(root, 'entities/locations/qzxhiddenplace.md', '''
---
forge: 1
type: "location"
id: "qzxhiddenplace"
name: "Qzxhiddenname"
summary: "qzxsummary"
tags: ["qzxhiddentag"]
visibility: "dm"
images:
  - {file: "assets/images/qzxhiddenimg.png", caption: "qzxcaption", alt: "qzxcaption"}
---
Nobody may know.
''');
  _write(root, 'entities/dossiers/file1.md', '''
---
forge: 1
type: "dossier"
id: "file1"
name: "Visible Dossier"
summary: "A shared file."
visibility: "players"
open_text: "Open words."
s_string: "qzxstring"
s_text: "qzxtext"
s_list: ["qzxlist"]
s_object: {inner: "qzxobject"}
s_map: {qzxmapkey: "qzxmapval"}
s_ref: "npc/qzxrefslug"
s_enum: "qzxenum"
---
Dossier body.
''');
  _write(root, 'entities/maps/quay.md', '''
---
forge: 1
type: "map"
id: "quay"
name: "Visible Quay"
summary: "The quay."
visibility: "players"
image: "assets/images/visible.png"
pins:
  - {label: "Visible lamp", x: 0.2, y: 0.3, visibility: "players"}
  - {label: "qzxpinlabel", ref: "npc/qzxpinref", x: 0.5, y: 0.5, visibility: "dm", note: "qzxpinnote"}
  - {label: "qzxpinunset", x: 0.6, y: 0.6}
---
Pins on the quay.
''');
  return root;
}

Future<PdfFonts> _fonts() async {
  Future<Uint8List> f(String n) =>
      File('assets/fonts/Roboto-$n.ttf').readAsBytes();
  return PdfFonts(
    regular: await f('Regular'),
    bold: await f('Bold'),
    italic: await f('Italic'),
    boldItalic: await f('BoldItalic'),
  );
}

/// Everything an export contains that a reader could see: file names, file
/// text, PDF text, and the names of copied pictures.
String _everything(ExportPlan plan) {
  final out = StringBuffer();
  for (final f in plan.files) {
    out.writeln(f.path);
    if (f.path.endsWith('.pdf')) {
      out.writeln(pdfText(f.bytes));
    } else if (f.isText) {
      out.writeln(f.text);
    }
  }
  plan.copies.forEach(out.writeln);
  // A PDF puts each word on its own line; read it as running text.
  return out.toString().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
}

void _expectNoSecrets(String label, ExportPlan plan) {
  final text = _everything(plan);
  for (final MapEntry(:key, :value) in secrets.entries) {
    expect(text, isNot(contains(key)), reason: '$label leaked "$key" ($value)');
  }
  expect(
    text,
    isNot(contains('qzx')),
    reason: '$label leaked something starting qzx',
  );
}

void main() {
  late Directory tmp;
  late PackDefinition pack;
  late String root;
  late PdfFonts fonts;

  setUpAll(() async {
    tmp = await Directory.systemTemp.createTemp('forge_leak_');
    pack = _leakPack();
    root = await _campaign(tmp, pack);
    fonts = await _fonts();
  });
  tearDownAll(() => tmp.delete(recursive: true));

  Future<ExportPlan> plan(
    ExportAudience audience,
    ExportFormat format, {
    EntityRef? only,
  }) => buildExportPlan(
    root: root,
    pack: pack,
    title: 'Leak Lab',
    request: ExportRequest(audience: audience, format: format, only: only),
    fonts: fonts,
    compressPdf: false,
  );

  const marta = EntityRef('npc', 'marta');

  group('the scanner can see secrets (DM exports contain them)', () {
    test('DM Markdown folder has every secret except the .forge one', () async {
      final text = _everything(
        await plan(ExportAudience.dm, ExportFormat.markdown),
      );
      for (final key in secrets.keys) {
        if (key == 'qzxforge') continue;
        expect(text, contains(key), reason: 'DM folder is missing "$key"');
      }
      expect(
        text,
        isNot(contains('qzxforge')),
        reason: '.forge/ must never be exported',
      );
    });

    test(
      'DM HTML and PDF show the secrets that belong in a reading copy',
      () async {
        for (final format in [ExportFormat.html, ExportFormat.pdf]) {
          final text = _everything(await plan(ExportAudience.dm, format));
          for (final key in [
            'qzxbody',
            'qzxnpcsecret',
            'qzxstring',
            'qzxpinlabel',
            'qzxsummary',
            'qzxhiddenname',
          ]) {
            expect(
              text,
              contains(key),
              reason: 'DM ${format.name} is missing "$key"',
            );
          }
        }
      },
    );
  });

  group('player-safe exports contain no secret', () {
    test('Markdown folder', () async {
      final result = await plan(ExportAudience.players, ExportFormat.markdown);
      _expectNoSecrets('Markdown folder', result);
      final names = result.files.map((f) => f.path).toSet();
      expect(
        names,
        containsAll([
          'README.md',
          'entities/npcs/marta.md',
          'entities/npcs/bob.md',
          'entities/dossiers/file1.md',
          'entities/maps/quay.md',
        ]),
      );
      expect(names.any((n) => n.contains('locations')), isFalse);
      expect(result.copies, ['assets/images/visible.png']);
      final all = _everything(result);
      expect(all, contains('visible marta'));
      expect(all, contains('visible body words'));
      expect(all, contains('visible lamp'));
      expect(all, contains(attributionText.toLowerCase()));
      expect(
        all,
        contains('[[npc/bob]]'),
        reason: 'links to shared entries stay links',
      );
      expect(
        all,
        contains('(hidden)'),
        reason: 'links to hidden entries become plain text',
      );
    });

    test('HTML', () async {
      final result = await plan(ExportAudience.players, ExportFormat.html);
      _expectNoSecrets('HTML', result);
      final html = result.files.single.text;
      expect(html, contains('Visible Marta'));
      expect(html, contains('Visible lamp'));
      expect(html, contains(attributionText));
      expect(html, contains('data:image/png;base64,'));
      expect(html, isNot(contains('<script')));
    });

    test('PDF', () async {
      final result = await plan(ExportAudience.players, ExportFormat.pdf);
      _expectNoSecrets('PDF', result);
      final text = pdfText(result.files.single.bytes);
      expect(text, contains('Visible'));
      expect(text, contains('Marta'));
      expect(text.replaceAll('\n', ' '), contains('Test attribution'));
    });

    for (final format in ExportFormat.values) {
      test('one shared entry as ${format.name}', () async {
        final result = await plan(ExportAudience.players, format, only: marta);
        _expectNoSecrets('single ${format.name}', result);
        expect(result.count, 1);
        expect(_everything(result), contains('marta'));
        expect(_everything(result), contains('test attribution'));
      });
    }

    test('a DM only entry gives nothing to export for players', () async {
      final result = await plan(
        ExportAudience.players,
        ExportFormat.markdown,
        only: const EntityRef('location', 'qzxhiddenplace'),
      );
      expect(result.count, 0);
      expect(result.files, isEmpty);
    });
  });

  test('the 5E pack hides its DM only fields too', () async {
    final five = shippedPack('dnd5e-srd');
    final lab = await Directory.systemTemp.createTemp('forge_leak5_');
    addTearDown(() => lab.delete(recursive: true));
    final repo = await CampaignRepo.create(
      parent: lab,
      pack: five,
      title: 'Five',
    );
    final dir = repo.files.root;
    await repo.close();
    _write(dir, 'entities/factions/guild.md', '''
---
forge: 1
type: "faction"
id: "guild"
name: "The Guild"
summary: "Traders."
visibility: "players"
secrets: "qzxfactionsecret"
---
Open to all.
''');
    _write(dir, 'entities/quests/ledger.md', '''
---
forge: 1
type: "quest"
id: "ledger"
name: "The Ledger"
summary: "Find it."
visibility: "players"
complications: "qzxcomplication"
---
Look around.
''');
    for (final format in ExportFormat.values) {
      final result = await buildExportPlan(
        root: dir,
        pack: five,
        title: 'Five',
        request: ExportRequest(
          audience: ExportAudience.players,
          format: format,
        ),
        fonts: fonts,
        compressPdf: false,
      );
      final text = _everything(result);
      expect(text, isNot(contains('qzx')), reason: '5E ${format.name} leaked');
      expect(text, contains('the guild'));
      expect(
        text,
        contains('system reference document'),
        reason: '5E exports carry the SRD attribution',
      );
    }
  });
}
