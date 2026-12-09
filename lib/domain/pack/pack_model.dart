/// A system pack: pure data describing one game system.
library;

import 'field_kinds.dart';

/// One entity type, such as NPC or creature.
class TypeDefinition {
  /// Creates a type.
  const TypeDefinition({
    required this.key,
    required this.label,
    required this.plural,
    required this.icon,
    required this.view,
    required this.fields,
    required this.listColumns,
    required this.validators,
    required this.exampleData,
    required this.exampleBody,
  });

  /// Used in refs, such as `npc`.
  final String key;

  /// Display name.
  final String label;

  /// Folder name, such as `npcs`.
  final String plural;

  /// Name of a built-in Material icon.
  final String icon;

  /// Screen used to show it: `generic` or a registered special view.
  final String view;

  /// Type-specific fields, in display and file order.
  final List<FieldDefinition> fields;

  /// Field keys shown in lists.
  final List<String> listColumns;

  /// Names of advisory validators to run.
  final List<String> validators;

  /// Front matter of the sample entity.
  final Map<String, Object?> exampleData;

  /// Body of the sample entity.
  final String exampleBody;
}

/// A prompt preset offered by a pack.
class PresetDefinition {
  /// Creates a preset.
  const PresetDefinition({
    required this.key,
    required this.label,
    required this.guidance,
  });

  /// Stable id.
  final String key;

  /// Menu label.
  final String label;

  /// Text added to the prompt.
  final String guidance;
}

/// A loaded pack.
class PackDefinition {
  /// Creates a pack.
  const PackDefinition({
    required this.id,
    required this.version,
    required this.name,
    required this.description,
    required this.accent,
    required this.license,
    required this.attribution,
    required this.types,
    required this.presets,
    this.promptRules = '',
    this.promptCheck = '',
    this.watchlist = const [],
  });

  /// Stable id stored in campaigns.
  final String id;

  /// Increases when the pack changes shape.
  final int version;

  /// Display name.
  final String name;

  /// One-line description.
  final String description;

  /// Color hint as `#RRGGBB`.
  final String accent;

  /// License of the pack's content.
  final String license;

  /// Text appended to exports; empty if none is needed.
  final String attribution;

  /// Entity types in menu order.
  final List<TypeDefinition> types;

  /// Prompt presets.
  final List<PresetDefinition> presets;

  /// Extra rules this system adds to every prompt.
  final String promptRules;

  /// Extra line for the AI's self-check.
  final String promptCheck;

  /// Names worth a second look when imported; advisory only.
  final List<String> watchlist;

  /// The type with [key], or null.
  TypeDefinition? type(String key) =>
      types.where((t) => t.key == key).firstOrNull;

  /// The type stored in folder [plural], or null.
  TypeDefinition? typeForFolder(String plural) =>
      types.where((t) => t.plural == plural).firstOrNull;

  /// All entity folder names.
  Set<String> get folders => {for (final t in types) t.plural};
}
