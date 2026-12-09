/// A compact read-only sheet of an entry's fields, laid out from the pack's
/// definitions. Creature stat blocks use it, and so does the players preview.
/// It shows what is written; it calculates nothing.
library;

import 'package:material_ui/material_ui.dart';

import '../../domain/format/entity_ref.dart';
import '../../domain/format/markdown/parser.dart';
import '../../domain/pack/field_kinds.dart';
import '../theme/tokens.dart';
import 'markdown_view.dart';
import 'view_context.dart';

/// A short one-line form of a value, such as `Walk 30, Climb 20`.
String inlineValue(
  FieldKind kind,
  Object? value,
  String? Function(EntityRef ref) nameOf,
) => switch ((kind, value)) {
  (RefKind(), final String text) => switch (EntityRef.tryParse(text)) {
    final ref? => nameOf(ref) ?? '$text (missing)',
    null => text,
  },
  (ListKind(:final element), final List<Object?> list) => [
    for (final item in list) inlineValue(element, item, nameOf),
  ].join(', '),
  (ObjectKind(:final fields), final Map<String, Object?> map) => [
    for (final f in fields)
      if (map[f.key] case final item?)
        if (item == true)
          f.label
        else if (item != false)
          '${f.label} ${inlineValue(f.kind, item, nameOf)}',
  ].join(', '),
  (MapKind(value: final inner), final Map<String, Object?> map) => [
    for (final entry in map.entries)
      '${entry.key} ${inlineValue(inner, entry.value, nameOf)}',
  ].join(', '),
  (_, true) => 'Yes',
  (_, false) => 'No',
  (_, null) => '',
  (_, final other) => '$other',
};

/// Draws the fields of [data] that have values.
class StatView extends StatelessWidget {
  /// Creates the sheet.
  const StatView({
    required this.fields,
    required this.data,
    required this.view,
    super.key,
  });

  /// Definitions, in display order.
  final List<FieldDefinition> fields;

  /// Values.
  final Map<String, Object?> data;

  /// Link resolution.
  final ViewContext view;

  /// A group of numbers, such as ability scores, reads best as a small table.
  Widget? _scores(BuildContext context, FieldDefinition field, Object? value) {
    final kind = field.kind;
    if (kind is! ObjectKind || value is! Map<String, Object?>) return null;
    if (!kind.fields.every((f) => f.kind is IntKind && f.required)) return null;
    final text = Theme.of(context).textTheme;
    return Semantics(
      label: field.label,
      child: Wrap(
        spacing: 20,
        children: [
          for (final f in kind.fields)
            Column(
              children: [
                Text(f.label, style: text.labelMedium),
                Text('${value[f.key] ?? '—'}', style: text.titleMedium),
              ],
            ),
        ],
      ),
    );
  }

  /// A list of named entries, such as traits and actions.
  Widget? _sections(
    BuildContext context,
    FieldDefinition field,
    Object? value,
  ) {
    final (kind, items) = switch ((field.kind, value)) {
      (ListKind(element: ObjectKind(:final fields)), final List<Object?> l) => (
        fields,
        l,
      ),
      _ => (null, null),
    };
    if (kind == null || items == null || items.isEmpty) return null;
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(field.label, style: text.titleMedium),
        ),
        const Divider(height: 8),
        for (final item in items.whereType<Map<String, Object?>>()) ...[
          for (final f in kind)
            if (item[f.key] case final part?)
              if (f.kind is TextKind)
                MarkdownView(parseMarkdown('$part').blocks, view: view)
              else
                Text(
                  inlineValue(f.kind, part, view.nameOf),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
        ],
      ],
    );
  }

  Widget _row(BuildContext context, FieldDefinition field, Object? value) {
    final label = TextStyle(
      fontWeight: FontWeight.bold,
      color: ForgeTokens.of(context).accent,
    );
    final kind = field.kind;
    if (kind is TextKind) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(field.label, style: label),
          MarkdownView(parseMarkdown('$value').blocks, view: view),
        ],
      );
    }
    final ref = kind is RefKind && value is String
        ? EntityRef.tryParse(value)
        : null;
    final line = Text.rich(
      TextSpan(
        children: [
          TextSpan(text: '${field.label}  ', style: label),
          TextSpan(text: inlineValue(kind, value, view.nameOf)),
        ],
      ),
    );
    return ref != null && view.nameOf(ref) != null
        ? InkWell(onTap: () => view.openEntry(ref), child: line)
        : line;
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final field in fields)
        if (data[field.key] case final value?)
          if (inlineValue(field.kind, value, view.nameOf).isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child:
                  _scores(context, field, value) ??
                  _sections(context, field, value) ??
                  _row(context, field, value),
            ),
    ],
  );
}
