/// Full-text search over the index. A plain scan is fast enough at the sizes
/// this app targets, and it never goes stale.
library;

import 'entity_model.dart';
import 'index.dart';

/// One result; a higher [score] is a better match.
typedef SearchHit = ({EntityEntry entry, int score});

/// Points for [term] depending on the best place it appears, or 0 for nowhere.
int _score(EntityEntry entry, String name, String term, bool playersView) {
  if (name == term) return 100;
  if (name.startsWith(term)) return 80;
  if (name.contains(term)) return 60;
  if (entry.tags.any((t) => t.contains(term))) return 40;
  if (entry.summary.toLowerCase().contains(term)) return 30;
  // Ids, fields and bodies can hold DM-only words, so players can't search
  // them.
  if (playersView) return 0;
  if (entry.ref.slug.contains(term)) return 20;
  if (entry.fieldText.contains(term)) return 10;
  if (entry.bodyText.contains(term)) return 5;
  return 0;
}

/// Entities matching every word of [query], best first, then by name.
///
/// With [playersView], only player-visible entities are searched, and only
/// their name, tags and summary.
List<SearchHit> search(
  CampaignIndex index,
  String query, {
  String? type,
  bool playersView = false,
}) {
  final terms = query
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .where((t) => t.isNotEmpty)
      .toList();
  if (terms.isEmpty) return const [];
  final hits = <SearchHit>[];
  for (final entry in index.entries) {
    if (type != null && entry.ref.type != type) continue;
    if (playersView && !entry.playersCanSee) continue;
    final name = entry.name.toLowerCase();
    var total = 0;
    var matchedAll = true;
    for (final term in terms) {
      final score = _score(entry, name, term, playersView);
      if (score == 0) {
        matchedAll = false;
        break;
      }
      total += score;
    }
    if (matchedAll) hits.add((entry: entry, score: total));
  }
  return hits..sort((a, b) {
    final byScore = b.score.compareTo(a.score);
    if (byScore != 0) return byScore;
    final byName = a.entry.name.compareTo(b.entry.name);
    return byName != 0 ? byName : '${a.entry.ref}'.compareTo('${b.entry.ref}');
  });
}
