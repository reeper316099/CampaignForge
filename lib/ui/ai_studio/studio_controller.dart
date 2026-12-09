/// State of the AI Studio: the prompt form, the import under review, history.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../data/campaign_files.dart';
import '../../data/campaign_repo.dart';
import '../../data/import_intake.dart';
import '../../data/network_block.dart';
import '../../domain/format/entity_ref.dart';
import '../../domain/importing/fix_request.dart';
import '../../domain/importing/import_session.dart';
import '../../domain/importing/plan.dart';
import '../../domain/pack/pack_model.dart';
import '../../domain/prompting/context_pack.dart';
import '../../domain/prompting/prompt_builder.dart';
import '../shell/platform_services.dart';

/// Where the Import tab is.
sealed class ImportStage {
  const ImportStage();
}

/// Waiting for something to import.
final class ImportIdle extends ImportStage {
  /// Creates it.
  const ImportIdle();
}

/// Reading or checking.
final class ImportReading extends ImportStage {
  /// Creates it.
  const ImportReading(this.label, {this.done = 0, this.total = 0});

  /// What is being read.
  final String label;

  /// Files read so far.
  final int done;

  /// Files in all, if known.
  final int total;
}

/// Checked and waiting for the user's decisions.
final class ImportReview extends ImportStage {
  /// Creates it.
  const ImportReview(this.session);

  /// The checked import.
  final ImportSession session;
}

/// Applied.
final class ImportDone extends ImportStage {
  /// Creates it.
  const ImportDone(this.record, this.notes);

  /// What was written.
  final ImportRecord record;

  /// Things worth telling the user.
  final List<String> notes;
}

/// Reads a pasted reply off the UI thread.
RawImport Function() _pasteTask(PackDefinition pack, String text) =>
    () => RawImport.paste(pack, text);

/// The AI Studio's state.
class StudioController extends ChangeNotifier {
  /// Works on one open campaign.
  StudioController(
    this.repo, {
    required this.platform,
    required this.warnLimit,
    this.onLimitChanged,
  }) {
    presetKey = repo.pack.presets.firstOrNull?.key;
  }

  /// The campaign.
  final CampaignRepo repo;

  /// Dialogs, clipboard and links.
  final PlatformServices platform;

  /// Prompt size that triggers a warning.
  int warnLimit;

  /// Called when the user changes [warnLimit], to remember it.
  final void Function(int)? onLimitChanged;

  int _busy = 0;
  bool _disposed = false;

  /// True while something is still being read, checked or written.
  bool get busy => _busy > 0 || _rebuilding;

  /// A message for the user.
  String? message;

  // Prompt tab

  /// Create or revise.
  PromptMode mode = PromptMode.create;

  /// Chosen preset key.
  String? presetKey;

  /// What the user wants.
  String request = '';

  /// How much of the campaign to include.
  ContextLevel level = ContextLevel.indexOnly;

  /// Entries to revise.
  Set<EntityRef> revising = {};

  /// Entries to include in full.
  Set<EntityRef> full = {};

  /// Types kept by the custom level.
  Set<String> types = {};

  /// Tags kept by the custom level.
  Set<String> tags = {};

  /// Leave out DM-only fields and DM blocks.
  bool excludeDm = false;

  /// The finished prompt.
  String prompt = '';

  bool _rebuilding = false;
  final Map<EntityRef, (String, ContextEntry)> _cache = {};

  /// The chosen preset, if any.
  PresetDefinition? get preset =>
      repo.pack.presets.where((p) => p.key == presetKey).firstOrNull;

  /// True if the prompt is longer than the warning limit.
  bool get tooLong => prompt.length > warnLimit;

  /// Sets the warning limit and remembers it.
  void setWarnLimit(int chars) {
    warnLimit = chars;
    onLimitChanged?.call(chars);
    notifyListeners();
  }

  /// Reads an entry, reusing the last read if the file is unchanged.
  ContextEntry? _entry(EntityRef ref, String hash) {
    final cached = _cache[ref];
    if (cached != null && cached.$1 == hash) return cached.$2;
    try {
      final parsed = repo.read(ref)?.parsed;
      final data = parsed?.data;
      if (data == null) return null;
      final entry = (ref: ref, data: data, body: parsed?.body ?? '');
      _cache[ref] = (hash, entry);
      return entry;
    } on RefusedFile {
      return null;
    }
  }

  /// Rebuilds [prompt] from the form. Call after any change to it.
  Future<void> rebuild() async {
    _rebuilding = true;
    try {
      final entries = [
        for (final e in repo.index.entries) ?_entry(e.ref, e.contentHash),
      ];
      final fullRefs = mode == PromptMode.revise
          ? {...full, ...revising}
          : full;
      final context = buildContextPack(
        repo.pack,
        entries,
        ContextOptions(
          level: level,
          selected: fullRefs,
          types: types,
          tags: tags,
          excludeDm: excludeDm,
        ),
      );
      prompt = buildPrompt(
        pack: repo.pack,
        info: repo.info,
        mode: mode,
        request: request,
        preset: preset,
        context: context,
        revising: [
          if (mode == PromptMode.revise)
            for (final e in entries)
              if (revising.contains(e.ref)) e,
        ],
        excludeDm: excludeDm,
      );
    } finally {
      _rebuilding = false;
    }
    if (!_disposed) notifyListeners();
  }

  /// Changes the form with [change], then rebuilds the prompt.
  void edit(void Function() change) {
    change();
    unawaited(rebuild());
  }

  /// Puts the prompt on the clipboard.
  Future<void> copyPrompt() async {
    await Clipboard.setData(ClipboardData(text: prompt));
    message = 'Prompt copied. Paste it into your AI.';
    notifyListeners();
  }

  /// Saves the prompt as a Markdown file.
  Future<void> savePrompt() async {
    _busy++;
    try {
      final saved = await platform.saveText('campaign-forge-prompt.md', prompt);
      if (saved) message = 'Prompt saved.';
    } on Exception catch (e) {
      message = 'The prompt could not be saved: $e';
    } finally {
      _busy--;
      notifyListeners();
    }
  }

  // Import tab

  /// Where the import is.
  ImportStage stage = const ImportIdle();

  /// The user's choice for each item, by position. Missing means skip.
  Map<int, Decision> decisions = {};

  /// Whether to create stubs for links that point at nothing.
  bool createStubs = false;

  CancelToken? _cancel;

  /// The session under review, if any.
  ImportSession? get session => switch (stage) {
    ImportReview(:final session) => session,
    _ => null,
  };

  /// Links from accepted items that would point at nothing.
  List<EntityRef> get missingLinks {
    final s = session;
    return s == null
        ? const []
        : missingLinksFor(repo.pack, s, decisions, {
            for (final e in repo.index.entries) e.ref,
          });
  }

  /// The message to send back to the AI for what failed.
  String get fixRequest {
    final s = session;
    return s == null ? '' : buildFixRequest(s);
  }

  /// How many items will be written.
  int get chosenCount =>
      decisions.entries.where((e) => e.value != Decision.skip).where((e) {
        final items = session?.items;
        return items != null &&
            e.key < items.length &&
            choicesFor(items[e.key].kind).contains(e.value);
      }).length;

  Future<void> _review(Future<RawImport?> Function() read, String label) async {
    if (stage is ImportReading) return;
    message = null;
    stage = ImportReading(label);
    _busy++;
    notifyListeners();
    try {
      final raw = await read();
      if (raw == null) {
        stage = const ImportIdle();
        return;
      }
      final checked = await prepareImport(repo, raw);
      decisions = {};
      createStubs = false;
      stage = ImportReview(checked);
    } on Exception catch (e) {
      stage = const ImportIdle();
      message = 'The import could not be read: $e';
    } finally {
      _cancel = null;
      _busy--;
      if (!_disposed) notifyListeners();
    }
  }

  /// Checks a pasted reply.
  Future<void> checkPaste(String text) => _review(
    () => runBlockedIsolate(_pasteTask(repo.pack, text)),
    'Pasted reply',
  );

  /// Checks a zip file.
  Future<void> checkZip(String path) {
    final cancel = _cancel = CancelToken();
    return _review(
      () => readZipInBackground(
        path,
        cancel: cancel,
        onProgress: (p) {
          stage = ImportReading(path, done: p.done, total: p.total);
          notifyListeners();
        },
      ),
      path,
    );
  }

  /// Checks a folder.
  Future<void> checkFolder(String path) {
    final cancel = _cancel = CancelToken();
    return _review(() => readFolderInBackground(path, cancel: cancel), path);
  }

  /// Checks whatever was dropped: a zip, a folder or a text file.
  Future<void> checkDropped(String path) async {
    final type = FileSystemEntity.typeSync(path, followLinks: false);
    if (type == FileSystemEntityType.directory) {
      await checkFolder(path);
    } else if (type != FileSystemEntityType.file) {
      message = 'Only zip files, folders and text files can be imported.';
      notifyListeners();
    } else if (path.toLowerCase().endsWith('.zip')) {
      await checkZip(path);
    } else if (File(path).lengthSync() > maxPasteBytesForFiles) {
      message = 'That file is larger than 2 MB.';
      notifyListeners();
    } else {
      try {
        await checkPaste(
          wrapBareEntity(repo.pack, await File(path).readAsString()),
        );
      } on FileSystemException catch (e) {
        message = 'That file could not be read: ${e.message}';
        notifyListeners();
      }
    }
  }

  /// Stops a zip or folder that is still being read.
  void cancelReading() => _cancel?.cancel();

  /// Sets the choice for one item.
  void decide(int index, Decision choice) {
    decisions = {...decisions, index: choice};
    notifyListeners();
  }

  /// Accepts every valid new item; updates are never touched.
  void acceptAllNew() {
    final s = session;
    if (s == null) return;
    decisions = {
      ...decisions,
      for (final (i, item) in s.items.indexed)
        if (item.kind == ItemKind.fresh) i: Decision.accept,
    };
    notifyListeners();
  }

  /// How many updates really change something.
  int get changedUpdateCount =>
      session?.items
          .where((i) => i.kind == ItemKind.update && !i.unchanged)
          .length ??
      0;

  /// Chooses "Replace existing" for every update that changes something.
  /// Identical files stay skipped, and so does everything else.
  void replaceAllChanged() {
    final s = session;
    if (s == null) return;
    decisions = {
      ...decisions,
      for (final (i, item) in s.items.indexed)
        if (item.kind == ItemKind.update && !item.unchanged)
          i: Decision.replace,
    };
    notifyListeners();
  }

  /// Puts every item back to Skip.
  void skipAll() {
    decisions = {};
    notifyListeners();
  }

  /// Turns stub creation on or off.
  void setCreateStubs({required bool value}) {
    createStubs = value;
    notifyListeners();
  }

  /// Throws the import away.
  void discard() {
    stage = const ImportIdle();
    decisions = {};
    notifyListeners();
  }

  /// Writes the chosen items.
  Future<void> apply() async {
    final s = session;
    if (s == null || chosenCount == 0) return;
    _busy++;
    notifyListeners();
    try {
      final result = await repo.applyImport(
        s,
        decisions,
        createStubs: createStubs,
      );
      final record = result.record;
      if (record == null) {
        message = 'Nothing was written. ${result.notes.join(' ')}'.trimRight();
      } else {
        stage = ImportDone(record, result.notes);
      }
    } on Exception catch (e) {
      message = 'The import failed and nothing was changed: $e';
    } finally {
      _busy--;
      if (!_disposed) notifyListeners();
    }
  }

  /// Puts the fix request on the clipboard.
  Future<void> copyFixRequest() async {
    await Clipboard.setData(ClipboardData(text: fixRequest));
    message = 'Fix request copied. Paste it into your AI.';
    notifyListeners();
  }

  /// Back to the start of the Import tab.
  void startOver() => discard();

  // History tab

  /// Past imports, newest first.
  List<ImportRecord> get history => repo.importHistory();

  /// Takes an import back; edited files stay.
  Future<void> undo(String id) async {
    _busy++;
    notifyListeners();
    try {
      final result = await repo.undoImport(id);
      message = [
        'Undone: ${result.removed.length} entr${result.removed.length == 1 ? 'y' : 'ies'} removed or restored.',
        ...result.kept,
      ].join(' ');
      if (stage case ImportDone(:final record) when record.id == id) {
        stage = const ImportIdle();
      }
    } on Exception catch (e) {
      message = 'The import could not be undone: $e';
    } finally {
      _busy--;
      if (!_disposed) notifyListeners();
    }
  }

  /// Hides the current message.
  void dismissMessage() {
    message = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _cancel?.cancel();
    super.dispose();
  }
}

/// Largest text file accepted when dropped, the same as a paste.
const int maxPasteBytesForFiles = 2 * 1024 * 1024;

/// A single entry file saved on its own (front matter and body, no
/// `=====FORGE FILE` lines) is wrapped so it imports like a pasted reply.
/// Anything else is returned unchanged and checked as it is.
String wrapBareEntity(PackDefinition pack, String text) {
  if (text.contains('=====FORGE FILE:')) return text;
  final body = text.startsWith('\uFEFF') ? text.substring(1) : text;
  final lines = body.replaceAll('\r\n', '\n').split('\n');
  if (lines.isEmpty || lines.first.trim() != '---') return text;
  String? type;
  String? id;
  for (final line in lines.skip(1)) {
    if (line.trim() == '---') break;
    final m = RegExp(r'^(type|id):\s*"?([^"\s]+)"?\s*$').firstMatch(line);
    if (m == null) continue;
    if (m[1] == 'type') type = m[2];
    if (m[1] == 'id') id = m[2];
  }
  final def = type == null ? null : pack.type(type);
  if (def == null || id == null) return text;
  return '=====FORGE FILE: entities/${def.plural}/$id.md=====\n'
      '${body.trimRight()}\n=====END FORGE FILE=====\n';
}
