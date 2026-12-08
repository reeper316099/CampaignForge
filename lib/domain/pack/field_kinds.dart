/// The kinds of values a pack field can hold.
library;

/// A value kind. `sealed` means every `switch` must handle all of them.
sealed class FieldKind {
  const FieldKind();
}

/// One line of text.
final class StringKind extends FieldKind {
  /// Creates the kind.
  const StringKind();
}

/// Markdown text.
final class TextKind extends FieldKind {
  /// Creates the kind.
  const TextKind();
}

/// Whole number.
final class IntKind extends FieldKind {
  /// Creates the kind.
  const IntKind();
}

/// Any number.
final class NumberKind extends FieldKind {
  /// Creates the kind.
  const NumberKind();
}

/// True or false.
final class BoolKind extends FieldKind {
  /// Creates the kind.
  const BoolKind();
}

/// One of a fixed list.
final class EnumKind extends FieldKind {
  /// Creates the kind.
  const EnumKind(this.values);

  /// Allowed values.
  final List<String> values;
}

/// A dice expression such as `2d6+3`.
final class DiceKind extends FieldKind {
  /// Creates the kind.
  const DiceKind();
}

/// A `type/slug` reference.
final class RefKind extends FieldKind {
  /// Creates the kind; [type] restricts the target, or null for any.
  const RefKind([this.type]);

  /// Required target type.
  final String? type;
}

/// A list of one kind.
final class ListKind extends FieldKind {
  /// Creates the kind.
  const ListKind(this.element);

  /// Kind of each entry.
  final FieldKind element;
}

/// A group of named fields.
final class ObjectKind extends FieldKind {
  /// Creates the kind.
  const ObjectKind(this.fields);

  /// Nested fields.
  final List<FieldDefinition> fields;
}

/// Free keys, each holding the same kind.
final class MapKind extends FieldKind {
  /// Creates the kind.
  const MapKind(this.value);

  /// Kind of each value.
  final FieldKind value;
}

/// One field of an entity type.
class FieldDefinition {
  /// Creates a field.
  const FieldDefinition({
    required this.key,
    required this.label,
    required this.kind,
    this.required = false,
    this.defaultValue,
    this.min,
    this.max,
    this.help,
    this.dmOnly = false,
  });

  /// Front matter key.
  final String key;

  /// Form label.
  final String label;

  /// Value kind.
  final FieldKind kind;

  /// Must be present.
  final bool required;

  /// Pre-filled value for new entities.
  final Object? defaultValue;

  /// Smallest allowed number.
  final num? min;

  /// Largest allowed number.
  final num? max;

  /// Hint shown in forms and prompts.
  final String? help;

  /// Never included in anything players see.
  final bool dmOnly;
}

/// Dice such as `d20`, `2d6`, `4d8 + 12`.
final RegExp dicePattern = RegExp(
  r'^([1-9]\d{0,2})?d(2|3|4|6|8|10|12|20|100)( ?[+-] ?\d{1,4})?$',
);
