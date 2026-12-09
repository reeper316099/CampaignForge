import 'package:campaign_forge/domain/format/issue.dart';
import 'package:campaign_forge/domain/pack/validators/dnd5e.dart';
import 'package:campaign_forge/domain/pack/validators/registry.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/packs.dart';

Map<String, Object?> _creature({
  int con = 14,
  int wis = 12,
  Object? hp = 19,
  String dice = '3d8+6',
  Map<String, Object?> extra = const {},
}) => {
  'abilities': {
    'str': 12,
    'dex': 14,
    'con': con,
    'int': 3,
    'wis': wis,
    'cha': 5,
  },
  'hp_average': hp,
  'hp_dice': dice,
  'cr': '1/2',
  'xp': 100,
  'pb': 2,
  ...extra,
};

List<String> _codes(List<Issue> issues) => [for (final i in issues) i.code];

void main() {
  test('every registered check has a pack that uses it', () {
    final used = shippedPack('dnd5e-srd').type('creature')!.validators.toSet();
    expect(used, validatorRegistry.keys.toSet());
  });

  test('all checks are warnings worded as "verify"', () {
    final bad = _creature(
      hp: 99,
      extra: {
        'xp': 7,
        'pb': 5,
        'saves': {'str': 9},
        'skills': {'stealth': 20},
        'senses': {'passive_perception': 99},
      },
    );
    (bad['abilities']! as Map<String, Object?>)['str'] = 31;
    final all = [for (final v in validatorRegistry.values) ...v(bad)];
    expect(all.length, greaterThanOrEqualTo(7));
    for (final i in all) {
      expect(i.severity, Severity.warning, reason: '$i');
      expect(i.message, contains('verify'), reason: '$i');
      expect(i.message.toLowerCase(), isNot(contains('wrong')));
      expect(i.message.toLowerCase(), isNot(contains('illegal')));
    }
  });

  test('the pack\'s own example creature is quiet', () {
    final pack = shippedPack('dnd5e-srd');
    final example = pack.type('creature')!.exampleData;
    for (final v in validatorRegistry.values) {
      expect(v(example), isEmpty);
    }
  });

  group('ability modifier', () {
    test('rounds down, including below 10', () {
      expect(
        [
          for (final s in [1, 8, 9, 10, 11, 12, 15, 20, 30]) abilityModifier(s),
        ],
        [-5, -1, -1, 0, 0, 1, 2, 5, 10],
      );
    });
  });

  group('abilities_in_range', () {
    test('1 and 30 pass; 0 and 31 warn', () {
      for (final ok in [1, 30]) {
        expect(
          abilitiesInRange(
            _creature(
              extra: {
                'abilities': {'str': ok},
              },
            ),
          ),
          isEmpty,
        );
      }
      for (final bad in [0, 31]) {
        expect(
          _codes(
            abilitiesInRange(
              _creature(
                extra: {
                  'abilities': {'str': bad},
                },
              ),
            ),
          ),
          ['rules.ability-range'],
        );
      }
    });
  });

  group('cr_xp_match', () {
    test('matches the table, accepts 10 for CR 0, warns otherwise', () {
      expect(crXpMatch({'cr': '1/8', 'xp': 25}), isEmpty);
      expect(crXpMatch({'cr': '30', 'xp': 155000}), isEmpty);
      expect(crXpMatch({'cr': '0', 'xp': 0}), isEmpty);
      expect(crXpMatch({'cr': '0', 'xp': 10}), isEmpty);
      expect(
        crXpMatch({'cr': '5', 'xp': 1000}).single.message,
        contains('1800'),
      );
      expect(crXpMatch({'cr': '5'}), isEmpty);
      expect(crXpMatch({'cr': '99', 'xp': 1}), isEmpty);
    });
  });

  group('pb_matches_cr', () {
    test('every band edge', () {
      final edges = {
        '0': 2,
        '1/2': 2,
        '4': 2,
        '5': 3,
        '8': 3,
        '9': 4,
        '12': 4,
        '13': 5,
        '16': 5,
        '17': 6,
        '20': 6,
        '21': 7,
        '24': 7,
        '25': 8,
        '28': 8,
        '29': 9,
        '30': 9,
      };
      edges.forEach((cr, pb) {
        expect(pbMatchesCr({'cr': cr, 'pb': pb}), isEmpty, reason: cr);
        expect(pbMatchesCr({'cr': cr, 'pb': pb + 1}), hasLength(1), reason: cr);
      });
    });
  });

  group('hp_matches_dice', () {
    test('hand-checked blocks', () {
      // 3d8: 13.5 rounds to 13; Con 14 is +2 on 3 dice = +6; 13 + 6 = 19.
      expect(hpMatchesDice(_creature()), isEmpty);
      // 20d10 + 40: 110 + 40 = 150, Con 14 (+2) × 20 dice = 40.
      expect(hpMatchesDice(_creature(hp: 150, dice: '20d10 + 40')), isEmpty);
      // 4d6 with Con 10: 14, no bonus.
      expect(hpMatchesDice(_creature(hp: 14, dice: '4d6', con: 10)), isEmpty);
      // 6d8 + 6 with Con 12: 27 + 6 = 33.
      expect(
        hpMatchesDice(_creature(hp: 33, dice: '6d8 + 6', con: 12)),
        isEmpty,
      );
    });

    test(
      'warns on a wrong average or a bonus that Constitution cannot explain',
      () {
        expect(_codes(hpMatchesDice(_creature(hp: 20))), ['rules.hp-dice']);
        expect(
          _codes(hpMatchesDice(_creature(hp: 19, dice: '3d8+9'))),
          containsAll(['rules.hp-con']),
        );
        expect(hpMatchesDice(_creature(hp: 'lots')), isEmpty);
        expect(hpMatchesDice(_creature(dice: 'a few')), isEmpty);
      },
    );

    test('negative bonuses work', () {
      // 2d6 with Con 8 (-1 each): 7 - 2 = 5.
      expect(hpMatchesDice(_creature(hp: 5, dice: '2d6-2', con: 8)), isEmpty);
    });
  });

  group('save and skill bonuses', () {
    test('saves: modifier or modifier plus the bonus', () {
      // Dex 14 is +2; PB 2.
      expect(
        saveBonusPlausible(
          _creature(
            extra: {
              'saves': {'dex': 2},
            },
          ),
        ),
        isEmpty,
      );
      expect(
        saveBonusPlausible(
          _creature(
            extra: {
              'saves': {'dex': 4},
            },
          ),
        ),
        isEmpty,
      );
      expect(
        _codes(
          saveBonusPlausible(
            _creature(
              extra: {
                'saves': {'dex': 5},
              },
            ),
          ),
        ),
        ['rules.save-bonus'],
      );
      expect(
        saveBonusPlausible(
          _creature(
            extra: {
              'saves': {'luck': 5},
            },
          ),
        ),
        isEmpty,
      );
    });

    test('skills: none, proficient or Expertise', () {
      // Dex 14 is +2; PB 2: 2, 4 or 6.
      for (final ok in [2, 4, 6]) {
        expect(
          skillBonusPlausible(
            _creature(
              extra: {
                'skills': {'stealth': ok},
              },
            ),
          ),
          isEmpty,
        );
      }
      expect(
        _codes(
          skillBonusPlausible(
            _creature(
              extra: {
                'skills': {'stealth': 5},
              },
            ),
          ),
        ),
        ['rules.skill-bonus'],
      );
      expect(
        skillBonusPlausible(
          _creature(
            extra: {
              'skills': {'Sleight of Hand': 4},
            },
          ),
        ),
        isEmpty,
      );
      expect(
        skillBonusPlausible(
          _creature(
            extra: {
              'skills': {'basket_weaving': 40},
            },
          ),
        ),
        isEmpty,
      );
    });

    test('without a CR or Proficiency Bonus there is nothing to compare', () {
      final d =
          _creature(
              extra: {
                'saves': {'dex': 99},
              },
            )
            ..remove('pb')
            ..remove('cr');
      expect(saveBonusPlausible(d), isEmpty);
    });

    test('the bonus falls back to the CR table', () {
      final d = _creature(
        extra: {
          'saves': {'dex': 4},
        },
      )..remove('pb');
      expect(saveBonusPlausible(d), isEmpty);
    });
  });

  group('passive_perception_matches', () {
    test('uses the Perception bonus when there is one, else Wisdom', () {
      // Wis 12 is +1; Perception +3 gives 13.
      expect(
        passivePerceptionMatches(
          _creature(
            extra: {
              'skills': {'perception': 3},
              'senses': {'passive_perception': 13},
            },
          ),
        ),
        isEmpty,
      );
      expect(
        passivePerceptionMatches(
          _creature(
            extra: {
              'senses': {'passive_perception': 11},
            },
          ),
        ),
        isEmpty,
      );
      expect(
        _codes(
          passivePerceptionMatches(
            _creature(
              extra: {
                'senses': {'passive_perception': 14},
              },
            ),
          ),
        ),
        ['rules.passive-perception'],
      );
      expect(passivePerceptionMatches(_creature()), isEmpty);
    });
  });
}
