/// The searchable list used to link to another entry.
library;

import 'package:material_ui/material_ui.dart';

import '../../domain/format/entity_ref.dart';

/// One thing that can be linked to.
typedef EntryChoice = ({EntityRef ref, String name, String type});

/// Asks which entry to link to; null if cancelled.
Future<EntryChoice?> pickEntry(
  BuildContext context,
  List<EntryChoice> choices,
) => showDialog<EntryChoice>(
  context: context,
  builder: (context) => _Picker(choices),
);

class _Picker extends StatefulWidget {
  const _Picker(this.choices);

  final List<EntryChoice> choices;

  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  String _query = '';

  List<EntryChoice> get _hits {
    final q = _query.trim().toLowerCase();
    return [
      for (final c in widget.choices)
        if (c.name.toLowerCase().contains(q) || '${c.ref}'.contains(q)) c,
    ].take(50).toList();
  }

  @override
  Widget build(BuildContext context) {
    final hits = _hits;
    return AlertDialog(
      title: const Text('Link to an entry'),
      content: SizedBox(
        width: 420,
        height: 360,
        child: Column(
          children: [
            TextField(
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Search entries'),
              onChanged: (value) => setState(() => _query = value),
              onSubmitted: (_) {
                if (hits.isNotEmpty) Navigator.of(context).pop(hits.first);
              },
            ),
            Expanded(
              child: hits.isEmpty
                  ? const Center(child: Text('No matching entries'))
                  : ListView(
                      children: [
                        for (final c in hits)
                          ListTile(
                            dense: true,
                            title: Text(c.name),
                            subtitle: Text('${c.type} · ${c.ref}'),
                            onTap: () => Navigator.of(context).pop(c),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}
