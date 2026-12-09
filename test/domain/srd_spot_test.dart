// Compares values in the pack and validators with the SRD 5.2.1 text. The PDF
// is private (reference/ is not committed), so on CI this test is skipped; the
// table printed here is the "my value vs the SRD value" evidence.
import 'dart:io';

import 'package:campaign_forge/domain/pack/field_kinds.dart';
import 'package:campaign_forge/domain/pack/validators/dnd5e.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/packs.dart';

final _srd = File('reference/srd.txt');

void main() {
  final skip = _srd.existsSync() ? null : 'reference/srd.txt is not available';

  test('10 numbers and lists against the SRD text', () {
    final text = _srd.readAsStringSync();
    final rows = <List<String>>[];
    void check(String what, String mine, String srd, {required bool ok}) {
      rows.add([what, mine, srd, ok ? 'match' : 'DIFFERENT']);
      expect(ok, isTrue, reason: '$what: mine $mine, SRD $srd');
    }

    // The CR table, two columns per line: "1/8 25 15 13,000".
    final start = text.indexOf('Experience Points by Challenge Rating\nCR XP');
    final table = text.substring(start, start + 1200);
    int? srdXp(String cr) {
      for (final m in RegExp(
        r'^(\S+) ([\d,]+) (\S+) ([\d,]+)$',
        multiLine: true,
      ).allMatches(table)) {
        if (m[1] == cr) return int.parse(m[2]!.replaceAll(',', ''));
        if (m[3] == cr) return int.parse(m[4]!.replaceAll(',', ''));
      }
      final tail = text.substring(start + 1200, start + 1700);
      final m = RegExp('(?:^| )$cr ([\\d,]+)').firstMatch(tail);
      return m == null ? null : int.parse(m[1]!.replaceAll(',', ''));
    }

    for (final cr in ['1/8', '1/4', '1/2', '1', '5', '10', '20', '30']) {
      final srd = srdXp(cr);
      check(
        'XP at CR $cr',
        '${srdXpByCr[cr]}',
        '$srd',
        ok: srd == srdXpByCr[cr],
      );
    }

    final pbBlock = text
        .substring(text.indexOf('Proficiency Bonus by Challenge Rating'))
        .split('Traits')
        .first;
    for (final (band, pb) in [('0–4 +2', 2), ('29–30 +9', 9)]) {
      check(
        'PB band "$band"',
        '+$pb',
        pbBlock.contains(band) ? band : 'missing',
        ok: pbBlock.contains(band),
      );
    }

    final pack = shippedPack('dnd5e-srd');
    List<String> values(String type, String key) => [
      for (final f in pack.type(type)!.fields)
        if (f.key == key && f.kind is EnumKind) ...(f.kind as EnumKind).values,
    ];
    final types = values('creature', 'creature_type');
    final typeHits = [
      for (final t in types)
        if (RegExp(
          '^(${t}s?|${t.replaceFirst(RegExp('y\$'), 'ies')}) (are|is) ',
          multiLine: true,
        ).hasMatch(text))
          t,
    ];
    check(
      'creature types (${types.length})',
      types.join(', '),
      '${typeHits.length} described',
      ok: types.length == 14 && typeHits.length == 14,
    );

    final sizes = values('creature', 'size');
    check(
      'sizes',
      sizes.join(', '),
      'Tiny, Small, Medium, Large, Huge, Gargantuan',
      ok:
          text.contains('Tiny, Small, Medium, Large, Huge, or Gargantuan') &&
          sizes.join(', ') == 'Tiny, Small, Medium, Large, Huge, Gargantuan',
    );

    final schools = values('spell', 'school');
    final schoolBlock = text.substring(
      text.indexOf('Schools of Magic\nSchool'),
    );
    check(
      'spell schools (${schools.length})',
      schools.join(', '),
      'table present',
      ok:
          schools.length == 8 &&
          schools.every((s) => schoolBlock.substring(0, 900).contains('\n$s ')),
    );

    final rarities = values('item', 'rarity');
    final rarityBlock = text.substring(
      text.indexOf('Magic Item Rarities and Values\nRarity'),
    );
    check(
      'rarities (${rarities.length})',
      rarities.join(', '),
      'table present',
      ok: rarities.every((r) => rarityBlock.substring(0, 400).contains(r)),
    );

    final att = values('faction', 'attitude_to_party');
    check(
      'attitudes',
      att.join(', '),
      'Friendly, Indifferent, Hostile',
      ok: text.contains('Indifferent, Friendly, or Hostile') && att.length == 3,
    );

    // ignore: avoid_print
    print('\nSRD spot-checks (mine vs SRD 5.2.1 text)');
    for (final r in rows) {
      // ignore: avoid_print
      print(
        '  ${r[0].padRight(30)} mine: ${r[1].padRight(40).substring(0, 40)} '
        'SRD: ${r[2].padRight(30).substring(0, 30)} ${r[3]}',
      );
    }
    expect(rows.length, greaterThanOrEqualTo(10));
  }, skip: skip);
}
