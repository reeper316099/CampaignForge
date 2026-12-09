/// Turns a folder's files into a [PackDefinition], validating everything.
library;

import '../format/issue.dart';
import '../format/paths.dart';
import '../format/slug.dart';
import '../format/yaml_subset.dart';
import 'entity_file.dart';
import 'entity_validation.dart';
import 'field_kinds.dart';
import 'pack_model.dart';
import 'validators/registry.dart';

/// The outcome of loading a pack.
sealed class PackLoadResult {
  const PackLoadResult();
}

/// The pack is usable.
final class PackLoaded extends PackLoadResult {
  /// Holds the pack and any warnings.
  const PackLoaded(this.pack, this.warnings);

  /// The pack.
  final PackDefinition pack;

  /// Non-fatal problems.
  final List<Issue> warnings;
}

/// The pack is broken.
final class PackRejected extends PackLoadResult {
  /// Holds the reasons.
  const PackRejected(this.errors);

  /// Everything wrong.
  final List<Issue> errors;
}

/// Reads typed values out of pack YAML, recording problems.
class _Loader {
  _Loader(this.files, this.validators);

  final Map<String, String> files;
  final Map<String, EntityValidator> validators;
  final List<Issue> errors = [];
  final List<Issue> warnings = [];

  /// Records a fatal problem.
  void fail(String where, String message) =>
      errors.add(Issue.error('pack.invalid', '$where: $message'));

  /// Records a non-fatal problem.
  void warn(String code, String where, String message) =>
      warnings.add(Issue.warning(code, '$where: $message'));

  /// Parses one YAML file of the pack.
  Map<String, Object?>? yaml(String name) {
    final text = files[name];
    if (text == null) {
      fail(name, 'file is missing');
      return null;
    }
    switch (parseYamlSubset(text.replaceAll('\r\n', '\n'))) {
      case YamlOk(:final data):
        return data;
      case YamlRejected(:final issue):
        fail(name, '${issue.message} (line ${issue.line ?? '?'})');
        return null;
    }
  }

  /// A required non-empty string.
  String string(Map<String, Object?> map, String key, String where) {
    final value = map[key];
    if (value is String && value.isNotEmpty) return value;
    fail(where, '"$key" must be non-empty text');
    return '';
  }

  /// An optional list of strings.
  List<String> strings(Map<String, Object?> map, String key, String where) {
    final value = map[key];
    if (value == null) return const [];
    if (value is List<Object?> && value.every((v) => v is String)) {
      return value.cast<String>();
    }
    fail(where, '"$key" must be a list of text');
    return const [];
  }

  /// Parses a kind written as `int`, `list<ref>`, `map<string,int>`, etc.
  FieldKind? kind(String text, Map<String, Object?> field, String where) {
    final list = RegExp(r'^list<(.+)>$').firstMatch(text);
    if (list != null) {
      final element = kind(list[1] ?? '', field, where);
      return element == null ? null : ListKind(element);
    }
    final map = RegExp(r'^map<string, ?(.+)>$').firstMatch(text);
    if (map != null) {
      final value = kind(map[1] ?? '', field, where);
      return value == null ? null : MapKind(value);
    }
    switch (text) {
      case 'string':
        return const StringKind();
      case 'text':
        return const TextKind();
      case 'int':
        return const IntKind();
      case 'number':
        return const NumberKind();
      case 'bool':
        return const BoolKind();
      case 'dice':
        return const DiceKind();
      case 'enum':
        final values = strings(field, 'values', where);
        if (values.isEmpty) fail(where, 'enum needs "values"');
        return EnumKind(values);
      case 'ref':
        final type = field['type'];
        return RefKind(type is String ? type : null);
      case 'object':
        final nested = fields(field['fields'], where);
        if (nested.isEmpty) fail(where, 'object needs "fields"');
        return ObjectKind(nested);
      default:
        fail(where, 'unknown kind "$text"');
        return null;
    }
  }

  /// Parses a list of field definitions.
  List<FieldDefinition> fields(Object? raw, String where) {
    if (raw == null) return const [];
    if (raw is! List<Object?>) {
      fail(where, '"fields" must be a list');
      return const [];
    }
    final out = <FieldDefinition>[];
    for (final item in raw) {
      if (item is! Map<String, Object?>) {
        fail(where, 'each field must be a group of keys');
        continue;
      }
      final key = string(item, 'key', where);
      final at = '$where.$key';
      final parsed = kind(string(item, 'kind', at), item, at);
      if (parsed == null) continue;
      if (out.any((f) => f.key == key)) fail(at, 'duplicate field');
      final min = item['min'];
      final max = item['max'];
      final help = item['help'];
      final label = item['label'];
      out.add(
        FieldDefinition(
          key: key,
          label: label is String ? label : key,
          kind: parsed,
          required: item['required'] == true,
          defaultValue: item['default'],
          min: min is num ? min : null,
          max: max is num ? max : null,
          help: help is String ? help : null,
          dmOnly: item['dm_only'] == true,
        ),
      );
    }
    return out;
  }

  /// Loads `types/<key>.yaml`.
  TypeDefinition? type(String key) {
    final name = 'types/$key.yaml';
    final map = yaml(name);
    if (map == null) return null;
    if (map['key'] != key) fail(name, '"key" must be "$key"');
    final plural = string(map, 'plural', name);
    if (plural.isNotEmpty && !isValidSlug(plural)) {
      fail(name, '"plural" is used as a folder name and must be a slug');
    }
    final parsed = fields(map['fields'], name);
    for (final field in parsed) {
      if (commonKeys.contains(field.key) || isProvenanceKey(field.key)) {
        fail(name, '"${field.key}" is a reserved key');
      }
    }
    var view = map['view'] is String ? '${map['view']}' : 'generic';
    if (!knownViews.contains(view)) {
      warn('pack.view', name, 'unknown view "$view"; using generic');
      view = 'generic';
    }
    final checks = strings(map, 'validators', name);
    for (final check in checks) {
      if (!validators.containsKey(check)) {
        warn('pack.validator', name, 'unknown validator "$check"; skipped');
      }
    }
    final columns = strings(map, 'list_columns', name);
    for (final column in columns) {
      if (!commonKeys.contains(column) && !parsed.any((f) => f.key == column)) {
        fail(name, 'list column "$column" is not a field');
      }
    }
    final example = map['example'];
    if (example case {
      'front_matter': final Map<String, Object?> data,
      'body': final String body,
    }) {
      return TypeDefinition(
        key: key,
        label: string(map, 'label', name),
        plural: plural,
        icon: string(map, 'icon', name),
        view: view,
        fields: parsed,
        listColumns: columns,
        validators: checks,
        exampleData: data,
        exampleBody: body,
      );
    }
    fail(name, '"example" needs "front_matter" and "body"');
    return null;
  }

  /// Reads a text file the pack points to.
  String? textFile(String path, String where) {
    final text = checkRelativePath(path) is SafePath ? files[path] : null;
    if (text == null) fail(where, 'cannot read "$path"');
    return text?.replaceAll('\r\n', '\n').trim();
  }

  /// Builds the pack, or returns null if anything was fatal.
  PackDefinition? load() {
    final root = yaml('pack.yaml');
    if (root == null) return null;
    final id = string(root, 'id', 'pack.yaml');
    if (id.isNotEmpty && !isValidSlug(id)) fail('pack.yaml', '"id" is invalid');
    final version = root['version'];
    if (version is! int || version < 1) {
      fail('pack.yaml', '"version" must be a positive whole number');
    }

    final keys = strings(root, 'types', 'pack.yaml');
    if (keys.isEmpty) fail('pack.yaml', 'a pack needs at least one type');
    final types = <TypeDefinition>[];
    for (final key in keys) {
      if (!isValidSlug(key)) {
        fail('pack.yaml', '"$key" is not a valid type key');
        continue;
      }
      final loaded = type(key);
      if (loaded != null) types.add(loaded);
    }
    if (caseInsensitiveDuplicates(types.map((t) => t.plural)).isNotEmpty ||
        keys.toSet().length != keys.length) {
      fail('pack.yaml', 'type keys and folders must be unique');
    }

    final presets = <PresetDefinition>[];
    final rawPresets = root['presets'];
    if (rawPresets is List<Object?>) {
      for (final item in rawPresets) {
        if (item case {
          'key': final String key,
          'label': final String label,
          'file': final String file,
        }) {
          final text = textFile(file, 'preset $key');
          if (text != null) {
            presets.add(
              PresetDefinition(key: key, label: label, guidance: text),
            );
          }
        } else {
          fail('pack.yaml', 'each preset needs key, label and file');
        }
      }
    }

    final attribution = root['attribution'];
    final description = root['description'];
    final accent = root['accent'];
    final license = root['license'];
    final pack = PackDefinition(
      id: id,
      version: version is int ? version : 0,
      name: string(root, 'name', 'pack.yaml'),
      description: description is String ? description : '',
      accent: accent is String ? accent : '#7C5CFF',
      license: license is String ? license : '',
      attribution: attribution is String
          ? textFile(attribution, 'pack.yaml') ?? ''
          : '',
      types: types,
      presets: presets,
      promptRules: _optionalText(root, 'prompt_rules'),
      promptCheck: root['prompt_check'] is String
          ? '${root['prompt_check']}'
          : '',
      watchlist: _watchlist(root),
    );
    if (errors.isEmpty) _checkReferences(pack);
    return errors.isEmpty ? pack : null;
  }

  /// The text of an optional file named by [key].
  String _optionalText(Map<String, Object?> root, String key) {
    final path = root[key];
    return path is String ? textFile(path, 'pack.yaml') ?? '' : '';
  }

  /// Names listed in the pack's optional watchlist file.
  List<String> _watchlist(Map<String, Object?> root) {
    final path = root['watchlist'];
    if (path is! String) return const [];
    final map = yaml(path);
    return map == null ? const [] : strings(map, 'names', path);
  }

  /// Confirms ref targets exist and every example is itself valid.
  void _checkReferences(PackDefinition pack) {
    void kinds(FieldKind kind, String where) {
      switch (kind) {
        case RefKind(:final type?) when pack.type(type) == null:
          fail(where, 'refers to unknown type "$type"');
        case ListKind(:final element):
          kinds(element, where);
        case MapKind(:final value):
          kinds(value, where);
        case ObjectKind(:final fields):
          for (final f in fields) {
            kinds(f.kind, '$where.${f.key}');
          }
        default:
          break;
      }
    }

    for (final type in pack.types) {
      for (final field in type.fields) {
        kinds(field.kind, 'types/${type.key}.yaml.${field.key}');
      }
      final id = type.exampleData['id'];
      final parsed = parseEntity(
        pack: pack,
        path: 'entities/${type.plural}/${id is String ? id : 'x'}.md',
        content: serializeEntity(type, type.exampleData, type.exampleBody),
        validators: validators,
      );
      for (final issue in parsed.issues) {
        if (issue.severity != Severity.info) {
          fail('types/${type.key}.yaml example', issue.message);
        }
      }
    }
  }
}

/// Loads a pack from its files, keyed by `/`-separated path inside the pack.
PackLoadResult loadPack(
  Map<String, String> files, {
  Map<String, EntityValidator> validators = validatorRegistry,
}) {
  final loader = _Loader(files, validators);
  final pack = loader.load();
  return pack == null
      ? PackRejected(loader.errors)
      : PackLoaded(pack, loader.warnings);
}
