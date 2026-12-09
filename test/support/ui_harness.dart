/// Runs the real app against temporary folders in widget tests.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:campaign_forge/data/app_settings.dart';
import 'package:campaign_forge/data/campaign_library.dart';
import 'package:campaign_forge/data/pack_source.dart';
import 'package:campaign_forge/ui/shell/app_controller.dart';
import 'package:campaign_forge/ui/shell/app_shell.dart';
import 'package:campaign_forge/ui/shell/platform_services.dart';
import 'package:campaign_forge/ui/shell/settings_controller.dart';
import 'package:campaign_forge/ui/shell/window_setup.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'packs.dart';

AppController? _underTest;

/// The clock every UI test uses.
final DateTime testNow = DateTime.utc(2026, 12, 1, 12);

/// Answers file dialogs without opening any.
class FakePlatform extends PlatformServices {
  /// The next folder "chosen"; null means the user cancels.
  String? folder;

  /// Picture files "chosen" next.
  List<String> images = [];

  /// Zip "chosen" next.
  String? zip;

  /// Files "saved" by the user, by name.
  final saved = <String, String>{};

  /// Text or Markdown file "chosen" next.
  String? textFile;

  @override
  Future<String?> pickZip() async => zip;

  @override
  Future<String?> pickTextFile() async => textFile;

  @override
  Future<bool> saveText(String suggestedName, String content) async {
    saved[suggestedName] = content;
    return true;
  }

  /// Files "saved" through [saveFile], by name.
  final savedFiles = <String, Uint8List>{};

  @override
  Future<bool> saveFile(
    String suggestedName,
    Uint8List bytes, {
    required String label,
    required List<String> extensions,
  }) async {
    savedFiles[suggestedName] = bytes;
    return true;
  }

  /// Picture on the "clipboard".
  Uint8List? clipboard;

  /// Links opened.
  final opened = <Uri>[];

  @override
  Future<List<String>> pickImages() async => images;

  @override
  Future<Uint8List?> clipboardImage() async => clipboard;

  @override
  Future<void> openLink(Uri link) async => opened.add(link);

  /// Folders asked to be shown.
  final shown = <String>[];

  @override
  Future<String?> pickFolder({String? startIn, String? confirmLabel}) async =>
      folder;

  @override
  Future<void> showFolder(String folder) async => shown.add(folder);
}

/// Copies a folder, for working on a fixture without changing it.
void copyFolder(String from, String to) {
  for (final entry in Directory(from).listSync(recursive: true)) {
    if (entry is! File) continue;
    final target = File(p.join(to, p.relative(entry.path, from: from)));
    target.parent.createSync(recursive: true);
    entry.copySync(target.path);
  }
}

/// An app with its own temporary folders.
class Harness {
  Harness._(this.root, this.app, this.platform);

  /// Temporary folder holding everything.
  final Directory root;

  /// The controller under test.
  final AppController app;

  /// Fake dialogs.
  final FakePlatform platform;

  /// Where [addSample] puts the sample campaign.
  String get samplePath => p.join(root.path, 'campaigns', 'saltmarrow');

  /// Builds a harness. Call inside the test.
  static Future<Harness> create(
    WidgetTester tester, {
    bool sample = false,
    ThemeChoice theme = ThemeChoice.dark,
  }) async {
    final root = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('forge_ui_'),
    ))!;
    addTearDown(() {
      if (root.existsSync()) root.deleteSync(recursive: true);
    });
    final platform = FakePlatform();
    final app = AppController(
      settings: SettingsController(
        SettingsStore(root),
        AppSettings(theme: theme),
      ),
      library: CampaignLibrary(root, now: () => testNow),
      loadPacks: () async => [
        for (final id in ['dnd5e-srd', 'generic'])
          PackInfo(folder: id, builtIn: true, pack: shippedPack(id)),
      ],
      defaultFolder: p.join(root.path, 'campaigns'),
      platform: platform,
      now: () => testNow,
      watchFiles: false,
    );
    final harness = Harness._(root, app, platform);
    _underTest = app;
    addTearDown(() => _underTest = null);
    if (sample) await harness.addSample(tester);
    return harness;
  }

  /// Copies the sample campaign in and lists it.
  Future<void> addSample(WidgetTester tester) async {
    copyFolder(
      p.join('test', 'fixtures', 'campaigns', 'saltmarrow'),
      samplePath,
    );
    list(samplePath);
  }

  /// Lists a D&D campaign titled "Five" holding one original creature, and
  /// returns the creature's file.
  File addCreatureCampaign() {
    final path = p.join(root.path, 'campaigns', 'five-e');
    final creature =
        File(p.join(path, 'entities', 'creatures', 'tide-hound.md'))
          ..parent.createSync(recursive: true)
          ..writeAsStringSync(
            '---\nforge: 1\ntype: "creature"\nid: "tide-hound"\n'
            'name: "Tide Hound"\nsize: "Medium"\nac: 12\n'
            'abilities: {str: 13, dex: 12, con: 11, int: 3, wis: 10, cha: 6}\n'
            'actions: [{name: "Bite", text: "It bites."}]\n'
            '---\nIt smells of rope.\n',
          );
    File(p.join(path, 'campaign.yaml')).writeAsStringSync(
      'forge: 1\nid: "0f0c1d2e-8a4b-4c7d-9e1f-2a3b4c5d6e7f"\n'
      'title: "Five"\npack: "dnd5e-srd"\npack_version: 1\n'
      'created: "2026-11-02T18:00:00.000Z"\n',
    );
    list(path);
    return creature;
  }

  /// Adds a folder to the campaign list by writing the file directly.
  ///
  /// Tests never call app methods from inside `runAsync`: work started there and
  /// work started by the app live on different event loops, and waiting across
  /// them hangs.
  void list(String path) {
    final file = app.library.file;
    final records = file.existsSync()
        ? jsonDecode(file.readAsStringSync()) as List<Object?>
        : <Object?>[];
    file.writeAsStringSync(
      jsonEncode([
        ...records,
        {'path': path},
      ]),
    );
  }

  /// Shows the app at the minimum window size.
  Future<void> pump(WidgetTester tester) async {
    tester.view
      ..physicalSize = minimumWindowSize
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(CampaignForgeApp(app: app));
    unawaited(app.start());
    await settle(tester, until: () => app.cards != null);
  }

  /// Opens the sample campaign.
  Future<void> openSample(WidgetTester tester) async {
    await tester.tap(find.text('The Salt Ledger'));
    await settle(tester, until: () => app.campaign != null);
  }
}

/// Lets real file work finish and the screen catch up. Widget tests fake time,
/// so file operations only progress inside `runAsync`.
///
/// Waits until the app has been idle, and [until] true, several turns in a row.
Future<void> settle(WidgetTester tester, {bool Function()? until}) async {
  var calm = 0;
  for (var i = 0; i < 2000 && calm < 15; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 50));
    final done = !(_underTest?.busy ?? false) && (until == null || until());
    calm = done ? calm + 1 : 0;
  }
  expect(calm, 15, reason: 'the app never reached the expected state');
  await tester.pump(const Duration(milliseconds: 500));
}
