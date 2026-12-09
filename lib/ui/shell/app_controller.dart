/// The app's state above any single screen: packs, the campaign list and the
/// campaign that is open.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../data/campaign_actions.dart';
import '../../data/campaign_files.dart';
import '../../data/campaign_images.dart';
import '../../data/campaign_library.dart';
import '../../data/campaign_repo.dart';
import '../../data/network_block.dart';
import '../../data/pack_source.dart';
import '../../domain/pack/pack_model.dart';
import '../campaign/campaign_controller.dart';
import 'platform_services.dart';
import 'settings_controller.dart';

/// Progress while a campaign is being opened.
typedef Opening = ({String title, int done, int total});

/// Everything screens share.
class AppController extends ChangeNotifier {
  /// Creates the controller; call [start] once.
  AppController({
    required this.settings,
    required this.library,
    required this.loadPacks,
    required this.defaultFolder,
    this.platform = const PlatformServices(),
    DateTime Function()? now,
    this.watchFiles = true,
  }) : now = now ?? DateTime.now;

  /// App settings.
  final SettingsController settings;

  /// The dashboard list.
  final CampaignLibrary library;

  /// Finds installed packs.
  final Future<List<PackInfo>> Function() loadPacks;

  /// Where campaigns go unless the user chose elsewhere.
  final String defaultFolder;

  /// Operating system dialogs.
  final PlatformServices platform;

  /// Clock, replaceable in tests.
  final DateTime Function() now;

  /// Tests can turn off the file watcher.
  final bool watchFiles;

  /// All packs found.
  List<PackInfo> packs = const [];

  /// Dashboard cards; null while loading.
  List<CampaignCard>? cards;

  /// A message for the user, or null.
  String? problem;

  /// Set while a campaign is being opened.
  Opening? opening;
  CancelToken? _cancel;

  /// The open campaign; null means the dashboard is showing.
  CampaignController? campaign;

  int _running = 0;

  /// True while an action is still working.
  bool get busy =>
      _running > 0 ||
      opening != null ||
      settings.saving ||
      (campaign?.busy ?? false);

  /// Folder new campaigns are created in.
  String get campaignsFolder =>
      settings.settings.campaignsFolder ?? defaultFolder;

  /// Packs the user can make campaigns with.
  List<PackDefinition> get usablePacks => [
    for (final info in packs)
      if (info.pack case final pack?)
        if (info.builtIn || settings.settings.enabledPacks.contains(pack.id))
          pack,
  ];

  /// The usable pack with [id], or null.
  PackDefinition? pack(String id) =>
      usablePacks.where((p) => p.id == id).firstOrNull;

  /// The display name of pack [id].
  String packName(String id) =>
      packs.map((i) => i.pack).where((p) => p?.id == id).firstOrNull?.name ??
      id;

  /// Loads packs and the campaign list.
  Future<void> start() async {
    await _guard('Packs could not be loaded', () async {
      packs = await loadPacks();
    });
    await refreshDashboard();
  }

  /// Re-reads the campaign list.
  Future<void> refreshDashboard() async {
    await _guard('The campaign list could not be read', () async {
      cards = await library.cards();
      problem ??= library.warning;
    });
    cards ??= const [];
    notifyListeners();
  }

  /// Runs [action], turning failures into a visible message.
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

  /// Opens a campaign, loading its contents only now.
  Future<void> open(
    String path,
    String title, {
    bool keepMessage = false,
  }) async {
    if (opening != null) return;
    if (!await close()) return;
    final cancel = _cancel = CancelToken();
    opening = (title: title, done: 0, total: 0);
    if (!keepMessage) problem = null;
    notifyListeners();
    await _guard('"$title" could not be opened', () async {
      final result = await CampaignRepo.open(
        path,
        pack,
        cancel: cancel,
        onProgress: (value) {
          opening = (title: title, done: value.done, total: value.total);
          notifyListeners();
        },
      );
      switch (result) {
        case Opened(:final repo):
          await library.remember(repo, opened: true);
          final controller = CampaignController(
            repo,
            now: now,
            platform: platform,
            promptWarnChars: settings.settings.promptWarnChars,
            onPromptLimit: (n) => unawaited(settings.setPromptWarnChars(n)),
          );
          campaign = controller;
          if (watchFiles) await controller.startWatching();
        case OpenFailed(:final issues):
          problem =
              '"$title" could not be opened: '
              '${issues.map((i) => i.message).join('; ')}';
        case OpenCancelled():
          break;
      }
    });
    opening = null;
    notifyListeners();
  }

  /// Stops an open that is in progress.
  void cancelOpening() => _cancel?.cancel();

  /// Saves what the dashboard needs, without closing.
  Future<void> rememberOpenCampaign() async {
    final current = campaign;
    if (current == null) return;
    await _guard(
      'The campaign list could not be updated',
      () => library.remember(current.repo),
    );
  }

  /// Returns to the dashboard. False means an open entry could not be saved,
  /// so the campaign stays open.
  Future<bool> close() async {
    final current = campaign;
    if (current == null) return true;
    if (!await current.leaveEntry()) return false;
    await rememberOpenCampaign();
    campaign = null;
    notifyListeners();
    await current.repo.close();
    current.dispose();
    await refreshDashboard();
    return true;
  }

  /// Creates a campaign and opens it.
  Future<void> create({
    required PackDefinition pack,
    required String title,
    required String description,
    required String parent,
    String? cover,
  }) async {
    String? path;
    await _guard('The campaign could not be created', () async {
      final repo = await CampaignRepo.create(
        parent: Directory(parent),
        pack: pack,
        title: title,
        description: description,
      );
      path = repo.files.root;
      if (cover != null) await _addCover(repo, cover);
      await library.add(repo.files.root);
      await repo.close();
    });
    await refreshDashboard();
    if (path case final created?) {
      await open(created, title, keepMessage: true);
    }
  }

  /// A bad cover is reported but does not stop the campaign being created.
  Future<void> _addCover(CampaignRepo repo, String source) async {
    final read = await readSourceImage(source);
    final bytes = read.bytes;
    final result = bytes == null
        ? ImageRefused(read.problem ?? 'it could not be read')
        : await importImage(
            repo.files,
            bytes: bytes,
            folder: 'covers',
            name: 'cover',
          );
    switch (result) {
      case ImageAdded(:final path):
        await repo.saveInfo(repo.info.copyWith(cover: path));
      case ImageRefused(:final reason):
        problem = 'The cover was not added: $reason';
    }
  }

  /// Lists a folder the user picked, if it is a campaign, then opens it.
  Future<void> openExisting(String path) async {
    final folder = Directory(path);
    if (!File('${folder.path}/campaign.yaml').existsSync()) {
      problem =
          'That folder has no campaign.yaml, so it is not a Campaign Forge '
          'campaign.';
      notifyListeners();
      return;
    }
    await _guard('The folder could not be added', () => library.add(path));
    await refreshDashboard();
    await open(path, path);
  }

  /// Takes a campaign off the list; files stay.
  Future<void> remove(String path) async {
    await _guard('It could not be removed', () => library.remove(path));
    await refreshDashboard();
  }

  /// Points a missing campaign at its new folder.
  Future<void> locate(String oldPath, String newPath) async {
    await _guard('The folder could not be used', () async {
      await library.add(newPath);
      await library.remove(oldPath);
    });
    await refreshDashboard();
  }

  /// Copies a campaign.
  Future<void> duplicate(String path) async {
    await _guard('It could not be duplicated', () async {
      await library.add(await duplicateCampaign(path));
    });
    await refreshDashboard();
  }

  /// Permanently deletes a campaign. The UI must have confirmed.
  Future<void> deleteFiles(String path) async {
    await _guard('The files could not be deleted', () async {
      final left = await deleteCampaignFiles(path);
      await library.remove(path);
      if (left.isNotEmpty) {
        problem =
            'The campaign was deleted. These other files were left in the '
            'folder: ${left.join(', ')}';
      }
    });
    await refreshDashboard();
  }

  /// Shows a campaign folder in the file manager.
  Future<void> showFolder(String path) =>
      _guard('The folder could not be shown', () => platform.showFolder(path));
}
