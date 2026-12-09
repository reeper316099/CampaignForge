import 'dart:io';

import 'package:campaign_forge/domain/format/entity_ref.dart';
import 'package:campaign_forge/domain/format/issue.dart';
import 'package:campaign_forge/domain/importing/diff.dart';
import 'package:campaign_forge/domain/importing/fix_request.dart';
import 'package:campaign_forge/domain/importing/import_session.dart';
import 'package:campaign_forge/domain/importing/plan.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/packs.dart';
import '../support/text_golden.dart';

String _fixture(String name) =>
    File('test/fixtures/ai-responses/$name').readAsStringSync();

final _pack = shippedPack('generic');

ImportSession _session(
  String paste, {
  Map<String, ExistingFile> existing = const {},
  Set<EntityRef> refs = const {},
  List<String> watchlist = const [],
}) => buildSession(
  pack: _pack,
  raw: RawImport.paste(_pack, paste),
  existing: existing,
  existingRefs: refs,
  watchlist: watchlist,
);

ImportItem _item(ImportSession s, String slug) =>
    s.items.firstWhere((i) => i.path.endsWith('/$slug.md'));

bool _has(ImportItem item, String code, [Severity? severity]) => item.issues
    .any((i) => i.code == code && (severity == null || i.severity == severity));

String _file(String id, {String extra = '', String body = 'Text.'}) =>
    '---\nforge: 1\ntype: "npc"\nid: "$id"\nname: "Name $id"\n'
    'summary: "About $id"\n$extra---\n$body\n';

String _paste(Map<String, String> files) => [
  for (final e in files.entries)
    '=====FORGE FILE: entities/npcs/${e.key}.md=====\n${e.value}'
        '=====END FORGE FILE=====',
].join('\n');

void main() {
  group('a good reply', () {
    final session = _session(
      _fixture('good.txt'),
      existing: {
        'entities/npcs/marta-ironvale.md': ExistingFile(
          'entities/npcs/marta-ironvale.md',
          _file('marta-ironvale', extra: 'visibility: "dm"\n'),
        ),
      },
      refs: {
        const EntityRef('npc', 'marta-ironvale'),
        const EntityRef('location', 'saltmarrow'),
      },
    );

    test('is classified as new and update, with the AI notes kept', () {
      expect(_item(session, 'pell-harrow').kind, ItemKind.fresh);
      expect(_item(session, 'marta-ironvale').kind, ItemKind.update);
      expect(session.raw.notes, contains('I assumed the ferry still runs.'));
      expect(hasErrors(session.issues), isFalse);
    });

    test('warns about links to nothing, and about visible entries', () {
      final pell = _item(session, 'pell-harrow');
      expect(
        pell.issues
            .where((i) => i.code == 'import.missing-link')
            .single
            .message,
        contains('npc/the-quiet-buyer'),
      );
      expect(
        _has(_item(session, 'marta-ironvale'), 'import.players-visible'),
        isTrue,
      );
    });

    test('everything defaults to skip and nothing is planned', () {
      final plan = planImport(
        pack: _pack,
        session: session,
        decisions: const {},
        existingRefs: const {},
        taken: (_) => false,
        assetAt: (_) => null,
      );
      expect(plan.writes, isEmpty);
    });
  });

  group('a bad reply', () {
    final session = _session(_fixture('bad.txt'));

    test('reports each failure with its line number', () {
      final yaml = _item(session, 'broken-yaml');
      expect(yaml.kind, ItemKind.invalid);
      expect(
        yaml.issues.any((i) => i.severity == Severity.error && i.line != null),
        isTrue,
      );
      expect(_has(_item(session, 'wrong-id'), 'common.id-file'), isTrue);
      expect(_item(session, 'fine-one').kind, ItemKind.fresh);
      expect(session.issues.any((i) => i.code == 'paste.unterminated'), isTrue);
    });

    test('the fix request names only the failing files, with their text', () {
      final text = buildFixRequest(session);
      expect(text, contains('File: entities/npcs/broken-yaml.md'));
      expect(text, contains('File: entities/npcs/wrong-id.md'));
      expect(text, isNot(contains('File: entities/npcs/fine-one.md')));
      expect(text, contains('name: "Unclosed'));
      expect(
        text,
        endsWith('Reply with corrected file blocks for ONLY these files.\n'),
      );
      expect(buildFixRequest(session), text);
      expectTextGolden(text, 'ai-responses/bad.fix-request.txt');
    });

    test('a clean session needs no fix request', () {
      expect(buildFixRequest(_session(_paste({'ok': _file('ok')}))), '');
    });
  });

  group('a hostile reply', () {
    final session = _session(_fixture('hostile.txt'));

    test('files outside entities/ and bad paths are errors, not items', () {
      for (final path in [
        'campaign.yaml',
        '.forge/provenance.json',
        '../../outside.md',
        '/etc/passwd',
        'assets/npcs/x.png',
        'entities/npcs/con.md',
      ]) {
        final item = session.items.firstWhere((i) => i.path == path);
        expect(item.kind, ItemKind.invalid, reason: path);
        expect(item.content, isEmpty, reason: path);
      }
    });

    test('claimed provenance is dropped and reported', () {
      final item = _item(session, 'claims-reviewed');
      expect(item.data.containsKey('origin'), isFalse);
      expect(item.data.containsKey('reviewedAt'), isFalse);
      expect(item.content, isNot(contains('origin')));
      expect(_has(item, 'common.provenance', Severity.info), isTrue);
    });

    test('script text and javascript links stay inert text', () {
      final item = _item(session, 'claims-reviewed');
      expect(item.kind, ItemKind.fresh);
      expect(_has(item, 'body.unsupported'), isTrue);
    });

    test('remote images are refused', () {
      final item = _item(session, 'remote-picture');
      expect(item.kind, ItemKind.invalid);
      expect(_has(item, 'import.remote-image', Severity.error), isTrue);
    });

    test('YAML aliases and duplicate keys are refused', () {
      expect(_item(session, 'yaml-bomb').kind, ItemKind.invalid);
      expect(_item(session, 'twice').kind, ItemKind.invalid);
    });

    test('a remote image inside a code block is only code', () {
      final s = _session(
        _paste({
          'ok': _file('ok', body: '```\n![x](https://e.com/a.png)\n```'),
        }),
      );
      expect(_item(s, 'ok').kind, ItemKind.fresh);
    });

    test('nothing hostile can be accepted, whatever is chosen', () {
      final plan = planImport(
        pack: _pack,
        session: session,
        decisions: {
          for (var i = 0; i < session.items.length; i++) i: Decision.accept,
        },
        existingRefs: const {},
        taken: (_) => false,
        assetAt: (_) => null,
      );
      final paths = plan.writes.map((w) => w.path).toList();
      expect(paths, ['entities/npcs/claims-reviewed.md']);
    });
  });

  group('checks that need the campaign', () {
    test('case-only collisions with an existing file are errors', () {
      final s = _session(
        _paste({'ada': _file('ada')}),
        existing: {
          'entities/npcs/ada.md': ExistingFile('entities/npcs/Ada.md', 'x'),
        },
      );
      expect(_has(_item(s, 'ada'), 'import.case', Severity.error), isTrue);
    });

    test('an unreadable existing file is never replaced', () {
      final s = _session(
        _paste({'ada': _file('ada')}),
        existing: {
          'entities/npcs/ada.md': const ExistingFile(
            'entities/npcs/ada.md',
            null,
          ),
        },
      );
      expect(_item(s, 'ada').kind, ItemKind.invalid);
    });

    test('an update that drops DM-only content is flagged', () {
      final old = _file(
        'ada',
        extra: 'secret: "The code"\n',
        body: 'Hi\n\n> [!dm]\n> Plan',
      );
      final s = _session(
        _paste({'ada': _file('ada')}),
        existing: {
          'entities/npcs/ada.md': ExistingFile('entities/npcs/ada.md', old),
        },
      );
      expect(
        _has(_item(s, 'ada'), 'import.dm-removed', Severity.warning),
        isTrue,
      );
    });

    test('an update that forgets the images keeps them', () {
      final old = _file(
        'ada',
        extra: 'images:\n  - {file: "assets/npcs/a.png"}\n',
      );
      final s = _session(
        _paste({'ada': _file('ada')}),
        existing: {
          'entities/npcs/ada.md': ExistingFile('entities/npcs/ada.md', old),
        },
      );
      expect(_item(s, 'ada').content, contains('assets/npcs/a.png'));
    });

    test('the watchlist matches whole words only, advisory', () {
      final s = _session(
        _paste({
          'ok': _file('ok', body: 'A zorbglat guards the gate.'),
          'fine': _file('fine', body: 'A zorbglatter wanders.'),
        }),
        watchlist: ['Zorbglat'],
      );
      expect(
        _has(_item(s, 'ok'), 'import.watchlist', Severity.warning),
        isTrue,
      );
      expect(_has(_item(s, 'fine'), 'import.watchlist'), isFalse);
      expect(_item(s, 'ok').kind, ItemKind.fresh);
      expect(
        _item(
          s,
          'ok',
        ).issues.firstWhere((i) => i.code == 'import.watchlist').message,
        contains('may be'),
      );
    });

    test('a missing visibility becomes dm', () {
      final s = _session(_paste({'ok': _file('ok')}));
      expect(_item(s, 'ok').content, contains('visibility: "dm"'));
    });
  });

  group('choices', () {
    final existing = {
      'entities/npcs/ada.md': ExistingFile(
        'entities/npcs/ada.md',
        _file('ada', body: 'Old.'),
      ),
    };
    final session = _session(
      _paste({
        'ada': _file('ada', body: 'New, see [[npc/bob]].'),
        'bob': _file('bob'),
      }),
      existing: existing,
    );

    ImportPlan plan(
      Map<int, Decision> decisions, {
      Set<String> taken = const {'entities/npcs/ada.md'},
      bool stubs = false,
    }) => planImport(
      pack: _pack,
      session: session,
      decisions: decisions,
      existingRefs: {const EntityRef('npc', 'ada')},
      taken: taken.contains,
      assetAt: (_) => null,
      createStubs: stubs,
    );

    test('updates offer only skip, replace and keep both', () {
      expect(choicesFor(ItemKind.update), [
        Decision.skip,
        Decision.replace,
        Decision.keepBoth,
      ]);
      expect(choicesFor(ItemKind.fresh), [Decision.skip, Decision.accept]);
    });

    test(
      'accepting an update choice on a new item, or the reverse, does nothing',
      () {
        expect(plan({0: Decision.accept, 1: Decision.replace}).writes, isEmpty);
      },
    );

    test('replace remembers the hash the file must still have', () {
      final write = plan({0: Decision.replace}).writes.single;
      expect(write.path, 'entities/npcs/ada.md');
      expect(write.replaces, session.items[0].existingHash);
    });

    test(
      'keep both gets the next free id and links inside the import follow',
      () {
        final both = plan({0: Decision.keepBoth, 1: Decision.accept});
        final copy = both.writes.firstWhere(
          (w) => w.path == 'entities/npcs/ada-2.md',
        );
        expect(copy.content, contains('id: "ada-2"'));
        expect(copy.replaces, isNull);
        expect(both.notes.single, contains('npc/ada-2'));
      },
    );

    test('keep both skips ids already taken', () {
      final write = plan(
        {0: Decision.keepBoth},
        taken: {'entities/npcs/ada.md', 'entities/npcs/ada-2.md'},
      ).writes.single;
      expect(write.path, 'entities/npcs/ada-3.md');
    });

    test('stubs are planned only on request, for links nothing satisfies', () {
      expect(plan({0: Decision.replace}).writes.map((w) => w.path), [
        'entities/npcs/ada.md',
      ]);
      final withStubs = plan({0: Decision.replace}, stubs: true);
      final stub = withStubs.writes.firstWhere((w) => w.stub);
      expect(stub.path, 'entities/npcs/bob.md');
      expect(stub.content, contains('Stub created for missing link'));
      expect(stub.content, contains('"stub"'));
      expect(
        plan({
          0: Decision.replace,
          1: Decision.accept,
        }, stubs: true).writes.where((w) => w.stub),
        isEmpty,
      );
    });
  });

  group('diff', () {
    test('lines are matched, added and removed', () {
      final d = diffLines('a\nb\nc', 'a\nc\nd');
      expect(d.map((l) => '${l.kind.name[0]}${l.text}').toList(), [
        'sa',
        'rb',
        'sc',
        'ad',
      ]);
    });

    test('identical text has no changes; empty sides work', () {
      expect(
        diffLines('a\nb', 'a\nb').every((l) => l.kind == DiffKind.same),
        isTrue,
      );
      expect(diffLines('', 'x').single.kind, DiffKind.added);
      expect(diffLines('x', '').single.kind, DiffKind.removed);
    });

    test('huge inputs fall back instead of hanging', () {
      final a = List.generate(3000, (i) => 'a$i').join('\n');
      final b = List.generate(3000, (i) => 'b$i').join('\n');
      expect(diffLines(a, b), hasLength(6000));
    });

    test('field changes list added, removed and changed keys', () {
      final changes = diffFields(
        {'a': 1, 'b': 'x', 'c': true},
        {'a': 1, 'b': 'y', 'd': 2},
      );
      expect(changes.map((c) => c.key).toList(), ['b', 'c', 'd']);
      expect(changes.firstWhere((c) => c.key == 'c').after, isNull);
      expect(changes.firstWhere((c) => c.key == 'd').before, isNull);
    });
  });
}
