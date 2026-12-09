/// Reads and writes whole entity files using a pack.
library;

import '../format/entity_ref.dart';
import '../format/front_matter.dart';
import '../format/issue.dart';
import '../format/markdown/model.dart';
import '../format/markdown/parser.dart';
import '../format/paths.dart';
import '../format/yaml_writer.dart';
import 'entity_validation.dart';
import 'pack_model.dart';
import 'validators/registry.dart';

/// Largest accepted body, in characters.
const int maxBodyLength = 500 * 1024;

/// An entity file after reading. [ref] and [data] are null if unreadable.
class ParsedEntity {
  /// Creates the result.
  const ParsedEntity({
    required this.path,
    required this.issues,
    this.ref,
    this.data,
    this.body = '',
    this.markdown = const MarkdownBody([]),
  });

  /// Path inside the campaign.
  final String path;

  /// Reference derived from the path.
  final EntityRef? ref;

  /// Front matter.
  final Map<String, Object?>? data;

  /// Body exactly as written.
  final String body;

  /// Body parsed into blocks.
  final MarkdownBody markdown;

  /// Everything found.
  final List<Issue> issues;
}

/// Parses and validates `entities/<folder>/<slug>.md`.
ParsedEntity parseEntity({
  required PackDefinition pack,
  required String path,
  required String content,
  Map<String, EntityValidator> validators = validatorRegistry,
}) {
  ParsedEntity reject(Issue issue) => ParsedEntity(path: path, issues: [issue]);

  final check = checkRelativePath(path);
  if (check is! SafePath ||
      check.segments.length != 3 ||
      check.segments[0] != 'entities' ||
      !check.segments[2].endsWith('.md')) {
    return reject(Issue.error('entity.path', 'not an entity path: "$path"'));
  }
  final type = pack.typeForFolder(check.segments[1]);
  if (type == null) {
    return reject(
      Issue.error(
        'entity.folder',
        '"${check.segments[1]}" is not a type folder in this system',
      ),
    );
  }
  final slug = check.segments[2].substring(0, check.segments[2].length - 3);
  final doc = parseFrontMatter(content);
  final data = doc.data;
  if (data == null) return ParsedEntity(path: path, issues: doc.issues);

  final issues = [
    ...doc.issues,
    ...validateEntityData(
      pack: pack,
      type: type,
      fileSlug: slug,
      data: data,
      keyLines: doc.keyLines,
    ),
  ];
  var markdown = const MarkdownBody([]);
  if (doc.body.length > maxBodyLength) {
    issues.add(
      Issue.error('body.size', 'the body is over 500 KB', line: doc.bodyLine),
    );
  } else {
    markdown = parseMarkdown(doc.body);
    for (final what in markdown.unsupported) {
      issues.add(
        Issue.warning(
          'body.unsupported',
          'unsupported Markdown ($what); it will open read-only',
          line: doc.bodyLine,
        ),
      );
    }
  }
  for (final name in type.validators) {
    issues.addAll(validators[name]?.call(data) ?? const []);
  }
  return ParsedEntity(
    path: path,
    ref: EntityRef(type.key, slug),
    data: data,
    body: doc.body,
    markdown: markdown,
    issues: issues,
  );
}

/// Puts keys in file order: common keys, then pack fields, then unknown keys in
/// the order they already had. Null values are left out.
Map<String, Object?> orderedData(
  TypeDefinition type,
  Map<String, Object?> data,
) {
  final known = [...commonKeys, for (final f in type.fields) f.key];
  final unknown = data.keys.where((k) => !known.contains(k));
  return {
    for (final key in [...known, ...unknown])
      if (data[key] != null) key: data[key],
  };
}

/// Builds the text of an entity file. Deterministic.
String serializeEntity(
  TypeDefinition type,
  Map<String, Object?> data,
  String body,
) {
  final trimmed = body.trimRight();
  return '---\n${writeYaml(orderedData(type, data))}---\n'
      '${trimmed.isEmpty ? '' : '$trimmed\n'}';
}

/// The text of the placeholder made for a link that points at nothing.
String stubContent(TypeDefinition type, String slug) {
  final name = [
    for (final w in slug.split('-')) '${w[0].toUpperCase()}${w.substring(1)}',
  ].join(' ');
  return serializeEntity(type, {
    'forge': 1,
    'type': type.key,
    'id': slug,
    'name': name,
    'summary': 'Stub created for missing link',
    'tags': ['stub'],
    'visibility': 'dm',
  }, '');
}
