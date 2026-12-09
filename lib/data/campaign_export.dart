/// Reads a campaign from disk and builds an export, then writes it.
///
/// The reading and building run on a background isolate; the result is plain
/// data. Writing goes to a brand new folder or file the user chose, so nothing
/// that already exists is overwritten.
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../domain/campaign/image_check.dart';
import '../domain/export/export_core.dart';
import '../domain/export/html_writer.dart';
import '../domain/export/pdf_writer.dart';
import '../domain/format/entity_ref.dart';
import '../domain/format/slug.dart';
import '../domain/pack/entity_file.dart';
import '../domain/pack/pack_model.dart';
import 'atomic_write.dart';
import 'campaign_files.dart';
import 'network_block.dart';

/// What the export is saved as.
enum ExportFormat {
  /// Markdown: a folder for a whole campaign, one file for one entry.
  markdown,

  /// One HTML page with the pictures inside it.
  html,

  /// One PDF.
  pdf,
}

/// What to export.
class ExportRequest {
  /// Creates a request.
  const ExportRequest({
    required this.audience,
    required this.format,
    this.only,
  });

  /// Who it is for.
  final ExportAudience audience;

  /// How it is saved.
  final ExportFormat format;

  /// One entry, or null for the whole campaign.
  final EntityRef? only;
}

/// A finished export, waiting to be saved.
class ExportPlan {
  /// Creates a plan.
  const ExportPlan({
    required this.files,
    required this.copies,
    required this.suggestedName,
    required this.count,
  });

  /// Files made in memory.
  final List<ExportFile> files;

  /// Pictures to copy from the campaign, by relative path. They are copied
  /// from disk one at a time so a big campaign never sits in memory.
  final List<String> copies;

  /// A file name (one file) or folder name (many) to offer.
  final String suggestedName;

  /// Entries included.
  final int count;

  /// True when the result is a folder.
  bool get isFolder => files.length > 1 || copies.isNotEmpty;
}

/// Reads and builds. Runs in whatever isolate calls it; the app calls
/// [planExport] to run it in the background.
Future<ExportPlan> buildExportPlan({
  required String root,
  required PackDefinition pack,
  required String title,
  required ExportRequest request,
  PdfFonts? fonts,
  bool compressPdf = true,
}) async {
  final files = CampaignFiles(root);
  final all = <ExportEntry>[];
  for (final path in files.listEntities().paths) {
    try {
      final content = files.readSync(path);
      if (content == null) continue;
      final parsed = parseEntity(pack: pack, path: path, content: content);
      final ref = parsed.ref;
      final data = parsed.data;
      if (ref == null || data == null) continue;
      final type = pack.type(ref.type);
      if (type == null) continue;
      all.add(
        ExportEntry(
          ref: ref,
          type: type,
          data: data,
          blocks: parsed.markdown.blocks,
          source: content,
        ),
      );
    } on RefusedFile {
      continue;
    }
  }
  final audience = request.audience;
  var entries = entriesFor(all, audience);
  if (request.only != null) {
    entries = [
      for (final e in entries)
        if (e.ref == request.only) e,
    ];
  }
  final canSee = canSeeIn(entries);
  final tag = audience == ExportAudience.dm ? 'dm' : 'players';
  final attribution = pack.attribution;

  Uint8List? readAsset(String path) {
    if (!path.startsWith('assets/')) return null;
    try {
      return files.readBytes(path, limit: maxImageBytes);
    } on Exception {
      return null;
    }
  }

  final names = {for (final e in all) e.ref: e.name};
  final single = request.only != null;

  switch (request.format) {
    case ExportFormat.markdown:
      if (single) {
        final text = entries.isEmpty
            ? ''
            : withAttribution(
                entryMarkdown(entries.single, audience, canSee),
                attribution,
              );
        return ExportPlan(
          files: entries.isEmpty
              ? const []
              : [ExportFile.text('${entries.single.ref.slug}.md', text)],
          copies: const [],
          suggestedName: '${request.only!.slug}.md',
          count: entries.length,
        );
      }
      final out = <ExportFile>[
        ExportFile.text(
          'README.md',
          readmeMarkdown(
            title: title,
            audience: audience,
            entries: entries,
            attribution: attribution,
          ),
        ),
      ];
      final copies = <String>{};
      if (audience == ExportAudience.dm) {
        final info = files.readSync('campaign.yaml');
        if (info != null) out.add(ExportFile.text('campaign.yaml', info));
        copies.addAll(_allAssets(files));
      }
      for (final e in entries) {
        out.add(ExportFile.text(e.path, entryMarkdown(e, audience, canSee)));
        if (audience == ExportAudience.players) {
          for (final path in assetPathsIn(
            exportData(e, audience, canSee),
            exportBlocks(e, audience, canSee),
          )) {
            if (readAsset(path) != null) copies.add(path);
          }
        }
      }
      return ExportPlan(
        files: out,
        copies: copies.toList()..sort(),
        suggestedName: '${slugify(title)}-$tag',
        count: entries.length,
      );
    case ExportFormat.html || ExportFormat.pdf:
      final sections = [
        for (final e in entries) sectionFor(e, audience, canSee),
      ];
      final anchors = {
        for (var i = 0; i < entries.length; i++)
          entries[i].ref: sections[i].anchor,
      };
      final docTitle = single && entries.isNotEmpty
          ? entries.single.name
          : title;
      final suffix = single ? tag : '$tag-pack';
      if (request.format == ExportFormat.html) {
        final html = renderHtml(
          title: docTitle,
          attribution: attribution,
          sections: sections,
          readAsset: readAsset,
          nameOf: (ref) =>
              canSee(ref) || audience == ExportAudience.dm ? names[ref] : null,
          linkable: {for (final e in entries) e.ref},
          anchors: anchors,
        );
        final name = exportFileName(docTitle, suffix, 'html');
        return ExportPlan(
          files: [ExportFile.text(name, html)],
          copies: const [],
          suggestedName: name,
          count: entries.length,
        );
      }
      final name = exportFileName(docTitle, suffix, 'pdf');
      final bytes = await buildPdf(
        title: docTitle,
        attribution: attribution,
        sections: sections,
        fonts: fonts!,
        readAsset: readAsset,
        nameOf: (ref) =>
            canSee(ref) || audience == ExportAudience.dm ? names[ref] : null,
        compress: compressPdf,
      );
      return ExportPlan(
        files: [ExportFile.bytes(name, bytes)],
        copies: const [],
        suggestedName: name,
        count: entries.length,
      );
  }
}

List<String> _allAssets(CampaignFiles files) {
  final top = Directory(p.join(files.root, 'assets'));
  if (!top.existsSync()) return const [];
  final out = <String>[];
  for (final entity in top.listSync(recursive: true, followLinks: false)) {
    if (entity is! File) continue;
    final name = p.basename(entity.path);
    if (name.startsWith('.')) continue;
    out.add(
      p.posix.joinAll(p.split(p.relative(entity.path, from: files.root))),
    );
  }
  return out;
}

/// Builds the export on a background isolate.
Future<ExportPlan> planExport({
  required String root,
  required PackDefinition pack,
  required String title,
  required ExportRequest request,
  PdfFonts? fonts,
}) => runBlockedIsolate(
  () => buildExportPlan(
    root: root,
    pack: pack,
    title: title,
    request: request,
    fonts: fonts,
  ),
);

/// Saves a plan into a new folder inside [parent]; returns that folder.
Future<Directory> writeExportFolder(
  ExportPlan plan,
  CampaignFiles source,
  Directory parent,
) async {
  await parent.create(recursive: true);
  final taken = {
    await for (final entry in parent.list(followLinks: false))
      p.basename(entry.path).toLowerCase(),
  };
  final name = uniqueSlug(slugify(plan.suggestedName), taken.contains);
  final target = Directory(p.join(parent.path, name));
  await target.create();
  for (final file in plan.files) {
    await atomicWriteBytes(
      File(p.joinAll([target.path, ...file.path.split('/')])),
      file.bytes,
    );
  }
  for (final path in plan.copies) {
    final to = File(p.joinAll([target.path, ...path.split('/')]));
    await to.parent.create(recursive: true);
    await File(source.resolve(path)).copy(to.path);
  }
  return target;
}
