import 'package:campaign_forge/domain/campaign/encounter.dart';
import 'package:campaign_forge/domain/format/entity_ref.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/packs.dart';

void main() {
  test('the 5e pack carries the exact SRD attribution', () {
    final pack = shippedPack('dnd5e-srd');
    expect(pack.license, 'CC-BY-4.0');
    expect(
      pack.attribution.trim(),
      'This work includes material from the System Reference Document 5.2.1 '
      '(“SRD 5.2.1”) by Wizards of the Coast LLC, available at '
      'https://www.dndbeyond.com/srd. The SRD 5.2.1 is licensed under the '
      'Creative Commons Attribution 4.0 International License, available at '
      'https://creativecommons.org/licenses/by/4.0/legalcode.',
    );
    expect(shippedPack('generic').attribution, isEmpty);
  });

  test(
    'the 5e pack has all thirteen types, and the generic pack no rules checks',
    () {
      final pack = shippedPack('dnd5e-srd');
      expect(pack.types.map((t) => t.key), [
        'npc',
        'creature',
        'location',
        'faction',
        'item',
        'spell',
        'quest',
        'adventure',
        'session',
        'encounter',
        'handout',
        'map',
        'note',
      ]);
      for (final t in shippedPack('generic').types) {
        expect(t.validators, isEmpty, reason: t.key);
      }
    },
  );

  group('encounter XP', () {
    final xp = {
      const EntityRef('creature', 'a'): 100,
      const EntityRef('creature', 'b'): 450,
    };
    test('adds XP times count and nothing else', () {
      final sum = encounterXp({
        'creatures': [
          {'ref': 'creature/a', 'count': 3},
          {'ref': 'creature/b', 'count': 1},
        ],
      }, (r) => xp[r]);
      expect(sum.total, 750);
      expect(sum.unknown, isEmpty);
    });

    test('creatures without XP are reported, not guessed', () {
      final sum = encounterXp({
        'creatures': [
          {'ref': 'creature/a', 'count': 2},
          {'ref': 'creature/ghost', 'count': 5},
          {'ref': 'nonsense'},
          'junk',
        ],
      }, (r) => xp[r]);
      expect(sum.total, 200);
      expect(sum.unknown, [const EntityRef('creature', 'ghost')]);
    });

    test('an empty encounter is zero', () {
      expect(encounterXp(const {}, (_) => null).total, 0);
    });
  });
}
