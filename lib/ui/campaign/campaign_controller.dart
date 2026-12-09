/// State of the open campaign: where you are, what is filtered and selected,
/// and the actions screens can take.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../data/campaign_files.dart';
import '../../data/campaign_repo.dart';
import '../../domain/campaign/campaign_model.dart';
import '../../domain/campaign/entity_model.dart';
import '../../domain/campaign/listing.dart';
import '../../domain/campaign/provenance.dart';
import '../../domain/format/entity_ref.dart';

/// Where the user is. `sealed`, so every screen switch handles all of them.
sealed class Section {
  const Section();
}

/// The campaign summary.
final class OverviewSection extends Section {
  /// Creates it.
  const OverviewSection();
}

/// Entries of one type.
final class TypeSection extends Section {
  /// Creates it.
  const TypeSection(this.type);

  /// Type key.
  final String type;

  @override
  bool operator ==(Object other) => other is TypeSection && other.type == type;

  @override
  int get hashCode => type.hashCode;
}

/// AI drafts waiting to be read.
final class ReviewSection extends Section {
  /// Creates it.
  const ReviewSection();
}

/// Placeholder entries made for missing links.
final class StubsSection extends Section {
  /// Creates it.
  const StubsSection();
}

/// Deleted entries.
final class TrashSection extends Section {
  /// Creates it.
  const TrashSection();
}

/// One open campaign's screen state.
class CampaignController extends ChangeNotifier {
  /// Wraps an open repository.
  CampaignController(this.repo, {DateTime Function()? now})
    : now = now ?? DateTime.now {
    _changes = repo.changes.listen((_) => _onChange());
  }

  /// The campaign.
  final CampaignRepo repo;

  /// Clock for relative dates.
  final DateTime Function() now;

  late final StreamSubscription<void> _changes;

  /// Current place.
  Section section = const OverviewSection();

  /// Shows only what players may see.
  bool playersView = false;

  /// Filters of the current list.
  ListFilter filter = const ListFilter();

  /// Sort order, kept across sections.
  EntitySort sort = EntitySort.name;

  /// Grid or rows.
  bool grid = true;

  /// Ticked entries.
  Set<EntityRef> selected = {};

  /// A message for the user.
  String? problem;

  /// False if outside edits can't be watched.
  bool watching = true;

  /// Starts watching for outside edits.
  Future<void> startWatching() async {
    watching = await repo.watch();
    notifyListeners();
  }

  void _onChange() {
    // Drop ticks for entries that no longer exist.
    selected = selected.where((ref) => repo.index[ref] != null).toSet();
    notifyListeners();
  }

  /// Moves to [next], clearing filters and ticks.
  void go(Section next) {
    section = next;
    filter = const ListFilter();
    selected = {};
    notifyListeners();
  }

  /// Turns players view on or off.
  void togglePlayersView() {
    playersView = !playersView;
    // These screens are about preparation, which players must not see.
    final hidden = switch (section) {
      ReviewSection() || StubsSection() || TrashSection() => true,
      OverviewSection() || TypeSection() => false,
    };
    if (hidden) section = const OverviewSection();
    filter = const ListFilter();
    selected = {};
    notifyListeners();
  }

  /// Changes the filters; hidden entries are unticked.
  void setFilter(ListFilter next) {
    filter = next;
    final shown = {for (final e in entries) e.ref};
    selected = selected.intersection(shown);
    notifyListeners();
  }

  /// Changes the order.
  void setSort(EntitySort next) {
    sort = next;
    notifyListeners();
  }

  /// Switches between grid and rows.
  void setGrid({required bool value}) {
    grid = value;
    notifyListeners();
  }

  /// Ticks or unticks an entry.
  void toggleSelected(EntityRef ref) {
    selected = selected.contains(ref)
        ? selected.difference({ref})
        : {...selected, ref};
    notifyListeners();
  }

  /// Ticks everything shown, or nothing.
  void selectAll({required bool value}) {
    selected = value ? {for (final e in entries) e.ref} : {};
    notifyListeners();
  }

  /// When an entry was created; outside files fall back to their change time.
  DateTime createdOf(EntityEntry entry) =>
      repo.provenanceOf(entry.ref)?.createdAt ?? entry.modified;

  List<EntityEntry> _list({String? type, ListFilter? using}) => listEntries(
    repo.index,
    originOf: repo.originOf,
    createdOf: createdOf,
    type: type,
    filter: using ?? filter,
    sort: sort,
    playersView: playersView,
  );

  /// What the current section lists.
  List<EntityEntry> get entries => switch (section) {
    TypeSection(:final type) => _list(type: type),
    ReviewSection() => _list().where(_isDraft).toList(),
    StubsSection() => _list().where((e) => e.isStub).toList(),
    OverviewSection() || TrashSection() => const [],
  };

  /// Everything visible, ignoring filters.
  List<EntityEntry> get allVisible => _list(using: const ListFilter());

  bool _isDraft(EntityEntry entry) =>
      repo.originOf(entry.ref) == Origin.aiDraft;

  /// Visible entries per type.
  Map<String, int> get counts {
    final counts = <String, int>{};
    for (final entry in allVisible) {
      counts[entry.ref.type] = (counts[entry.ref.type] ?? 0) + 1;
    }
    return counts;
  }

  /// Number of AI drafts.
  int get reviewCount => repo.index.entries.where(_isDraft).length;

  /// Number of stubs.
  int get stubCount => repo.index.entries.where((e) => e.isStub).length;

  int _running = 0;

  /// True while an action is still working.
  bool get busy => _running > 0;

  /// Runs an action, turning failures into a visible message.
  Future<bool> _guard(String what, Future<void> Function() action) async {
    _running++;
    try {
      await action();
      return true;
    } on RefusedFile catch (e) {
      problem = '$what: $e';
    } on FileSystemException catch (e) {
      problem = '$what: ${e.message} ${e.path ?? ''}';
    } on Exception catch (e) {
      problem = '$what: $e';
    } finally {
      _running--;
    }
    notifyListeners();
    return false;
  }

  /// Hides the current message.
  void dismissProblem() {
    problem = null;
    notifyListeners();
  }

  /// Creates an entry and shows its list.
  Future<void> createEntity(String type, String name) async {
    await _guard('It could not be created', () async {
      await repo.createEntity(type, name);
      go(TypeSection(type));
    });
  }

  Future<void> _bulk(String what, Future<BulkResult> Function() action) async {
    await _guard(what, () async {
      final result = await action();
      if (result.skipped.isNotEmpty) {
        problem =
            '$what: skipped files that could not be read: '
            '${result.skipped.join(', ')}';
        notifyListeners();
      }
    });
  }

  /// Adds a tag to the ticked entries.
  Future<void> addTag(String tag) =>
      _bulk('Adding the tag', () => repo.editTags(selected, add: {tag}));

  /// Removes a tag from the ticked entries.
  Future<void> removeTag(String tag) =>
      _bulk('Removing the tag', () => repo.editTags(selected, remove: {tag}));

  /// Changes who sees the ticked entries.
  Future<void> setVisibility({required bool playersCanSee}) => _bulk(
    'Changing visibility',
    () => repo.setVisibility(selected, playersCanSee: playersCanSee),
  );

  /// Moves the ticked entries to the trash.
  Future<void> trashSelected() async {
    await _guard(
      'Moving to trash failed',
      () => repo.moveToTrash(selected.toList()),
    );
  }

  /// Marks entries as read.
  Future<void> markReviewed(Iterable<EntityRef> refs) async {
    await _guard(
      'Marking as reviewed failed',
      () => repo.markReviewed(refs.toList()),
    );
  }

  /// Puts a trashed entry back.
  Future<void> restore(String id) async {
    await _guard('Restoring failed', () async {
      if (!await repo.restoreFromTrash(id)) {
        problem =
            'Not restored: another entry now uses that id. Rename or trash it '
            'first.';
      }
      notifyListeners();
    });
  }

  /// Permanently deletes the trash. The UI must have confirmed.
  Future<void> emptyTrash() async {
    await _guard('Emptying the trash failed', repo.emptyTrash);
  }

  /// Saves title, description and brief.
  Future<bool> saveInfo(CampaignInfo info) async {
    var saved = false;
    await _guard('The campaign could not be saved', () async {
      saved = await repo.saveInfo(info);
      if (!saved) {
        // Pick up the outside change so the next save starts from it.
        await repo.rescan();
        problem =
            'campaign.yaml changed outside the app, so nothing was '
            'overwritten. Check the new values and save again.';
        notifyListeners();
      }
    });
    return saved;
  }

  /// Re-reads everything from disk.
  Future<void> rescan() async {
    await _guard('Refreshing failed', repo.rescan);
  }

  @override
  void dispose() {
    unawaited(_changes.cancel());
    super.dispose();
  }
}
