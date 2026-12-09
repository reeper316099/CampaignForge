/// The few things only the operating system can do. An interface, so tests can
/// answer without opening real windows.
library;

import 'dart:io';

import 'package:file_selector/file_selector.dart';

/// Folder picking and revealing.
class PlatformServices {
  /// Creates the real implementation.
  const PlatformServices();

  /// Asks the user for a folder; null if they cancel.
  Future<String?> pickFolder({String? startIn, String? confirmLabel}) =>
      getDirectoryPath(
        initialDirectory: startIn,
        confirmButtonText: confirmLabel,
      );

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
