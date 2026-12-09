/// What lists show: filtering, sorting, and what players may see.
library;

import '../format/entity_ref.dart';
import 'entity_model.dart';
import 'index.dart';
import 'provenance.dart';
import 'search.dart';

/// Ways to order a list.
enum EntitySort {
  /// A to Z.
  name,

  /// Most recently changed first.
  updated,

  /// Newest first.
  created,
}

/// The filters above a list. Empty means "don't filter".
class ListFilter {
  /// Creates a filter.
  const ListFilter({
    this.query = '',
    this.tags = const {},
    this.origins = const {},
    this.playersCanSee,
    this.hasImage,
  });

  /// Search words.
  final String query;

  /// Every one of these tags is required.
  final Set<String> tags;

  /// Any of these origins.
  final Set<Origin> origins;

  /// Only this visibility.
  final bool? playersCanSee;

  /// Only with, or without, an image.
  final bool? hasImage;

  /// True if anything narrows the list.
  bool get isActive =>
      query.trim().isNotEmpty ||
      tags.isNotEmpty ||
      origins.isNotEmpty ||
      playersCanSee != null ||
      hasImage != null;

  /// Copy with some values replaced. The two-state filters take a function so
  /// they can be cleared back to null.
  ListFilter copyWith({
    String? query,
    Set<String>? tags,
    Set<Origin>? origins,
    bool? Function()? playersCanSee,
    bool? Function()? hasImage,
  }) => ListFilter(
    query: query ?? this.query,
    tags: tags ?? this.tags,
    origins: origins ?? this.origins,
    playersCanSee: playersCanSee == null ? this.playersCanSee : playersCanSee(),
    hasImage: hasImage == null ? this.hasImage : hasImage(),
  );
}

/// Entries of [type] (or all) matching [filter], in order.
///
/// With [playersView] only player-visible entries are returned, whatever the
/// filter says, and searching looks only at what players can see.
List<EntityEntry> listEntries(
  CampaignIndex index, {
  required Origin Function(EntityRef) originOf,
  required DateTime Function(EntityEntry) createdOf,
  String? type,
  ListFilter filter = const ListFilter(),
  EntitySort sort = EntitySort.name,
  bool playersView = false,
}) {
  final Iterable<EntityEntry> candidates = filter.query.trim().isEmpty
      ? index.entries
      : search(
          index,
          filter.query,
          playersView: playersView,
        ).map((hit) => hit.entry);
  final result = [
    for (final entry in candidates)
      if ((type == null || entry.ref.type == type) &&
          (!playersView || entry.playersCanSee) &&
          filter.tags.every(entry.tags.contains) &&
          (playersView ||
              filter.origins.isEmpty ||
              filter.origins.contains(originOf(entry.ref))) &&
          (filter.playersCanSee == null ||
              entry.playersCanSee == filter.playersCanSee) &&
          (filter.hasImage == null || entry.hasImage == filter.hasImage))
        entry,
  ];
  int byName(EntityEntry a, EntityEntry b) {
    final names = a.name.toLowerCase().compareTo(b.name.toLowerCase());
    return names != 0 ? names : '${a.ref}'.compareTo('${b.ref}');
  }

  int newestFirst(DateTime a, DateTime b, EntityEntry x, EntityEntry y) {
    final times = b.compareTo(a);
    return times != 0 ? times : byName(x, y);
  }

  result.sort(
    (a, b) => switch (sort) {
      EntitySort.name => byName(a, b),
      EntitySort.updated => newestFirst(a.modified, b.modified, a, b),
      EntitySort.created => newestFirst(createdOf(a), createdOf(b), a, b),
    },
  );
  return result;
}
