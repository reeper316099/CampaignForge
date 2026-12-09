/// The entry being edited: what changed, when it is saved, and what happens
/// when the file changed underneath.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../data/campaign_files.dart';
import '../../data/campaign_repo.dart';
import '../../domain/format/entity_ref.dart';
import '../../domain/format/issue.dart';
import '../../domain/format/markdown/model.dart';
import '../../domain/format/markdown/writer.dart';
import '../../domain/format/yaml_writer.dart';
import '../../domain/pack/entity_file.dart';

/// How long typing must pause before saving.
const Duration autosaveDelay = Duration(milliseconds: 800);

/// What the indicator next to the name says.
enum SaveState {
  /// The file holds what is on screen.
  saved,

  /// There are changes waiting.
  unsaved,

  /// Writing now.
  saving,

  /// The last save failed; changes are still only in memory.
  error,
}

/// The file on disk, offered when it differs from what was loaded.
typedef DiskVersion = ({String content, String hash});

/// One open entry.
class EntityDraft extends ChangeNotifier {
  /// Loads [ref]. Check [missing] before using it.
  EntityDraft(this.repo, this.ref) {
    reload();
    _changes = repo.changes.listen((_) => _onRepoChange());
  }

  /// The campaign.
  final CampaignRepo repo;

  /// Which entry.
  final EntityRef ref;

  late final StreamSubscription<void> _changes;
  Timer? _timer;
  Future<bool>? _saving;
  bool _disposed = false;

  /// Front matter as shown. Empty if the file can't be read.
  Map<String, Object?> data = {};

  /// Problems found in the file.
  List<Issue> issues = const [];

  /// The body, parsed.
  MarkdownBody markdown = const MarkdownBody([]);

  /// The body exactly as in the file.
  String body = '';

  String _baseHash = '';
  int _edits = 0;
  int _savedEdits = 0;

  /// Reads the editor's current content; null until the editor changes it.
  List<Block>? Function()? bodySource;
  bool _bodyEdited = false;

  /// Goes up whenever the content is replaced from disk, so editors rebuild.
  int revision = 0;

  /// The file is gone or its front matter is broken.
  bool missing = false;

  /// Why the last save failed.
  String? error;

  /// Set when the file changed while there were unsaved edits.
  DiskVersion? conflict;

  SaveState _state = SaveState.saved;

  /// Current save status.
  SaveState get state => _state;

  /// True if closing now would lose something.
  bool get dirty => _edits != _savedEdits;

  /// A body Markdown can't hold is shown but never rewritten.
  bool get bodyReadOnly => markdown.unsupported.isNotEmpty;

  /// True while a save is running or scheduled.
  bool get busy => _saving != null;

  /// Replaces everything with the file's content, dropping unsaved edits.
  void reload() {
    _timer?.cancel();
    EntityDocument? document;
    try {
      document = repo.read(ref);
    } on RefusedFile catch (e) {
      error = e.reason;
    }
    final loaded = document?.parsed.data;
    missing = document == null || loaded == null;
    data = {...?loaded};
    markdown = document?.parsed.markdown ?? const MarkdownBody([]);
    issues = document?.parsed.issues ?? const [];
    body = document?.parsed.body ?? '';
    _baseHash = document?.hash ?? '';
    _savedEdits = _edits;
    _bodyEdited = false;
    conflict = null;
    error = missing ? error : null;
    _state = SaveState.saved;
    revision++;
    _notify();
  }

  /// Changes one front matter key; null or an empty value removes it.
  void setValue(String key, Object? value) {
    final empty =
        value == null ||
        value == '' ||
        (value is List<Object?> && value.isEmpty) ||
        (value is Map<String, Object?> && value.isEmpty);
    // These keys stay present even when empty.
    const keep = {'tags', 'name', 'languages'};
    final next = {...data};
    if (empty && !keep.contains(key)) {
      next.remove(key);
    } else {
      next[key] = value;
    }
    if (writeYaml(next) == writeYaml(data)) return;
    data = next;
    _touch();
  }

  /// The editor changed. The text is only converted when it is saved.
  void touchBody() {
    if (bodyReadOnly) return;
    _bodyEdited = true;
    // Typing must not redraw the whole page, only a change of status does.
    _touch(quiet: true);
  }

  void _touch({bool quiet = false}) {
    final before = _state;
    _edits++;
    if (_state != SaveState.saving) _state = SaveState.unsaved;
    _timer?.cancel();
    _timer = Timer(autosaveDelay, () => unawaited(flush()));
    if (!quiet || _state != before) _notify();
  }

  /// Saves now if needed. Returns false if changes remain unsaved.
  Future<bool> flush() async {
    _timer?.cancel();
    // Wait for a running save, then save whatever arrived during it.
    while (_saving != null) {
      await _saving;
    }
    if (!dirty) return true;
    if (conflict != null || missing) return false;
    final run = _save();
    _saving = run;
    try {
      return await run;
    } finally {
      _saving = null;
    }
  }

  Future<bool> _save() async {
    bool fail(String reason) {
      error = reason;
      _state = SaveState.error;
      _notify();
      return false;
    }

    final edits = _edits;
    var nextBody = body;
    final blocks = _bodyEdited ? bodySource?.call() : null;
    if (blocks != null) {
      final text = writeMarkdownChecked(blocks);
      if (text == null) {
        return fail(
          'Some formatting can\'t be written as Markdown, usually bold or '
          'italic punctuation stuck to a word. Add a space and it will save.',
        );
      }
      nextBody = text;
    }
    final snapshot = {...data};
    if ('${snapshot['name'] ?? ''}'.trim().isEmpty) {
      return fail('The name can\'t be empty.');
    }
    _state = SaveState.saving;
    _notify();
    final SaveResult result;
    try {
      result = await repo.save(ref, snapshot, nextBody, baseHash: _baseHash);
    } on RefusedFile catch (e) {
      return fail(e.reason);
    } on FileSystemException catch (e) {
      return fail('${e.message} ${e.path ?? ''}');
    }
    switch (result) {
      case Saved(:final hash):
        _baseHash = hash;
        body = nextBody;
        _savedEdits = edits;
        error = null;
        _state = dirty ? SaveState.unsaved : SaveState.saved;
        _notify();
        return !dirty;
      case SaveConflict(:final diskContent, :final diskHash):
        conflict = (content: diskContent, hash: diskHash);
        return fail('The file changed outside this screen.');
      case SaveMissing():
        return fail('The file was deleted outside the app.');
      case SaveRefused(:final reason):
        return fail(reason);
    }
  }

  /// Conflict answer: overwrite the disk version with what is on screen.
  Future<bool> keepMine() async {
    final disk = conflict;
    if (disk == null) return true;
    _baseHash = disk.hash;
    conflict = null;
    return flush();
  }

  /// What would be written now, for comparing with the disk version.
  String preview() {
    final type = repo.pack.type(ref.type);
    final blocks = _bodyEdited ? bodySource?.call() : null;
    final text = blocks == null ? body : writeMarkdown(blocks);
    return type == null ? text : serializeEntity(type, data, text);
  }

  void _onRepoChange() {
    // Our own save also fires this; it is handled when the save returns.
    if (_saving != null || conflict != null) return;
    final String? hash;
    try {
      hash = repo.read(ref)?.hash;
    } on RefusedFile {
      return;
    }
    if (hash == _baseHash) {
      _notify();
      return;
    }
    if (!dirty) {
      reload();
    } else {
      // Saving now surfaces the conflict instead of waiting for the timer.
      unawaited(flush());
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    unawaited(_changes.cancel());
    super.dispose();
  }
}
