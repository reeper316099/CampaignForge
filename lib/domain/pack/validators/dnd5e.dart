/// Advisory checks for the 5E pack. Every one returns warnings, worded as
/// "verify", never "wrong". Tables are copied from the SRD 5.2.1 (page numbers
/// in the comments) and are compared with the PDF by `test/domain/srd_spot_test`.
library;

import '../../format/issue.dart';

/// "Experience Points by Challenge Rating", SRD 5.2.1 p. 256–257.
/// CR 0 is "0 or 10" in the SRD; 0 is the first value.
const Map<String, int> srdXpByCr = {
  '0': 0,
  '1/8': 25,
  '1/4': 50,
  '1/2': 100,
  '1': 200,
  '2': 450,
  '3': 700,
  '4': 1100,
  '5': 1800,
  '6': 2300,
  '7': 2900,
  '8': 3900,
  '9': 5000,
  '10': 5900,
  '11': 7200,
  '12': 8400,
  '13': 10000,
  '14': 11500,
  '15': 13000,
  '16': 15000,
  '17': 18000,
  '18': 20000,
  '19': 22000,
  '20': 25000,
  '21': 33000,
  '22': 41000,
  '23': 50000,
  '24': 62000,
  '25': 75000,
  '26': 90000,
  '27': 105000,
  '28': 120000,
  '29': 135000,
  '30': 155000,
};

/// "Proficiency Bonus by Challenge Rating", SRD 5.2.1 p. 257.
int? srdProficiencyForCr(String cr) {
  final n = switch (cr) {
    '1/8' || '1/4' || '1/2' => 0,
    final s => int.tryParse(s),
  };
  if (n == null || n < 0 || n > 30) return null;
  if (n <= 4) return 2;
  if (n <= 8) return 3;
  if (n <= 12) return 4;
  if (n <= 16) return 5;
  if (n <= 20) return 6;
  if (n <= 24) return 7;
  if (n <= 28) return 8;
  return 9;
}

/// Which ability each skill uses (SRD 5.2.1 "Skills" table, p. 8).
const Map<String, String> skillAbility = {
  'acrobatics': 'dex',
  'animal_handling': 'wis',
  'arcana': 'int',
  'athletics': 'str',
  'deception': 'cha',
  'history': 'int',
  'insight': 'wis',
  'intimidation': 'cha',
  'investigation': 'int',
  'medicine': 'wis',
  'nature': 'int',
  'perception': 'wis',
  'performance': 'cha',
  'persuasion': 'cha',
  'religion': 'int',
  'sleight_of_hand': 'dex',
  'stealth': 'dex',
  'survival': 'wis',
};

/// The ability modifier for a score: (score − 10) ÷ 2, rounded down.
int abilityModifier(int score) => ((score - 10) / 2).floor();

const _abilities = ['str', 'dex', 'con', 'int', 'wis', 'cha'];

const _verify = 'looks inconsistent with SRD guidance, verify';

Map<String, int>? _scores(Map<String, Object?> data) {
  if (data['abilities'] is! Map<Object?, Object?>) return null;
  final raw = data['abilities']! as Map<Object?, Object?>;
  final scores = <String, int>{};
  for (final key in _abilities) {
    final v = raw[key];
    if (v is! int) return null;
    scores[key] = v;
  }
  return scores;
}

int? _pb(Map<String, Object?> data) {
  if (data['pb'] case final int pb) return pb;
  return switch (data['cr']) {
    final String cr => srdProficiencyForCr(cr),
    _ => null,
  };
}

String _name(String raw) => raw.toLowerCase().replaceAll(' ', '_');

/// Ability scores must be 1 to 30.
List<Issue> abilitiesInRange(Map<String, Object?> data) {
  final raw = data['abilities'];
  if (raw is! Map<Object?, Object?>) return const [];
  return [
    for (final e in raw.entries)
      if (e.value case final int v when v < 1 || v > 30)
        Issue.warning(
          'rules.ability-range',
          '${e.key} is $v: ability scores run 1 to 30 in the SRD, verify.',
        ),
  ];
}

/// XP should match the CR table.
List<Issue> crXpMatch(Map<String, Object?> data) {
  final cr = data['cr'];
  final xp = data['xp'];
  if (cr is! String || xp is! int) return const [];
  final expected = srdXpByCr[cr];
  if (expected == null) return const [];
  // The SRD lists "0 or 10" for CR 0.
  if (xp == expected || (cr == '0' && xp == 10)) return const [];
  return [
    Issue.warning(
      'rules.cr-xp',
      'XP $xp for CR $cr $_verify (the SRD table gives $expected).',
    ),
  ];
}

/// The proficiency bonus should match the CR table.
List<Issue> pbMatchesCr(Map<String, Object?> data) {
  final cr = data['cr'];
  final pb = data['pb'];
  if (cr is! String || pb is! int) return const [];
  final expected = srdProficiencyForCr(cr);
  if (expected == null || pb == expected) return const [];
  return [
    Issue.warning(
      'rules.pb-cr',
      'Proficiency Bonus +$pb for CR $cr $_verify '
          '(the SRD table gives +$expected).',
    ),
  ];
}

/// Average HP should equal the dice average plus the Constitution bonus on
/// every die, rounded down.
List<Issue> hpMatchesDice(Map<String, Object?> data) {
  final avg = data['hp_average'];
  final dice = data['hp_dice'];
  final scores = _scores(data);
  if (avg is! int || dice is! String || scores == null) return const [];
  final m = RegExp(r'^\s*(\d+)d(\d+)\s*(?:([+-])\s*(\d+))?\s*$')
      .firstMatch(dice);
  if (m == null) return const [];
  final count = int.parse(m.group(1)!);
  final sides = int.parse(m.group(2)!);
  final bonus = m.group(4) == null
      ? 0
      : int.parse(m.group(4)!) * (m.group(3) == '-' ? -1 : 1);
  // count × (sides + 1) ÷ 2, rounded down, then the fixed bonus.
  final expected = (count * (sides + 1) / 2).floor() + bonus;
  final fromCon = count * abilityModifier(scores['con']!);
  final out = <Issue>[];
  if (avg != expected) {
    out.add(
      Issue.warning(
        'rules.hp-dice',
        'Hit Points $avg with $dice $_verify (the dice average is $expected).',
      ),
    );
  }
  if (bonus != fromCon) {
    out.add(
      Issue.warning(
        'rules.hp-con',
        'The $dice bonus of $bonus $_verify: Constitution '
            '${scores['con']} adds $fromCon over $count dice.',
      ),
    );
  }
  return out;
}

/// A save should be the ability modifier, plus the Proficiency Bonus if the
/// creature is proficient.
List<Issue> saveBonusPlausible(Map<String, Object?> data) {
  final saves = data['saves'];
  final scores = _scores(data);
  final pb = _pb(data);
  if (saves is! Map<Object?, Object?> || scores == null || pb == null) {
    return const [];
  }
  final out = <Issue>[];
  for (final e in saves.entries) {
    final key = '${e.key}'.toLowerCase();
    final score = scores[key];
    if (score == null || e.value is! int) continue;
    final mod = abilityModifier(score);
    if (e.value != mod && e.value != mod + pb) {
      out.add(
        Issue.warning(
          'rules.save-bonus',
          '$key save ${e.value} $_verify (modifier $mod, or ${mod + pb} '
              'with Proficiency Bonus +$pb).',
        ),
      );
    }
  }
  return out;
}

/// A skill should be the modifier, plus the bonus once (proficient) or twice
/// (Expertise).
List<Issue> skillBonusPlausible(Map<String, Object?> data) {
  final skills = data['skills'];
  final scores = _scores(data);
  final pb = _pb(data);
  if (skills is! Map<Object?, Object?> || scores == null || pb == null) {
    return const [];
  }
  final out = <Issue>[];
  for (final e in skills.entries) {
    final name = _name('${e.key}');
    final ability = skillAbility[name];
    if (ability == null || e.value is! int) continue;
    final mod = abilityModifier(scores[ability]!);
    final ok = {mod, mod + pb, mod + 2 * pb};
    if (!ok.contains(e.value)) {
      out.add(
        Issue.warning(
          'rules.skill-bonus',
          '${e.key} ${e.value} $_verify (${ability.toUpperCase()} modifier '
              '$mod; proficient ${mod + pb}; Expertise ${mod + 2 * pb}).',
        ),
      );
    }
  }
  return out;
}

/// Passive Perception is 10 plus the Perception bonus (the Wisdom modifier if
/// the creature has no Perception skill).
List<Issue> passivePerceptionMatches(Map<String, Object?> data) {
  final senses = data['senses'];
  final scores = _scores(data);
  if (senses is! Map<Object?, Object?> || scores == null) return const [];
  final passive = senses['passive_perception'];
  if (passive is! int) return const [];
  var bonus = abilityModifier(scores['wis']!);
  if (data['skills'] case final Map<Object?, Object?> skills) {
    for (final e in skills.entries) {
      if (_name('${e.key}') == 'perception' && e.value is int) {
        bonus = e.value! as int;
      }
    }
  }
  if (passive == 10 + bonus) return const [];
  return [
    Issue.warning(
      'rules.passive-perception',
      'Passive Perception $passive $_verify (10 plus the Perception bonus '
          '$bonus is ${10 + bonus}).',
    ),
  ];
}
