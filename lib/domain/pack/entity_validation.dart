/// Checks front matter against the common keys and a pack type.
library;

import '../format/entity_ref.dart';
import '../format/issue.dart';
import '../format/paths.dart';
import '../format/slug.dart';
import 'field_kinds.dart';
import 'pack_model.dart';

/// Keys every entity has, in the order they are written.
const List<String> commonKeys = [
  'forge', 'type', 'id', 'name', 'summary', 'tags', 'visibility', 'links', //
  'images', 'image_prompt',
];

/// Keys only the app may set; an AI's values are ignored.
const Set<String> provenanceKeys = {
  'provenance', 'origin', 'importid', 'import_id', 'acceptedat', //
  'accepted_at', 'contenthash', 'content_hash', 'reviewedat', 'reviewed_at',
  'editedat', 'edited_at', 'reviewed',
};

final RegExp _tag = RegExp(r'^[a-z0-9][a-z0-9-]*$');

/// True if [key] looks like provenance information.
bool isProvenanceKey(String key) => provenanceKeys.contains(key.toLowerCase());

/// Collects issues for one file.
class _Checker {
  _Checker(this.pack, this.keyLines);

  final PackDefinition pack;
  final Map<String, int> keyLines;
  final List<Issue> issues = [];

  /// Records an error at the line of [path]'s top-level key.
  void error(String code, String path, String message) =>
      issues.add(Issue.error(code, '$path: $message', line: _line(path)));

  /// Records a warning.
  void warn(String code, String path, String message) =>
      issues.add(Issue.warning(code, '$path: $message', line: _line(path)));

  /// Records a note.
  void info(String code, String path, String message) =>
      issues.add(Issue.info(code, '$path: $message', line: _line(path)));

  int? _line(String path) => keyLines[path.split(RegExp(r'[.\[]')).first];

  /// Validates one value against its kind.
  void value(FieldKind kind, Object? value, String path, {num? min, num? max}) {
    void wrong(String expected) =>
        error('field.type', path, 'expected $expected');
    void range(num n) {
      if (min != null && n < min) {
        error('field.range', path, '$n is below the minimum $min');
      }
      if (max != null && n > max) {
        error('field.range', path, '$n is above the maximum $max');
      }
    }

    switch (kind) {
      case StringKind():
        if (value is! String) {
          wrong('text in quotes');
        } else if (value.contains('\n')) {
          error('field.multiline', path, 'must be a single line');
        }
      case TextKind():
        if (value is! String) wrong('text in quotes');
      case IntKind():
        value is int ? range(value) : wrong('a whole number');
      case NumberKind():
        value is num ? range(value) : wrong('a number');
      case BoolKind():
        if (value is! bool) wrong('true or false');
      case EnumKind(:final values):
        if (value is! String || !values.contains(value)) {
          error(
            'field.enum',
            path,
            'must be one of ${values.map((v) => '"$v"').join(', ')}',
          );
        }
      case DiceKind():
        if (value is! String || !dicePattern.hasMatch(value)) {
          error('field.dice', path, 'expected dice such as "2d6+3"');
        }
      case RefKind(:final type):
        reference(value, path, type);
      case ListKind(:final element):
        if (value is! List<Object?>) return wrong('a list');
        for (var i = 0; i < value.length; i++) {
          this.value(element, value[i], '$path[$i]', min: min, max: max);
        }
      case ObjectKind(:final fields):
        if (value is! Map<String, Object?>) return wrong('a group of keys');
        for (final field in fields) {
          this.field(field, value[field.key], '$path.${field.key}');
        }
        for (final key in value.keys) {
          if (!fields.any((f) => f.key == key)) {
            info('field.unknown', '$path.$key', 'not a known key');
          }
        }
      case MapKind(value: final entry):
        if (value is! Map<String, Object?>) return wrong('a group of keys');
        for (final e in value.entries) {
          this.value(entry, e.value, '$path.${e.key}', min: min, max: max);
        }
    }
  }

  /// Validates a field that may be absent.
  void field(FieldDefinition field, Object? raw, String path) {
    if (raw == null) {
      if (field.required) {
        error('field.required', path, 'is required');
      }
      return;
    }
    value(field.kind, raw, path, min: field.min, max: field.max);
  }

  /// Validates a `type/slug` value.
  void reference(Object? raw, String path, String? requiredType) {
    final ref = raw is String ? EntityRef.tryParse(raw) : null;
    if (ref == null) {
      error('ref.syntax', path, 'expected a reference like "npc/some-id"');
    } else if (pack.type(ref.type) == null) {
      error('ref.type', path, '"${ref.type}" is not a type in this system');
    } else if (requiredType != null && ref.type != requiredType) {
      error('ref.type', path, 'must point to a $requiredType');
    }
  }

  /// Validates the keys shared by every entity.
  void common(Map<String, Object?> data, TypeDefinition type, String fileSlug) {
    if (data['forge'] != 1) {
      error('common.forge', 'forge', 'must be 1');
    }
    if (data['type'] != type.key) {
      error(
        'common.type',
        'type',
        'must be "${type.key}" for files in entities/${type.plural}/',
      );
    }
    final id = data['id'];
    if (id is! String || !isValidSlug(id)) {
      error('common.id', 'id', 'must be lowercase words joined by hyphens');
    } else if (id != fileSlug) {
      error('common.id-file', 'id', 'must match the file name "$fileSlug"');
    }
    final name = data['name'];
    if (name is! String || name.trim().isEmpty || name.length > 120) {
      error('common.name', 'name', 'is required, up to 120 characters');
    }
    final summary = data['summary'];
    if (summary == null) {
      warn('common.summary-missing', 'summary', 'add a one-line summary');
    } else if (summary is! String ||
        summary.contains('\n') ||
        summary.length > 200) {
      error(
        'common.summary',
        'summary',
        'must be one line, up to 200 characters',
      );
    }
    final tags = data['tags'];
    if (tags != null) {
      if (tags is! List<Object?> || tags.length > 12) {
        error('common.tags', 'tags', 'must be a list of at most 12');
      } else if (!tags.every((t) => t is String && _tag.hasMatch(t))) {
        error('common.tags', 'tags', 'use lowercase letters, digits, hyphens');
      }
    }
    final visibility = data['visibility'];
    if (visibility != null && visibility != 'dm' && visibility != 'players') {
      error('common.visibility', 'visibility', 'must be "dm" or "players"');
    }
    links(data['links']);
    images(data['images']);
    if (data['image_prompt'] case final prompt? when prompt is! String) {
      error('common.image-prompt', 'image_prompt', 'must be text');
    }
  }

  /// Validates the `links` list.
  void links(Object? raw) {
    if (raw == null) return;
    if (raw is! List<Object?>) {
      return error('common.links', 'links', 'must be a list');
    }
    for (var i = 0; i < raw.length; i++) {
      final path = 'links[$i]';
      final item = raw[i];
      if (item is Map<String, Object?>) {
        reference(item['ref'], '$path.ref', null);
        if (item['rel'] case final rel? when rel is! String) {
          error('common.links', '$path.rel', 'must be text');
        }
      } else {
        reference(item, path, null);
      }
    }
  }

  /// Validates the `images` list.
  void images(Object? raw) {
    if (raw == null) return;
    if (raw is! List<Object?>) {
      return error('common.images', 'images', 'must be a list');
    }
    for (var i = 0; i < raw.length; i++) {
      final path = 'images[$i]';
      final item = raw[i];
      if (item is! Map<String, Object?>) {
        error('common.images', path, 'must have a "file" key');
        continue;
      }
      assetPath(item['file'], '$path.file');
      for (final key in ['caption', 'alt']) {
        if (item[key] case final v? when v is! String) {
          error('common.images', '$path.$key', 'must be text');
        }
      }
      const roles = ['portrait', 'token', 'handout', 'map'];
      if (item['role'] case final role? when !roles.contains(role)) {
        error('common.images', '$path.role', 'must be one of $roles');
      }
    }
  }

  /// Requires a safe local path under `assets/`.
  void assetPath(Object? raw, String path) {
    if (raw is! String ||
        !raw.startsWith('assets/') ||
        checkRelativePath(raw) is! SafePath) {
      error('common.asset-path', path, 'must be a file under assets/');
    }
  }
}

/// Returns every problem with [data] as a [type] entity stored as
/// `<fileSlug>.md`. Unknown keys are kept and only noted.
List<Issue> validateEntityData({
  required PackDefinition pack,
  required TypeDefinition type,
  required String fileSlug,
  required Map<String, Object?> data,
  Map<String, int> keyLines = const {},
}) {
  final checker = _Checker(pack, keyLines)..common(data, type, fileSlug);
  for (final field in type.fields) {
    checker.field(field, data[field.key], field.key);
  }
  for (final key in data.keys) {
    if (commonKeys.contains(key) || type.fields.any((f) => f.key == key)) {
      continue;
    }
    if (isProvenanceKey(key)) {
      checker.info('common.provenance', key, 'ignored: only the app sets this');
    } else {
      checker.info('common.unknown', key, 'not a known key; it is kept');
    }
  }
  return checker.issues;
}
