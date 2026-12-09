/// A searchable list for choosing several entries.
library;

import 'package:material_ui/material_ui.dart';

import '../../domain/format/entity_ref.dart';
import '../campaign/campaign_controller.dart';

/// Shows every entry with a checkbox; returns the chosen set, or null if
/// cancelled.
Future<Set<EntityRef>?> pickEntries(
  BuildContext context, {
  required String title,
  required CampaignController campaign,
  required Set<EntityRef> initial,
}) => showDialog<Set<EntityRef>>(
  context: context,
  builder: (_) => _Picker(title, campaign, initial),
);

class _Picker extends StatefulWidget {
  const _Picker(this.title, this.campaign, this.initial);

  final String title;
  final CampaignController campaign;
  final Set<EntityRef> initial;

  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  late final Set<EntityRef> _chosen = {...widget.initial};
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final c = widget.campaign;
    final entries = [
      for (final e in c.repo.index.entries)
        if (_query.isEmpty ||
            e.name.toLowerCase().contains(_query.toLowerCase()) ||
            '${e.ref}'.contains(_query.toLowerCase()))
          e,
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 460,
        height: 420,
        child: Column(
          children: [
            TextField(
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Search entries',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
            Expanded(
              child: entries.isEmpty
                  ? const Center(child: Text('Nothing matches'))
                  : ListView.builder(
                      itemCount: entries.length,
                      itemBuilder: (context, i) {
                        final e = entries[i];
                        return CheckboxListTile(
                          dense: true,
                          value: _chosen.contains(e.ref),
                          title: Text(e.name),
                          subtitle: Text('${e.ref}'),
                          onChanged: (on) => setState(
                            () => on ?? false
                                ? _chosen.add(e.ref)
                                : _chosen.remove(e.ref),
                          ),
                        );
                      },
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
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_chosen),
          child: Text('Use ${_chosen.length} chosen'),
        ),
      ],
    );
  }
}
