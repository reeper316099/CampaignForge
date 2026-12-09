/// Everything one import holds, in memory, before anything is written.
library;

import 'dart:typed_data';

import '../campaign/image_check.dart';
import '../campaign/links.dart';
import '../campaign/provenance.dart';
import '../format/entity_ref.dart';
import '../format/forge_paste_parser.dart';
import '../format/front_matter.dart';
import '../format/issue.dart';
import '../format/markdown/model.dart';
import '../format/markdown/parser.dart';
import '../pack/entity_file.dart';
import '../pack/entity_validation.dart';
import '../pack/pack_model.dart';

/// Where the input came from.
enum ImportSource {
  /// Text pasted into the box.
  paste,

  /// A zip file.
  zip,

  /// A folder.
  folder,
}

/// One file as received.
class RawFile {
  /// Creates the record.
  const RawFile(this.path, this.text, {this.issues = const []});

  /// Path inside the campaign it asks for.
  final String path;

  /// Its text; null if it could not be read.
  final String? text;

  /// Problems found while receiving it.
  final List<Issue> issues;
}

/// Everything received, not yet checked against the campaign.
class RawImport {
  /// Creates the record.
  const RawImport({
    required this.source,
    required this.label,
    required this.files,
    this.images = const {},
    this.notes = '',
    this.issues = const [],
    this.input = '',
  });

  /// Reads a pasted reply.
  factory RawImport.paste(PackDefinition pack, String text) {
    final result = parseForgePaste(text, typeFolders: pack.folders);
    return RawImport(
      source: ImportSource.paste,
      label: 'Pasted reply',
      files: [
        for (final f in result.files)
          RawFile(f.path, f.content, issues: f.issues),
      ],
      notes: result.notes,
      issues: result.issues,
      // An oversized paste is refused, so it is not kept either.
      input: text.length > maxPasteBytes ? '' : text,
    );
  }

  /// Kind of input.
  final ImportSource source;

  /// File or folder name shown in history.
  final String label;

  /// Entity files.
  final List<RawFile> files;

  /// Pictures by path.
  final Map<String, Uint8List> images;

  /// Text the AI wrote outside the files.
  final String notes;

  /// Problems with the input as a whole.
  final List<Issue> issues;

  /// The original text, kept with the import's record.
  final String input;
}

/// How an item relates to what is already there.
enum ItemKind {
  /// Nothing has this id.
  fresh,

  /// Something does.
  update,

  /// It has errors and cannot be accepted.
  invalid,
}

/// What the campaign holds at a path the import wants.
class ExistingFile {
  /// Creates the record.
  const ExistingFile(this.path, this.content);

  /// The path as it is on disk, which may differ in case.
  final String path;

  /// Its text; null if it can't be read.
  final String? content;
}

/// One entity in the import.
class ImportItem {
  /// Creates the item.
  const ImportItem({
    required this.path,
    required this.kind,
    required this.issues,
    required this.original,
    this.ref,
    this.data = const {},
    this.body = '',
    this.markdown = const MarkdownBody([]),
    this.content = '',
    this.existing,
  });

  /// Path it asks for.
  final String path;

  /// New, update or invalid.
  final ItemKind kind;

  /// Errors, warnings and notes.
  final List<Issue> issues;

  /// The text exactly as received.
  final String original;

  /// Its ref, if the path made sense.
  final EntityRef? ref;

  /// Front matter, cleaned.
  final Map<String, Object?> data;

  /// Body text.
  final String body;

  /// Body as blocks.
  final MarkdownBody markdown;

  /// What would be written; empty when invalid.
  final String content;

  /// The current file's text, for updates.
  final String? existing;

  /// Name to show.
  String get name => switch (data['name']) {
    final String s when s.isNotEmpty => s,
    _ => ref?.slug ?? path,
  };

  /// True for an update whose new text equals what the campaign already has,
  /// so applying it would change nothing.
  bool get unchanged =>
      kind == ItemKind.update &&
      existing != null &&
      existing!.trimRight() == content.trimRight();

  /// Hash of the file being replaced, to notice later changes.
  String? get existingHash => switch (existing) {
    final text? => contentHash(text),
    null => null,
  };
}

/// The checked import, ready to be reviewed.
class ImportSession {
  /// Creates the session.
  const ImportSession({
    required this.raw,
    required this.items,
    required this.images,
    required this.issues,
  });

  /// What was received.
  final RawImport raw;

  /// Entities in the order received.
  final List<ImportItem> items;

  /// Pictures that passed the checks.
  final Map<String, Uint8List> images;

  /// Problems not tied to one item.
  final List<Issue> issues;

  /// Items of [kind].
  Iterable<ImportItem> of(ItemKind kind) => items.where((i) => i.kind == kind);
}

final RegExp _code = RegExp(r'(```|~~~)[\s\S]*?\1|`[^`\n]*`');
final RegExp _remoteImage = RegExp(
  r'!\[[^\]]*\]\(\s*<?\s*(?:[a-z][a-z0-9+.-]*:|//)',
  caseSensitive: false,
);

/// Names from [watchlist] that appear as whole words in [text].
List<String> watchlistHits(String text, List<String> watchlist) => [
  for (final name in watchlist)
    if (RegExp(
      '(?<![A-Za-z0-9])${RegExp.escape(name)}(?![A-Za-z0-9])',
      caseSensitive: false,
    ).hasMatch(text))
      name,
];

/// True if [before] has secret parts that [after] no longer has.
bool _dropsSecrets(
  TypeDefinition type,
  String before,
  Map<String, Object?> after,
  MarkdownBody afterBody,
) {
  final old = parseFrontMatter(before);
  bool dm(List<Block> blocks) => blocks.any(
    (b) => switch (b) {
      DmBlock() => true,
      Quote(:final children) => dm(children),
      ListBlock(:final items) => items.any((i) => dm(i.children)),
      _ => false,
    },
  );
  return type.fields.any(
        (f) => f.dmOnly && old.data?[f.key] != null && after[f.key] == null,
      ) ||
      (dm(parseMarkdown(old.body).blocks) && !dm(afterBody.blocks));
}

ImportItem _item(
  PackDefinition pack,
  RawFile file,
  ExistingFile? existing,
  List<String> watchlist,
) {
  final text = file.text;
  final issues = [...file.issues];
  if (text == null || hasErrors(issues)) {
    return ImportItem(
      path: file.path,
      kind: ItemKind.invalid,
      issues: issues,
      original: text ?? '',
    );
  }
  final parsed = parseEntity(pack: pack, path: file.path, content: text);
  issues.addAll(parsed.issues);
  final ref = parsed.ref;
  final data = parsed.data;
  final type = ref == null ? null : pack.type(ref.type);
  if (ref == null || data == null || type == null) {
    return ImportItem(
      path: file.path,
      kind: ItemKind.invalid,
      issues: issues,
      original: text,
    );
  }
  if (_remoteImage.hasMatch(text.replaceAll(_code, ''))) {
    issues.add(
      const Issue.error(
        'import.remote-image',
        'remote images are not accepted; use no image or an assets/ file',
      ),
    );
  }
  // Only the app records who wrote what.
  final cleaned = {
    for (final MapEntry(:key, :value) in data.entries)
      if (!isProvenanceKey(key)) key: value,
  };
  if (cleaned['visibility'] == null) {
    cleaned['visibility'] = 'dm';
    issues.add(const Issue.info('import.visibility', 'visibility set to "dm"'));
  } else if (cleaned['visibility'] == 'players') {
    issues.add(
      const Issue.warning(
        'import.players-visible',
        'this entry would be visible to players',
      ),
    );
  }
  for (final name in watchlistHits(text, watchlist)) {
    issues.add(
      Issue.warning(
        'import.watchlist',
        '"$name" may be Wizards-owned IP; rename it or confirm it is original',
      ),
    );
  }
  final old = existing?.content;
  if (existing != null && existing.path != file.path) {
    issues.add(
      Issue.error(
        'import.case',
        'a file named "${existing.path}" already exists and differs only in '
            'letter case',
      ),
    );
  } else if (existing != null && old == null) {
    issues.add(
      const Issue.error(
        'import.unreadable',
        'the existing file can\'t be read, so it won\'t be replaced',
      ),
    );
  }
  if (old != null) {
    final before = parseFrontMatter(old).data;
    if (before?['images'] != null && cleaned['images'] == null) {
      cleaned['images'] = before?['images'];
      issues.add(
        const Issue.info('import.images-kept', 'kept the existing images'),
      );
    }
    if (_dropsSecrets(type, old, cleaned, parsed.markdown)) {
      issues.add(
        const Issue.warning(
          'import.dm-removed',
          'this update removes DM-only content; check the differences',
        ),
      );
    }
  }
  final invalid = hasErrors(issues);
  return ImportItem(
    path: file.path,
    kind: invalid
        ? ItemKind.invalid
        : existing == null
        ? ItemKind.fresh
        : ItemKind.update,
    issues: issues,
    original: text,
    ref: ref,
    data: cleaned,
    body: parsed.body,
    markdown: parsed.markdown,
    content: invalid ? '' : serializeEntity(type, cleaned, parsed.body),
    existing: old,
  );
}

/// Pictures an entry points at.
Set<String> imagePathsOf(Map<String, Object?> data, MarkdownBody body) {
  final found = <String>{
    if (data['images'] case final List<Object?> images)
      for (final image in images.whereType<Map<String, Object?>>())
        if (image['file'] case final String file) file,
  };
  void walk(Block block) {
    switch (block) {
      case ImageBlock(:final path):
        found.add(path);
      case Quote(:final children) || DmBlock(:final children):
        children.forEach(walk);
      case ListBlock(:final items):
        for (final item in items) {
          item.children.forEach(walk);
        }
      case Paragraph() || Heading() || CodeBlock() || Divider():
        break;
    }
  }

  body.blocks.forEach(walk);
  return found;
}

/// Checks [raw] against the pack and the campaign. Pure: reads and writes no
/// files, so it can run on a background isolate.
///
/// [existing] holds what is at each wanted path, keyed by lower-case path.
ImportSession buildSession({
  required PackDefinition pack,
  required RawImport raw,
  Map<String, ExistingFile> existing = const {},
  Set<EntityRef> existingRefs = const {},
  Set<String> existingAssets = const {},
  List<String>? watchlist,
}) {
  final issues = [...raw.issues];
  final images = <String, Uint8List>{};
  for (final MapEntry(:key, :value) in raw.images.entries) {
    switch (checkImage(value)) {
      case GoodImage():
        images[key] = value;
      case BadImage(:final reason):
        issues.add(Issue.error('import.image', 'rejected "$key": $reason'));
    }
  }
  var items = [
    for (final file in raw.files)
      _item(
        pack,
        file,
        existing[file.path.toLowerCase()],
        watchlist ?? pack.watchlist,
      ),
  ];

  // Links and pictures can only be judged once every item is known.
  final known = {
    ...existingRefs,
    for (final item in items)
      if (item.kind != ItemKind.invalid) ?item.ref,
  };
  items = [
    for (final item in items)
      () {
        final ref = item.ref;
        final type = ref == null ? null : pack.type(ref.type);
        if (item.kind == ItemKind.invalid || type == null) return item;
        final missing = [
          for (final target in outgoingRefs(type, item.data, item.markdown))
            if (!known.contains(target)) '$target',
        ]..sort();
        final lost = [
          for (final path in imagePathsOf(item.data, item.markdown))
            if (!images.containsKey(path) && !existingAssets.contains(path))
              path,
        ]..sort();
        if (missing.isEmpty && lost.isEmpty) return item;
        return ImportItem(
          path: item.path,
          kind: item.kind,
          issues: [
            ...item.issues,
            for (final target in missing)
              Issue.warning(
                'import.missing-link',
                'links to "$target", which does not exist',
              ),
            for (final path in lost)
              Issue.warning('import.missing-image', 'no image at "$path"'),
          ],
          original: item.original,
          ref: item.ref,
          data: item.data,
          body: item.body,
          markdown: item.markdown,
          content: item.content,
          existing: item.existing,
        );
      }(),
  ];
  if (items.isEmpty && !hasErrors(issues)) {
    issues.add(const Issue.error('import.empty', 'no files were found'));
  }
  return ImportSession(raw: raw, items: items, images: images, issues: issues);
}
