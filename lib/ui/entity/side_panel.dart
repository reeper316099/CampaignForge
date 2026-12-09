/// Pictures, the image prompt, backlinks and problems of the open entry.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/format/entity_ref.dart';
import '../../domain/format/issue.dart';
import '../campaign/campaign_controller.dart';
import '../common/campaign_image.dart';
import 'entity_draft.dart';
import 'type_icons.dart';

/// The pictures listed in an entry's front matter.
List<Map<String, Object?>> imagesOf(Map<String, Object?> data) =>
    switch (data['images']) {
      final List<Object?> l => l.whereType<Map<String, Object?>>().toList(),
      _ => const [],
    };

/// Adds [path] to the entry; the first picture becomes the portrait.
void attachImage(EntityDraft draft, String path) {
  final images = imagesOf(draft.data);
  draft.setValue('images', [
    ...images,
    {'file': path, if (images.isEmpty) 'role': 'portrait'},
  ]);
}

/// The right-hand column of the entry page.
class SidePanel extends StatelessWidget {
  /// Creates the panel.
  const SidePanel({required this.campaign, required this.draft, super.key});

  /// Campaign state.
  final CampaignController campaign;

  /// The open entry.
  final EntityDraft draft;

  String get _folder =>
      campaign.repo.pack.type(draft.ref.type)?.plural ?? 'images';

  Future<void> _pick() async {
    for (final file in await campaign.platform.pickImages()) {
      final path = await campaign.addImageFile(file, folder: _folder);
      if (path != null) attachImage(draft, path);
    }
  }

  Future<void> _paste() async {
    final bytes = await campaign.platform.clipboardImage();
    if (bytes == null) {
      campaign.report('There is no picture on the clipboard.');
      return;
    }
    final path = await campaign.addImage(
      bytes,
      folder: _folder,
      name: draft.ref.slug,
    );
    if (path != null) attachImage(draft, path);
  }

  void _replace(int index, Map<String, Object?>? next) {
    final images = imagesOf(draft.data);
    draft.setValue('images', [
      for (var i = 0; i < images.length; i++)
        if (i != index) images[i] else ?next,
    ]);
  }

  void _makePortrait(int index) {
    final images = imagesOf(draft.data);
    draft.setValue('images', [
      for (var i = 0; i < images.length; i++)
        if (i == index)
          {...images[i], 'role': 'portrait'}
        else if (images[i]['role'] == 'portrait')
          {...images[i]}..remove('role')
        else
          images[i],
    ]);
  }

  Widget _heading(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 4),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleSmall),
    ),
  );

  Widget _picture(BuildContext context, int i, Map<String, Object?> image) {
    final file = '${image['file']}';
    final portrait = image['role'] == 'portrait';
    Widget field(String key, String label) => TextFormField(
      key: ValueKey('${draft.revision} $file $key'),
      initialValue: '${image[key] ?? ''}',
      decoration: InputDecoration(labelText: label, isDense: true),
      onChanged: (value) {
        final current = imagesOf(draft.data);
        if (i >= current.length) return;
        final next = {...current[i]};
        value.isEmpty ? next.remove(key) : next[key] = value;
        _replace(i, next);
      },
    );
    return Padding(
      key: ValueKey(file),
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 150,
            child: CampaignImage(
              files: campaign.repo.files,
              path: file,
              fit: BoxFit.contain,
              label: '${image['alt'] ?? file}',
            ),
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  portrait ? 'Portrait' : file.split('/').last,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                tooltip: portrait ? 'This is the portrait' : 'Use as portrait',
                icon: Icon(portrait ? Icons.star : Icons.star_border),
                onPressed: portrait ? null : () => _makePortrait(i),
              ),
              IconButton(
                tooltip: 'Remove from this entry (the file stays)',
                icon: const Icon(Icons.link_off),
                onPressed: () => _replace(i, null),
              ),
            ],
          ),
          field('caption', 'Caption'),
          field('alt', 'Description for screen readers'),
        ],
      ),
    );
  }

  Widget _link(EntityRef ref) {
    final entry = campaign.repo.index[ref];
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(typeIcon(campaign.repo.pack.type(ref.type)?.icon)),
      title: Text(entry?.name ?? '$ref'),
      onTap: () => unawaited(campaign.openEntry(ref)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final images = imagesOf(draft.data);
    final index = campaign.repo.index;
    final entry = index[draft.ref];
    final backlinks = index.backlinks(draft.ref).toList()
      ..sort((a, b) => '$a'.compareTo('$b'));
    final missing = [
      for (final ref in entry?.outgoing ?? const <EntityRef>{})
        if (index[ref] == null) ref,
    ]..sort((a, b) => '$a'.compareTo('$b'));
    final prompt = '${draft.data['image_prompt'] ?? ''}';
    return Material(
      type: MaterialType.transparency,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
        children: [
          _heading(context, 'Images'),
          for (final (i, image) in images.indexed) _picture(context, i, image),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.add_photo_alternate_outlined),
                label: const Text('Add image'),
                onPressed: () => unawaited(_pick()),
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.content_paste),
                label: const Text('Paste image'),
                onPressed: () => unawaited(_paste()),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text('You can also drop image files on this page.'),
          ),
          _heading(context, 'Image prompt'),
          TextFormField(
            key: ValueKey('prompt ${draft.revision}'),
            initialValue: prompt,
            minLines: 2,
            maxLines: 6,
            decoration: const InputDecoration(
              labelText: 'For an image generator',
            ),
            onChanged: (value) => draft.setValue('image_prompt', value),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.copy),
              label: const Text('Copy prompt'),
              onPressed: prompt.isEmpty
                  ? null
                  : () => unawaited(
                      Clipboard.setData(ClipboardData(text: prompt)),
                    ),
            ),
          ),
          _heading(context, 'Linked from'),
          if (backlinks.isEmpty) const Text('Nothing links here yet.'),
          for (final ref in backlinks) _link(ref),
          if (missing.isNotEmpty) _heading(context, 'Missing links'),
          for (final ref in missing)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.warning_amber),
              title: Text('$ref'),
              trailing: TextButton(
                onPressed: () => unawaited(campaign.createStub(ref)),
                child: const Text('Create stub'),
              ),
            ),
          if (draft.issues.isNotEmpty) _heading(context, 'Check these'),
          for (final issue in draft.issues)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                issue.severity == Severity.error
                    ? Icons.error_outline
                    : Icons.info_outline,
              ),
              title: Text(issue.message),
            ),
        ],
      ),
    );
  }
}
