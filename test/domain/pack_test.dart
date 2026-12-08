import 'package:campaign_forge/domain/format/issue.dart';
import 'package:campaign_forge/domain/pack/entity_file.dart';
import 'package:campaign_forge/domain/pack/entity_validation.dart';
import 'package:campaign_forge/domain/pack/field_kinds.dart';
import 'package:campaign_forge/domain/pack/pack_loader.dart';
import 'package:campaign_forge/domain/pack/pack_model.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/packs.dart';

/// A tiny valid pack with one field of every kind.
Map<String, String> _lab({String extra = '', String example = ''}) => {
  'pack.yaml': 'id: "lab"\nversion: 1\nname: "Lab"\ntypes: ["thing"]\n',
  'types/thing.yaml':
      '''
key: "thing"
label: "Thing"
plural: "things"
icon: "flag"
$extra
fields:
  - {key: "s", kind: "string"}
  - {key: "t", kind: "text"}
  - {key: "i", kind: "int", min: 1, max: 30}
  - {key: "n", kind: "number", min: 0, max: 1}
  - {key: "b", kind: "bool"}
  - {key: "e", kind: "enum", values: ["a", "b"]}
  - {key: "d", kind: "dice"}
  - {key: "r", kind: "ref", type: "thing"}
  - {key: "any", kind: "ref"}
  - {key: "l", kind: "list<int>", max: 5}
  - {key: "m", kind: "map<string,int>"}
  - key: "o"
    kind: "object"
    fields:
      - {key: "x", kind: "int", required: true}
example:
  front_matter: {forge: 1, type: "thing", id: "a", name: "A", summary: "S"$example}
  body: "Text"
''',
};

PackDefinition _labPack() => (loadPack(_lab()) as PackLoaded).pack;

/// Error codes for a lab entity with [fields] added.
List<String> _errors(Map<String, Object?> fields) {
  final pack = _labPack();
  return [
    for (final i in validateEntityData(
      pack: pack,
      type: pack.types.single,
      fileSlug: 'a',
      data: {
        'forge': 1,
        'type': 'thing',
        'id': 'a',
        'name': 'A',
        'summary': 'S',
        ...fields,
      },
    ))
      if (i.severity == Severity.error) i.code,
  ];
}

void main() {
  group('shipped packs', () {
    for (final id in ['generic', 'dnd5e-srd']) {
      test('$id loads with no warnings', () {
        final result = loadPack(readPackFiles(id));
        expect(
          result,
          isA<PackLoaded>(),
          reason: result is PackRejected ? result.errors.join('\n') : '',
        );
        expect((result as PackLoaded).warnings, isEmpty);
      });

      test('$id examples are valid and serialize stably', () {
        final pack = shippedPack(id);
        for (final type in pack.types) {
          final text = serializeEntity(
            type,
            type.exampleData,
            type.exampleBody,
          );
          final slug = type.exampleData['id'];
          final parsed = parseEntity(
            pack: pack,
            path: 'entities/${type.plural}/$slug.md',
            content: text,
          );
          expect(parsed.issues, isEmpty, reason: '${type.key}: $text');
          expect(parsed.markdown.unsupported, isEmpty);
          expect(
            serializeEntity(type, parsed.data ?? {}, parsed.body),
            text,
            reason: type.key,
          );
        }
      });
    }

    test('have the planned types', () {
      expect(shippedPack('generic').types.map((t) => t.key), [
        'npc', 'creature', 'location', 'faction', 'item', 'quest', //
        'session', 'handout', 'map', 'note',
      ]);
      expect(shippedPack('dnd5e-srd').types.map((t) => t.key), [
        'npc', 'creature', 'location', 'faction', 'item', 'spell', 'quest', //
        'adventure', 'session', 'encounter', 'handout', 'map', 'note',
      ]);
    });

    test('5e lists match the SRD 5.2.1 counts', () {
      final pack = shippedPack('dnd5e-srd');
      List<String> values(String type, String field) =>
          (pack.type(type)!.fields.firstWhere((f) => f.key == field).kind
                  as EnumKind)
              .values;
      expect(values('creature', 'size'), hasLength(6)); // p. 254
      expect(values('creature', 'creature_type'), hasLength(14)); // p. 254-255
      expect(values('creature', 'cr'), hasLength(34)); // p. 256
      expect(values('spell', 'school'), hasLength(8)); // p. 105
      expect(values('item', 'item_type'), hasLength(9)); // p. 204
      expect(values('item', 'rarity'), hasLength(6)); // p. 206
      expect(values('faction', 'attitude_to_party'), hasLength(3)); // p. 182-4
    });
  });

  group('broken packs', () {
    /// The rejection messages after changing one file.
    String reject(String file, String? content) {
      final files = _lab();
      content == null ? files.remove(file) : files[file] = content;
      final result = loadPack(files);
      expect(result, isA<PackRejected>(), reason: '$file: $content');
      return (result as PackRejected).errors.join('\n');
    }

    test('are rejected with a reason', () {
      final type = _lab()['types/thing.yaml']!;
      expect(reject('pack.yaml', null), contains('missing'));
      expect(reject('types/thing.yaml', null), contains('missing'));
      expect(reject('pack.yaml', 'id: &a "x"'), contains('anchors'));
      expect(
        reject('types/thing.yaml', type.replaceFirst('"bool"', '"blob"')),
        contains('unknown kind'),
      );
      expect(
        reject(
          'types/thing.yaml',
          type.replaceFirst('type: "thing"}', 'type: "ghost"}'),
        ),
        contains('ghost'),
      );
      expect(
        reject('types/thing.yaml', type.replaceFirst('key: "s"', 'key: "id"')),
        contains('reserved'),
      );
      expect(
        reject(
          'types/thing.yaml',
          type.replaceFirst('plural: "things"', 'plural: "../x"'),
        ),
        contains('slug'),
      );
      expect(
        reject(
          'pack.yaml',
          'id: "lab"\nversion: 1\nname: "L"\ntypes: ["../a"]',
        ),
        contains('not a valid type key'),
      );
    });

    test('an invalid example rejects the pack', () {
      expect(loadPack(_lab(example: ', i: 99')), isA<PackRejected>());
    });

    test('unknown validators and views are warnings, not failures', () {
      final result = loadPack(
        _lab(extra: 'view: "hologram"\nvalidators: ["nope"]'),
      );
      expect(result, isA<PackLoaded>());
      final loaded = result as PackLoaded;
      expect(loaded.warnings.map((w) => w.code), [
        'pack.view',
        'pack.validator',
      ]);
      expect(loaded.pack.types.single.view, 'generic');
    });

    test('a known validator runs and returns its warnings', () {
      final registry = {
        'always': (Map<String, Object?> _) => [
          const Issue.warning('x.always', 'looks odd, verify'),
        ],
      };
      final files = _lab(extra: 'validators: ["always"]');
      // The example itself triggers the warning, which rejects the pack.
      expect(loadPack(files, validators: registry), isA<PackRejected>());
      final parsed = parseEntity(
        pack: (loadPack(files) as PackLoaded).pack,
        path: 'entities/things/a.md',
        content:
            '---\nforge: 1\ntype: "thing"\nid: "a"\nname: "A"\n'
            'summary: "s"\n---\n',
        validators: registry,
      );
      expect(parsed.issues.map((i) => i.code), contains('x.always'));
    });
  });

  group('field validation', () {
    test('accepts values at the boundaries', () {
      expect(
        _errors({
          's': 'x', 't': 'a\nb', 'i': 1, 'n': 1, 'b': false, 'e': 'b', //
          'd': '4d8 + 12', 'r': 'thing/x', 'any': 'thing/y', 'l': [5],
          'm': {'k': 2}, 'o': {'x': 0},
        }),
        isEmpty,
      );
      expect(_errors({'i': 30, 'n': 0, 'd': 'd20'}), isEmpty);
    });

    test('rejects each kind of wrong value', () {
      const cases = <(String, Object?, String)>[
        ('s', 3, 'field.type'),
        ('s', 'a\nb', 'field.multiline'),
        ('t', true, 'field.type'),
        ('i', 0, 'field.range'),
        ('i', 31, 'field.range'),
        ('i', 1.5, 'field.type'),
        ('n', 1.01, 'field.range'),
        ('n', '1', 'field.type'),
        ('b', 'true', 'field.type'),
        ('e', 'c', 'field.enum'),
        ('d', '2d7', 'field.dice'),
        ('d', '0d6', 'field.dice'),
        ('d', '2d6+', 'field.dice'),
        ('r', 'nope', 'ref.syntax'),
        ('any', 'ghost/x', 'ref.type'),
        ('l', 'x', 'field.type'),
        ('l', [6], 'field.range'),
        ('m', <Object?>[], 'field.type'),
        ('m', {'k': 'v'}, 'field.type'),
        ('o', <String, Object?>{}, 'field.required'),
      ];
      for (final (key, value, code) in cases) {
        expect(_errors({key: value}), [code], reason: '$key = $value');
      }
    });

    test('checks the common keys', () {
      const cases = <(String, Object?, String)>[
        ('forge', 2, 'common.forge'),
        ('type', 'npc', 'common.type'),
        ('id', 'Bad Id', 'common.id'),
        ('id', 'other', 'common.id-file'),
        ('name', '', 'common.name'),
        ('summary', 'a\nb', 'common.summary'),
        ('tags', ['Bad Tag'], 'common.tags'),
        ('visibility', 'everyone', 'common.visibility'),
        ('links', ['x'], 'ref.syntax'),
        (
          'links',
          [
            {'rel': 'x'},
          ],
          'ref.syntax',
        ),
        (
          'images',
          [
            {'file': 'https://x/a.png'},
          ],
          'common.asset-path',
        ),
        (
          'images',
          [
            {'file': 'assets/../a.png'},
          ],
          'common.asset-path',
        ),
        ('image_prompt', 1, 'common.image-prompt'),
      ];
      for (final (key, value, code) in cases) {
        expect(_errors({key: value}), [code], reason: '$key = $value');
      }
      expect(_errors({'tags': List.filled(13, 'a')}), ['common.tags']);
    });

    test('reports line numbers', () {
      final parsed = parseEntity(
        pack: _labPack(),
        path: 'entities/things/a.md',
        content:
            '---\nforge: 1\ntype: "thing"\nid: "a"\nname: "A"\n'
            'summary: "s"\ni: 99\n---\n',
      );
      expect(parsed.issues.single.line, 7);
    });
  });

  group('writing entity files', () {
    test('orders keys and keeps unknown ones', () {
      final text = serializeEntity(_labPack().types.single, {
        'zeta': 1,
        'i': 2,
        'alpha': 'x',
        'name': 'A',
        'forge': 1,
        's': 'y',
      }, 'Body\n\n\n');
      expect(
        text,
        '---\nforge: 1\nname: "A"\ns: "y"\ni: 2\nzeta: 1\nalpha: "x"\n'
        '---\nBody\n',
      );
    });

    test('provenance keys are noted as ignored', () {
      final parsed = parseEntity(
        pack: _labPack(),
        path: 'entities/things/a.md',
        content:
            '---\nforge: 1\ntype: "thing"\nid: "a"\nname: "A"\n'
            'summary: "s"\norigin: "human"\n---\n',
      );
      expect(parsed.issues.single.code, 'common.provenance');
      expect(parsed.issues.single.severity, Severity.info);
    });

    test('a bad path or folder is refused', () {
      for (final path in [
        'entities/ghosts/a.md',
        'entities/things/a.txt',
        '../a.md',
      ]) {
        final parsed = parseEntity(pack: _labPack(), path: path, content: '');
        expect(hasErrors(parsed.issues), isTrue, reason: path);
        expect(parsed.data, isNull);
      }
    });
  });
}
