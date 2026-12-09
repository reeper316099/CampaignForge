/// The plain XP sum shown on an encounter. It is only a sum: no difficulty
/// rating is shown, because none has been verified in the SRD text.
library;

import '../format/entity_ref.dart';

/// Result of adding up an encounter's listed creatures.
typedef EncounterXp = ({int total, List<EntityRef> unknown});

/// Adds XP × count for each listed creature. [xpOf] returns a creature's XP, or
/// null if it is missing or has none written. Those creatures are reported in
/// `unknown` and add nothing.
EncounterXp encounterXp(
  Map<String, Object?> data,
  int? Function(EntityRef ref) xpOf,
) {
  var total = 0;
  final unknown = <EntityRef>[];
  if (data['creatures'] case final List<Object?> list) {
    for (final item in list.whereType<Map<Object?, Object?>>()) {
      final ref = switch (item['ref']) {
        final String s => EntityRef.tryParse(s),
        _ => null,
      };
      final count = switch (item['count']) {
        final int n when n > 0 => n,
        _ => 1,
      };
      if (ref == null) continue;
      final xp = xpOf(ref);
      if (xp == null) {
        unknown.add(ref);
      } else {
        total += xp * count;
      }
    }
  }
  return (total: total, unknown: unknown);
}
