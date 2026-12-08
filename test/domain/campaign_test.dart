import 'dart:math';

import 'package:campaign_forge/domain/campaign/campaign_model.dart';
import 'package:campaign_forge/domain/campaign/entity_model.dart';
import 'package:campaign_forge/domain/campaign/index.dart';
import 'package:campaign_forge/domain/campaign/links.dart';
import 'package:campaign_forge/domain/campaign/provenance.dart';
import 'package:campaign_forge/domain/campaign/search.dart';
import 'package:campaign_forge/domain/format/entity_ref.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/packs.dart';

const _from = EntityRef('npc', 'old');
const _to = EntityRef('npc', 'new');

EntityEntry _entry(String path, String content) => switch (readEntry(
  pack: shippedPack('generic'),
  path: path,
  content: content,
  modified: DateTime(2026),
).entry) {
  final entry? => entry,
  null => throw StateError('unreadable'),
};

String _file(String id, String name, {String extra = '', String body = ''}) =>
    '---\nforge: 1\ntype: "npc"\nid: "$id"\nname: "$name"\n$extra---\n$body';

void main() {
  group('campaign.yaml', () {
    final info = CampaignInfo(
      id: newUuid(Random(1)),
      title: 'The "Salt" Road',
      packId: 'generic',
      packVersion: 1,
      created: '2026-01-02T03:04:05.000Z',
      description: 'Two\nlines',
      brief: const CampaignBrief(
        setting: 'A coast',
        partySize: 4,
        themes: ['debt', 'tides'],
      ),
      extra: const {'mine': 'kept'},
    );

    test('survives writing and reading, including unknown keys', () {
      final text = writeCampaignYaml(info);
      final back = parseCampaignYaml(text);
      expect(back.issues, isEmpty);
      expect(writeCampaignYaml(back.info ?? info), text);
      expect(back.info?.brief.partySize, 4);
      expect(back.info?.extra, {'mine': 'kept'});
    });

    test('refuses missing fields, bad pack ids and aliases', () {
      expect(parseCampaignYaml('forge: 1\n').info, isNull);
      expect(
        parseCampaignYaml('forge: 1\nid: "a"\ntitle: "t"\npack: "../x"\n').info,
        isNull,
      );
      expect(parseCampaignYaml('a: &x 1\nb: *x\n').info, isNull);
    });

    test('uuids are version 4', () {
      expect(
        newUuid(Random(2)),
        matches(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ),
      );
    });
  });

  group('provenance state', () {
    final now = DateTime.utc(2026);
    final accepted = ProvenanceRecord.accepted(
      importId: 'i1',
      content: 'a\r\n',
      now: now,
    );
    final same = contentHash('a\n');
    final other = contentHash('b\n');

    test('draft, reviewed and edited', () {
      expect(accepted.effective(same), Origin.aiDraft);
      expect(accepted.effective(other), Origin.aiEdited);
      expect(accepted.reviewed(now).effective(same), Origin.aiReviewed);
      expect(accepted.reviewed(now).effective(other), Origin.aiEdited);
    });

    test('a mechanical rewrite is not a human edit', () {
      expect(accepted.rewritten(same, other).effective(other), Origin.aiDraft);
      // Already edited before the rewrite: stays edited.
      final next = contentHash('c\n');
      expect(accepted.rewritten(other, next).effective(next), Origin.aiEdited);
    });

    test('human items never turn into AI items', () {
      final human = ProvenanceRecord.human(now);
      expect(human.reviewed(now).effective(other), Origin.human);
    });

    test('the file survives a round trip and ignores nonsense', () {
      final text = encodeProvenance({_from: accepted});
      expect(encodeProvenance(decodeProvenance(text) ?? {}), text);
      expect(decodeProvenance('not json'), isNull);
      expect(
        decodeProvenance('{"npc/a": {"origin": "admin"}, "..": {}}'),
        isEmpty,
      );
    });
  });

  group('links', () {
    test('rewrites body links but not code', () {
      const body =
          'See [[npc/old]] and [[npc/old|the smith]], not [[npc/older]].\n\n'
          '`[[npc/old]]` stays.\n\n'
          '```\n[[npc/old]]\n```\n\n'
          '> [!dm]\n> ```\n> [[npc/old]]\n> ```\n> [[npc/old]]\n';
      expect(
        renameInBody(body, _from, _to),
        'See [[npc/new]] and [[npc/new|the smith]], not [[npc/older]].\n\n'
        '`[[npc/old]]` stays.\n\n'
        '```\n[[npc/old]]\n```\n\n'
        '> [!dm]\n> ```\n> [[npc/old]]\n> ```\n> [[npc/new]]\n',
      );
    });

    test('leaves formatting the app would otherwise rewrite', () {
      const body = '* star bullet [[npc/old]]\n\n| a | table |\n';
      expect(
        renameInBody(body, _from, _to),
        '* star bullet [[npc/new]]\n\n| a | table |\n',
      );
    });

    test('finds and renames refs in every place a pack allows', () {
      final pack = shippedPack('generic');
      for (final type in pack.types) {
        expect(
          renameInData(type, type.exampleData, _from, _to),
          type.exampleData,
        );
      }
      final map = pack.type('map');
      if (map == null) fail('no map type');
      final data = {
        'links': [
          'npc/old',
          {'ref': 'npc/old', 'rel': 'friend'},
        ],
        'pins': [
          {'label': 'npc/old', 'ref': 'npc/old'},
        ],
      };
      final next = renameInData(map, data, _from, _to);
      expect(next['links'], [
        'npc/new',
        {'ref': 'npc/new', 'rel': 'friend'},
      ]);
      // A label is just text, even if it looks like a ref.
      expect(next['pins'], [
        {'label': 'npc/old', 'ref': 'npc/new'},
      ]);
    });
  });

  group('index and search', () {
    final index = CampaignIndex([
      _entry(
        'entities/npcs/ada.md',
        _file(
          'ada',
          'Ada Reed',
          extra: 'tags: ["harbor"]\n',
          body: 'Knows [[npc/bram]] and [[npc/ghost]].\n',
        ),
      ),
      _entry(
        'entities/npcs/bram.md',
        _file(
          'bram',
          'Bram',
          extra: 'summary: "Reed cutter"\nvisibility: "players"\n',
        ),
      ),
    ]);
    const ada = EntityRef('npc', 'ada');
    const bram = EntityRef('npc', 'bram');

    test('backlinks, missing links, counts and tags', () {
      expect(index.backlinks(bram), {ada});
      expect(index.missingLinks, [
        (from: ada, to: const EntityRef('npc', 'ghost')),
      ]);
      expect(index.countsByType, {'npc': 2});
      expect(index.tags, ['harbor']);
      expect(index[bram]?.playersCanSee, isTrue);
      expect(index[ada]?.playersCanSee, isFalse);
    });

    test('ranks name matches first and needs every word', () {
      expect(search(index, 'reed').map((h) => h.entry.ref), [ada, bram]);
      expect(search(index, 'REED cutter').map((h) => h.entry.ref), [bram]);
      expect(search(index, 'knows').single.entry.ref, ada);
      expect(search(index, 'reed zzz'), isEmpty);
      expect(search(index, '  '), isEmpty);
      expect(search(index, 'reed', type: 'location'), isEmpty);
    });
  });
}
