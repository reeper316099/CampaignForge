/// Editing widgets generated from the pack's field definitions, so no system
/// is hard-coded.
library;

import 'package:material_ui/material_ui.dart';

import '../../domain/format/entity_ref.dart';
import '../../domain/pack/field_kinds.dart';

/// Entries a reference field can point at, optionally of one type.
typedef RefChoices = List<({EntityRef ref, String name})> Function(
  String? type,
);

/// An editor for one field.
class FieldEditor extends StatelessWidget {
  /// Creates the editor.
  const FieldEditor({
    required this.field,
    required this.value,
    required this.onChanged,
    required this.choices,
    super.key,
  });

  /// Definition.
  final FieldDefinition field;

  /// Current value, possibly of the wrong shape if the file was hand-edited.
  final Object? value;

  /// Called with the new value; null removes it.
  final ValueChanged<Object?> onChanged;

  /// Targets for reference fields.
  final RefChoices choices;

  String get _label => [
    field.label,
    if (field.required) '*',
    if (field.dmOnly) '(DM only)',
  ].join(' ');

  bool get _fits => switch ((field.kind, value)) {
    (_, null) => true,
    (StringKind() || TextKind() || DiceKind() || RefKind(), final String _) =>
      true,
    (EnumKind(), final String _) => true,
    (IntKind() || NumberKind(), final num _) => true,
    (BoolKind(), final bool _) => true,
    (ListKind(), final List<Object?> _) => true,
    (ObjectKind() || MapKind(), final Map<String, Object?> _) => true,
    _ => false,
  };

  Widget _child(FieldDefinition f, Object? v, ValueChanged<Object?> change) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: FieldEditor(
          field: f,
          value: v,
          onChanged: change,
          choices: choices,
        ),
      );

  Widget _group(BuildContext context, String? summary, List<Widget> children) =>
      ExpansionTile(
        title: Text(_label),
        subtitle: summary == null ? null : Text(summary),
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(left: 16, bottom: 8),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        shape: const Border(),
        children: children,
      );

  Widget _typed(
    String? Function(String text) problem,
    Object? Function(String text) parse, {
    int lines = 1,
  }) => _ValueField(
    label: _label,
    help: field.help,
    text: '${value ?? ''}',
    lines: lines,
    problem: problem,
    parse: parse,
    onChanged: onChanged,
  );

  String? _range(num n) {
    final min = field.min;
    final max = field.max;
    if (min != null && n < min) return 'At least $min';
    if (max != null && n > max) return 'At most $max';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    if (!_fits) {
      // Hand-edited values are shown, never silently replaced.
      return InputDecorator(
        decoration: InputDecoration(
          labelText: _label,
          errorText: 'Unexpected value in the file',
          suffixIcon: IconButton(
            tooltip: 'Clear this value',
            icon: const Icon(Icons.clear),
            onPressed: () => onChanged(null),
          ),
        ),
        child: Text('$value'),
      );
    }
    switch (field.kind) {
      case StringKind():
        return _typed((_) => null, (t) => t);
      case TextKind():
        return _typed((_) => null, (t) => t, lines: 3);
      case DiceKind():
        return _typed(
          (t) => t.isEmpty || dicePattern.hasMatch(t)
              ? null
              : 'Use dice such as 2d8+4',
          (t) => t,
        );
      case IntKind():
        return _typed((t) {
          final n = int.tryParse(t);
          if (t.isEmpty) return null;
          return n == null ? 'Whole number' : _range(n);
        }, int.tryParse);
      case NumberKind():
        return _typed((t) {
          final n = double.tryParse(t);
          if (t.isEmpty) return null;
          return n == null || !n.isFinite ? 'Number' : _range(n);
        }, (t) => num.tryParse(t));
      case BoolKind():
        return CheckboxListTile(
          title: Text(_label),
          value: value == true,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          onChanged: (v) => onChanged((v ?? false) ? true : null),
        );
      case EnumKind(:final values):
        final current = value;
        return DropdownButtonFormField<String>(
          key: ValueKey(current),
          decoration: InputDecoration(labelText: _label),
          initialValue: current is String ? current : null,
          isExpanded: true,
          items: [
            const DropdownMenuItem(value: '', child: Text('—')),
            for (final v in {...values, if (current is String) current})
              DropdownMenuItem(value: v, child: Text(v)),
          ],
          onChanged: (v) => onChanged(v == '' ? null : v),
        );
      case RefKind(:final type):
        final current = value;
        final options = choices(type);
        final known = {for (final o in options) '${o.ref}'};
        return DropdownButtonFormField<String>(
          key: ValueKey(current),
          decoration: InputDecoration(labelText: _label),
          initialValue: current is String ? current : null,
          isExpanded: true,
          items: [
            const DropdownMenuItem(value: '', child: Text('—')),
            if (current is String && !known.contains(current))
              DropdownMenuItem(
                value: current,
                child: Text('$current (missing)'),
              ),
            for (final o in options)
              DropdownMenuItem(value: '${o.ref}', child: Text(o.name)),
          ],
          onChanged: (v) => onChanged(v == '' ? null : v),
        );
      case ListKind(element: StringKind()):
        final list = switch (value) {
          final List<Object?> l => l,
          _ => const <Object?>[],
        };
        return _ValueField(
          label: '$_label, one per line',
          help: field.help,
          text: list.join('\n'),
          lines: 2,
          problem: (_) => null,
          parse: (t) => [
            for (final line in t.split('\n'))
              if (line.trim().isNotEmpty) line.trim(),
          ],
          onChanged: onChanged,
        );
      case ListKind(:final element):
        final list = switch (value) {
          final List<Object?> l => l,
          _ => const <Object?>[],
        };
        List<Object?> replaced(int i, Object? next) => [
          for (var n = 0; n < list.length; n++)
            if (n != i) list[n] else ?next,
        ];
        return _group(context, '${list.length} item(s)', [
          for (var i = 0; i < list.length; i++)
            Row(
              // A new key after removals stops text jumping between rows.
              key: ValueKey('${field.key} $i of ${list.length}'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _child(
                    FieldDefinition(
                      key: '$i',
                      label: '${field.label} ${i + 1}',
                      kind: element,
                    ),
                    list[i],
                    (v) => onChanged(replaced(i, v)),
                  ),
                ),
                IconButton(
                  tooltip: 'Remove ${field.label} ${i + 1}',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => onChanged(replaced(i, null)),
                ),
              ],
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.add),
              label: Text('Add to ${field.label}'),
              onPressed: () => onChanged([
                ...list,
                element is ObjectKind ? <String, Object?>{} : '',
              ]),
            ),
          ),
        ]);
      case ObjectKind(:final fields):
        final map = switch (value) {
          final Map<String, Object?> m => m,
          _ => const <String, Object?>{},
        };
        void change(String key, Object? v) {
          final next = {...map};
          v == null || v == '' ? next.remove(key) : next[key] = v;
          onChanged(next);
        }

        final children = [
          for (final f in fields)
            _child(f, map[f.key], (v) => change(f.key, v)),
        ];
        // Inside a list row the object needs no second heading.
        return int.tryParse(field.key) != null
            ? Column(children: children)
            : _group(context, null, children);
      case MapKind(value: final inner):
        final map = switch (value) {
          final Map<String, Object?> m => m,
          _ => const <String, Object?>{},
        };
        return _ValueField(
          label: '$_label, one "name: value" per line',
          help: field.help,
          text: [for (final e in map.entries) '${e.key}: ${e.value}']
              .join('\n'),
          lines: 2,
          problem: (t) => _parseMap(t, inner) == null
              ? 'Each line needs a name, a colon and a value'
              : null,
          parse: (t) => _parseMap(t, inner),
          onChanged: onChanged,
        );
    }
  }

  static Map<String, Object?>? _parseMap(String text, FieldKind kind) {
    final map = <String, Object?>{};
    for (final line in text.split('\n')) {
      if (line.trim().isEmpty) continue;
      final colon = line.indexOf(':');
      if (colon < 1) return null;
      final key = line.substring(0, colon).trim();
      final raw = line.substring(colon + 1).trim();
      final Object? value = kind is IntKind
          ? int.tryParse(raw)
          : kind is NumberKind
          ? num.tryParse(raw)
          : raw;
      if (key.isEmpty || value == null || raw.isEmpty) return null;
      map[key] = value;
    }
    return map;
  }
}

/// A text box that only reports values that parse; until then it shows why.
class _ValueField extends StatefulWidget {
  const _ValueField({
    required this.label,
    required this.help,
    required this.text,
    required this.lines,
    required this.problem,
    required this.parse,
    required this.onChanged,
  });

  final String label;
  final String? help;
  final String text;
  final int lines;
  final String? Function(String) problem;
  final Object? Function(String) parse;
  final ValueChanged<Object?> onChanged;

  @override
  State<_ValueField> createState() => _ValueFieldState();
}

class _ValueFieldState extends State<_ValueField> {
  late final TextEditingController _text = TextEditingController(
    text: widget.text,
  );
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _text,
    minLines: widget.lines,
    maxLines: widget.lines == 1 ? 1 : 8,
    decoration: InputDecoration(
      labelText: widget.label,
      helperText: widget.help,
      helperMaxLines: 3,
      errorText: _error,
    ),
    onChanged: (text) {
      final error = widget.problem(text);
      setState(() => _error = error);
      if (error == null) {
        widget.onChanged(text.isEmpty ? null : widget.parse(text));
      }
    },
  );
}
