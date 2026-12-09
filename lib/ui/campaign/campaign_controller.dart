/// State of the open campaign: where you are, what is filtered and selected,
/// and the actions screens can take.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../data/campaign_export.dart';
import '../../data/campaign_files.dart';
import '../../data/campaign_images.dart';
import '../../data/campaign_repo.dart';
import '../../domain/campaign/campaign_model.dart';
import '../../domain/campaign/entity_model.dart';
import '../../domain/campaign/listing.dart';
import '../../domain/campaign/provenance.dart';
import '../../domain/export/export_core.dart';
import '../../domain/export/pdf_writer.dart';
import '../../domain/format/entity_ref.dart';
import '../ai_studio/studio_controller.dart';
import '../entity/entity_draft.dart';
import '../shell/platform_services.dart';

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

/// The AI Studio.
final class StudioSection extends Section {
  /// Creates it.
  const StudioSection();
}

/// One open campaign's screen state.
class CampaignController extends ChangeNotifier {
  /// Wraps an open repository.
  CampaignController(
    this.repo, {
    DateTime Function()? now,
    this.platform = const PlatformServices(),
    int promptWarnChars = 60000,
    void Function(int)? onPromptLimit,
  }) : now = now ?? DateTime.now {
    pins = repo.pins;
    studio = StudioController(
      repo,
      platform: platform,
      warnLimit: promptWarnChars,
      onLimitChanged: onPromptLimit,
    );
    _changes = repo.changes.listen((_) => _onChange());
  }

  /// The campaign.
  final CampaignRepo repo;

  /// Clock for relative dates.
  final DateTime Function() now;

  /// Pickers, clipboard and links.
  final PlatformServices platform;

  late final StreamSubscription<void> _changes;

  /// The AI Studio's state.
  late final StudioController studio;

  /// The open entry; null while a list or summary is showing.
  EntityDraft? draft;

  /// Entries shown first in lists.
  Set<EntityRef> pins = {};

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

  /// Good news for the user, such as where an export went.
  String? notice;

  /// A folder the notice can open.
  String? noticeFolder;

  /// True while an export is being made.
  bool exporting = false;

  /// False if outside edits can't be watched.
  bool watching = true;

  /// Starts watching for outside edits.
  Future<void> startWatching() async {
    watching = await repo.watch();
    notifyListeners();
  }

  void _onChange() {
    pins = repo.pins;
    // Drop ticks for entries that no longer exist.
    selected = selected.where((ref) => repo.index[ref] != null).toSet();
    notifyListeners();
  }

  /// Moves to [next], clearing filters and ticks. An open entry is saved
  /// first; if it can't be, the user stays on it.
  void go(Section next) {
    if (draft != null) {
      unawaited(
        leaveEntry().then((left) {
          if (left) go(next);
        }),
      );
      return;
    }
    section = next;
    filter = const ListFilter();
    selected = {};
    notifyListeners();
  }

  /// Opens [ref] for reading and editing, saving any entry already open.
  Future<void> openEntry(EntityRef ref) async {
    if (draft?.ref == ref) return;
    final entry = repo.index[ref];
    if (entry == null || (playersView && !entry.playersCanSee)) return;
    if (!await leaveEntry()) return;
    draft = EntityDraft(repo, ref);
    selected = {};
    notifyListeners();
  }

  /// Saves and closes the open entry. False means it could not be saved and
  /// is still open.
  Future<bool> leaveEntry() async {
    final current = draft;
    if (current == null) return true;
    _running++;
    final bool saved;
    try {
      // A deleted file has nothing left to save into.
      saved = current.missing || await current.flush();
    } finally {
      _running--;
    }
    if (!saved) {
      notifyListeners();
      return false;
    }
    if (identical(draft, current)) {
      draft = null;
      notifyListeners();
      current.dispose();
    }
    return true;
  }

  /// Closes the open entry, dropping changes that could not be saved.
  void discardEntry() {
    final current = draft;
    draft = null;
    notifyListeners();
    current?.dispose();
  }

  /// Turns players view on or off.
  void togglePlayersView() {
    unawaited(draft?.flush());
    playersView = !playersView;
    final open = draft;
    if (playersView &&
        open != null &&
        !(repo.index[open.ref]?.playersCanSee ?? false)) {
      unawaited(leaveEntry());
    }
    // These screens are about preparation, which players must not see.
    final hidden = switch (section) {
      ReviewSection() ||
      StubsSection() ||
      TrashSection() ||
      StudioSection() => true,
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

  /// What the current section lists, pinned entries first.
  List<EntityEntry> get entries {
    final all = _sectionEntries;
    return playersView
        ? all
        : [
            ...all.where((e) => pins.contains(e.ref)),
            ...all.where((e) => !pins.contains(e.ref)),
          ];
  }

  List<EntityEntry> get _sectionEntries => switch (section) {
    TypeSection(:final type) => _list(type: type),
    ReviewSection() => _list().where(_isDraft).toList(),
    StubsSection() => _list().where((e) => e.isStub).toList(),
    OverviewSection() || TrashSection() || StudioSection() => const [],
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

  /// True while an action is still working, including a pending autosave.
  bool get busy {
    final d = draft;
    return _running > 0 ||
        studio.busy ||
        (d != null &&
            (d.busy ||
                (d.dirty && d.conflict == null && d.state != SaveState.error)));
  }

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

  /// Hides the good-news message, opening its folder if it has one.
  void dismissNotice({bool open = false}) {
    final folder = noticeFolder;
    notice = null;
    noticeFolder = null;
    notifyListeners();
    if (open && folder != null) unawaited(platform.showFolder(folder));
  }

  /// Makes an export on a background isolate and saves it where the user says.
  Future<void> runExport(ExportRequest request, {PdfFonts? fonts}) async {
    if (exporting) return;
    exporting = true;
    notice = null;
    problem = null;
    notifyListeners();
    try {
      final plan = await planExport(
        root: repo.files.root,
        pack: repo.pack,
        title: repo.info.title,
        request: request,
        fonts: fonts,
      );
      if (plan.count == 0) {
        problem = request.audience == ExportAudience.players
            ? 'Nothing is marked for players yet, so there is nothing to export. Set an entry to Players first.'
            : 'There is nothing to export yet.';
      } else if (plan.isFolder) {
        final parent = await platform.pickFolder(confirmLabel: 'Export here');
        if (parent != null) {
          final folder = await writeExportFolder(
            plan,
            repo.files,
            Directory(parent),
          );
          notice =
              'Exported ${plan.count} entries to a new folder: ${folder.path}';
          noticeFolder = folder.path;
        }
      } else {
        final file = plan.files.single;
        final extension = p.extension(file.path).substring(1);
        final saved = await platform.saveFile(
          plan.suggestedName,
          file.bytes,
          label: extension.toUpperCase(),
          extensions: [extension],
        );
        if (saved) notice = 'Export saved.';
      }
    } on Exception catch (e) {
      problem = 'The export did not work: $e';
    } finally {
      exporting = false;
      notifyListeners();
    }
  }

  /// Shows a message to the user.
  void report(String message) {
    problem = message;
    notifyListeners();
  }

  /// Hides the current message.
  void dismissProblem() {
    problem = null;
    notifyListeners();
  }

  /// Pins or unpins an entry.
  Future<void> setPinned(EntityRef ref, {required bool pinned}) async {
    await _guard('Pinning failed', () => repo.setPinned(ref, pinned: pinned));
  }

  /// Makes the placeholder for a missing link.
  Future<void> createStub(EntityRef ref) async {
    await _guard('The stub could not be created', () async {
      if (!await repo.createStub(ref)) {
        problem = 'No stub was made: "$ref" is not a free, valid entry.';
        notifyListeners();
      }
    });
  }

  /// Checks and stores a picture; returns its path, or null with a message.
  Future<String?> addImage(
    Uint8List bytes, {
    required String folder,
    required String name,
  }) async {
    String? path;
    await _guard('The image was not added', () async {
      switch (await importImage(
        repo.files,
        bytes: bytes,
        folder: folder,
        name: name,
      )) {
        case ImageAdded(path: final added):
          path = added;
        case ImageRefused(:final reason):
          problem = 'The image was not added: $reason';
          notifyListeners();
      }
    });
    return path;
  }

  /// [addImage] for a file on disk.
  Future<String?> addImageFile(String source, {required String folder}) async {
    final read = await readSourceImage(source);
    final bytes = read.bytes;
    if (bytes == null) {
      problem = 'The image was not added: ${read.problem}';
      notifyListeners();
      return null;
    }
    return addImage(
      bytes,
      folder: folder,
      name: p.basenameWithoutExtension(source),
    );
  }

  /// Lets the user choose a picture for the campaign card.
  Future<void> chooseCover() async {
    final picked = await platform.pickImages();
    if (picked.isEmpty) return;
    final path = await addImageFile(picked.first, folder: 'covers');
    if (path != null) await saveInfo(repo.info.copyWith(cover: path));
  }

  /// Changes an entry's id and follows it.
  Future<void> renameEntry(EntityRef ref, String newSlug) async {
    if (!await leaveEntry()) return;
    await _guard('The id was not changed', () async {
      switch (await repo.rename(ref, newSlug)) {
        case Renamed(ref: final next, :final unreadable):
          if (unreadable.isNotEmpty) {
            problem =
                'These files could not be read and may still use the old id: '
                '${unreadable.join(', ')}';
          }
          await openEntry(next);
        case RenameRefused(:final reason):
          problem = 'The id was not changed: $reason';
          await openEntry(ref);
      }
      notifyListeners();
    });
  }

  /// Closes the open entry and moves it to the trash.
  Future<void> trashEntry(EntityRef ref) async {
    if (!await leaveEntry()) return;
    await _guard('Moving to trash failed', () => repo.moveToTrash([ref]));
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
    draft?.dispose();
    unawaited(_changes.cancel());
    super.dispose();
  }
}
