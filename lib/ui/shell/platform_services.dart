/// The few things only the operating system can do. An interface, so tests can
/// answer without opening real windows.
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:pasteboard/pasteboard.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/atomic_write.dart';

/// Pickers, the clipboard and opening things outside the app.
class PlatformServices {
  /// Creates the real implementation.
  const PlatformServices();

  /// Asks the user for a folder; null if they cancel.
  Future<String?> pickFolder({String? startIn, String? confirmLabel}) =>
      getDirectoryPath(
        initialDirectory: startIn,
        confirmButtonText: confirmLabel,
      );

  /// Asks the user for picture files; empty if they cancel.
  Future<List<String>> pickImages() async => [
    for (final file in await openFiles(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'Images',
          extensions: ['png', 'jpg', 'jpeg', 'gif', 'webp'],
          uniformTypeIdentifiers: ['public.image'],
        ),
      ],
    ))
      file.path,
  ];

  /// Asks the user for a zip file; null if they cancel.
  Future<String?> pickZip() async => (await openFile(
    acceptedTypeGroups: const [
      XTypeGroup(label: 'Zip files', extensions: ['zip']),
    ],
  ))?.path;

  /// Asks for a text or Markdown file; null if they cancel.
  Future<String?> pickTextFile() async => (await openFile(
    acceptedTypeGroups: const [
      XTypeGroup(
        label: 'Markdown or text',
        extensions: ['md', 'markdown', 'txt'],
        uniformTypeIdentifiers: [
          'net.daringfireball.markdown',
          'public.plain-text',
        ],
      ),
    ],
  ))?.path;

  /// Asks where to save a text file, then saves it; false if cancelled.
  Future<bool> saveText(String suggestedName, String content) async {
    final location = await getSaveLocation(
      suggestedName: suggestedName,
      acceptedTypeGroups: const [
        XTypeGroup(label: 'Markdown', extensions: ['md']),
      ],
    );
    if (location == null) return false;
    await atomicWriteString(File(location.path), content);
    return true;
  }

  /// Asks where to save a file of any kind, then saves it; false if cancelled.
  Future<bool> saveFile(
    String suggestedName,
    Uint8List bytes, {
    required String label,
    required List<String> extensions,
  }) async {
    final location = await getSaveLocation(
      suggestedName: suggestedName,
      acceptedTypeGroups: [XTypeGroup(label: label, extensions: extensions)],
    );
    if (location == null) return false;
    await atomicWriteBytes(File(location.path), bytes);
    return true;
  }

  /// The picture on the clipboard, if there is one.
  Future<Uint8List?> clipboardImage() => Pasteboard.image;

  /// Opens a web or mail link in the system's own program. Callers must have
  /// shown the user the address first.
  Future<void> openLink(Uri link) async {
    await launchUrl(link, mode: LaunchMode.externalApplication);
  }

  /// Opens [folder] in the system file manager.
  Future<void> showFolder(String folder) async {
    // The path is a separate argument, so no shell ever interprets it.
    final program = Platform.isMacOS
        ? 'open'
        : Platform.isWindows
        ? 'explorer.exe'
        : 'xdg-open';
    await Process.run(program, [folder]);
  }
}
