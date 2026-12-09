/// The New campaign form.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../shell/app_controller.dart';

/// Asks for title, system, description and location, then creates.
Future<void> showNewCampaignDialog(
  BuildContext context,
  AppController app,
) async {
  if (app.usablePacks.isEmpty) return;
  await showDialog<void>(context: context, builder: (_) => _Dialog(app));
}

class _Dialog extends StatefulWidget {
  const _Dialog(this.app);

  final AppController app;

  @override
  State<_Dialog> createState() => _DialogState();
}

class _DialogState extends State<_Dialog> {
  final _title = TextEditingController();
  final _description = TextEditingController();
  late String _pack = widget.app.usablePacks.first.id;
  late String _folder = widget.app.campaignsFolder;
  String? _error;
  String? _cover;

  Future<void> _chooseCover() async {
    final picked = await widget.app.platform.pickImages();
    if (picked.isNotEmpty && mounted) setState(() => _cover = picked.first);
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _choose() async {
    final folder = await widget.app.platform.pickFolder(
      confirmLabel: 'Use folder',
    );
    if (folder != null && mounted) setState(() => _folder = folder);
  }

  void _create() {
    final title = _title.text.trim();
    final pack = widget.app.pack(_pack);
    if (title.isEmpty || title.length > 120 || pack == null) {
      setState(() => _error = 'Give it a title of up to 120 characters');
      return;
    }
    Navigator.of(context).pop();
    unawaited(
      widget.app.create(
        pack: pack,
        title: title,
        description: _description.text.trim(),
        parent: _folder,
        cover: _cover,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('New campaign'),
    content: SizedBox(
      width: 460,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _title,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'Title',
                errorText: _error,
              ),
              onSubmitted: (_) => _create(),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _pack,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Game system'),
              items: [
                for (final pack in widget.app.usablePacks)
                  DropdownMenuItem(value: pack.id, child: Text(pack.name)),
              ],
              onChanged: (value) => setState(() => _pack = value ?? _pack),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _description,
              decoration: const InputDecoration(
                labelText: 'Description (optional)',
              ),
              maxLines: 2,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _cover == null
                        ? 'No cover image'
                        : 'Cover: ${p.basename(_cover ?? '')}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                TextButton(
                  onPressed: () => unawaited(_chooseCover()),
                  child: const Text('Choose cover…'),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Saved in: $_folder',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                TextButton(
                  onPressed: () => unawaited(_choose()),
                  child: const Text('Change…'),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _create, child: const Text('Create')),
    ],
  );
}
