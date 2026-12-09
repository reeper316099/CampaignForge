import 'package:campaign_forge/domain/export/player_view.dart';
import 'package:campaign_forge/domain/format/entity_ref.dart';
import 'package:campaign_forge/domain/format/markdown/parser.dart';
import 'package:campaign_forge/domain/format/markdown/writer.dart';
import 'package:campaign_forge/domain/pack/field_kinds.dart';
import 'package:campaign_forge/domain/pack/pack_model.dart';
import 'package:flutter_test/flutter_test.dart';

const _type = TypeDefinition(
  key: 'npc',
  label: 'NPC',
  plural: 'npcs',
  icon: 'person',
  view: 'generic',
  listColumns: [],
  validators: [],
  exampleData: {},
  exampleBody: '',
  fields: [
    FieldDefinition(key: 'role', label: 'Role', kind: TextKind()),
    FieldDefinition(
      key: 'secret',
      label: 'Secret',
      kind: TextKind(),
      dmOnly: true,
    ),
    FieldDefinition(key: 'home', label: 'Home', kind: RefKind()),
    FieldDefinition(
      key: 'traits',
      label: 'Traits',
      kind: ListKind(
        ObjectKind([
          FieldDefinition(key: 'name', label: 'Name', kind: StringKind()),
          FieldDefinition(
            key: 'gm_note',
            label: 'Note',
            kind: StringKind(),
            dmOnly: true,
          ),
        ]),
      ),
    ),
    FieldDefinition(key: 'extras', label: 'Extras', kind: MapKind(RefKind())),
  ],
);

/// A word that must not appear anywhere players look.
const _secret = 'zzsecret';

bool _canSee(EntityRef ref) => !ref.slug.contains(_secret);

void main() {
  test('no secret survives in any DM place of the front matter', () {
    final seen = playerData(_type, {
      'name': 'Marta',
      'summary': 'Smith [[npc/$_secret]]',
      'image_prompt': _secret,
      'links': ['npc/$_secret'],
      'role': 'Smith\n\n> [!dm]\n> $_secret\n\nOf [[place/$_secret|$_secret]]',
      'secret': _secret,
      'home': 'location/$_secret',
      'traits': [
        {'name': 'Loud', 'gm_note': _secret, 'unknown': _secret},
      ],
      'extras': {'a': 'item/$_secret', 'b': 'item/lamp'},
      'images': [
        {'file': 'assets/a.png', 'caption': '[[npc/$_secret]]', 'x': _secret},
      ],
      'my_notes': _secret,
    }, _canSee);
    expect('$seen', isNot(contains(_secret)));
    expect(seen['name'], 'Marta');
    expect(seen['extras'], {'b': 'item/lamp'});
    expect(seen['traits'], [
      {'name': 'Loud'},
    ]);
    expect(seen['role'], contains(hiddenText));
  });

  test('DM blocks are removed at any depth', () {
    const body =
        'Open.\n\n> [!dm]\n> $_secret\n\n'
        '- item\n\n  > [!dm]\n  > $_secret\n\n'
        '> quote\n>\n> > [!dm]\n> > $_secret\n\n'
        'See [[npc/$_secret]] and [[npc/lamp]].\n';
    final out = writeMarkdown(
      playerBlocks(parseMarkdown(body).blocks, _canSee),
    );
    expect(out, isNot(contains(_secret)));
    expect(out, contains('[[npc/lamp]]'));
    expect(out, contains(r'(hidden)'));
  });
}
