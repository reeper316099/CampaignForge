/// One entry: its header, fields, body editor and side panel.
library;

import 'dart:async';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/campaign/encounter.dart';
import '../../domain/campaign/provenance.dart';
import '../../domain/export/player_view.dart';
import '../../domain/format/entity_ref.dart';
import '../../domain/format/slug.dart';
import '../../domain/maps/pins.dart';
import '../../domain/pack/pack_model.dart';
import '../campaign/campaign_controller.dart';
import '../common/banners.dart';
import '../common/campaign_image.dart';
import '../common/dialogs.dart';
import '../common/links.dart';
import '../editor/body_editor.dart';
import '../editor/entry_picker.dart';
import '../export/export_flow.dart';
import '../maps/map_viewer.dart';
import '../theme/tokens.dart';
import 'badges.dart';
import 'entity_draft.dart';
import 'field_form.dart';
import 'markdown_view.dart';
import 'side_panel.dart';
import 'stat_view.dart';
import 'type_icons.dart';
import 'view_context.dart';

final RegExp _tag = RegExp(r'^[a-z0-9][a-z0-9-]*$');

/// The entry screen.
class EntityPage extends StatefulWidget {
  /// Creates the page.
  const EntityPage({required this.campaign, required this.draft, super.key});

  /// Campaign state.
  final CampaignController campaign;

  /// The open entry.
  final EntityDraft draft;

  @override
  State<EntityPage> createState() => _EntityPageState();
}

class _EntityPageState extends State<EntityPage> {
  bool _detailsOpen = false;
  bool _editingStats = false;
  bool? _panelOpen;
  bool _conflictShowing = false;
  bool _dropping = false;

  CampaignController get _c => widget.campaign;
  EntityDraft get _draft => widget.draft;

  @override
  void initState() {
    super.initState();
    _draft.addListener(_onDraft);
  }

  @override
  void dispose() {
    _draft.removeListener(_onDraft);
    super.dispose();
  }

  void _onDraft() {
    if (_draft.conflict != null && !_conflictShowing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_resolveConflict());
      });
    }
  }

  Future<void> _resolveConflict() async {
    final disk = _draft.conflict;
    if (disk == null || _conflictShowing) return;
    _conflictShowing = true;
    final keep = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) =>
          _ConflictDialog(mine: _draft.preview(), theirs: disk.content),
    );
    _conflictShowing = false;
    switch (keep) {
      case true:
        await _draft.keepMine();
      case false:
        _draft.reload();
      case null:
        break;
    }
  }

  ViewContext _view(BuildContext context) => ViewContext(
    files: _c.repo.files,
    nameOf: (ref) => _c.repo.index[ref]?.name,
    openEntry: (ref) => unawaited(_c.openEntry(ref)),
    openLink: (context, href) =>
        unawaited(confirmAndOpen(context, _c.platform, href)),
  );

  List<EntryChoice> _choices() => [
    for (final e in _c.repo.index.entries)
      if (e.ref != _draft.ref)
        (
          ref: e.ref,
          name: e.name,
          type: _c.repo.pack.type(e.ref.type)?.label ?? e.ref.type,
        ),
  ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  Future<({String path, String alt})?> _addBodyImage() async {
    final picked = await _c.platform.pickImages();
    if (picked.isEmpty) return null;
    final type = _c.repo.pack.type(_draft.ref.type);
    final path = await _c.addImageFile(
      picked.first,
      folder: type?.plural ?? 'images',
    );
    if (path == null || !mounted) return null;
    final alt = await askText(
      context,
      title: 'Describe the image',
      label: 'Description for screen readers',
      confirm: 'Insert',
    );
    return (path: path, alt: alt ?? '');
  }

  Future<void> _drop(DropDoneDetails details) async {
    final type = _c.repo.pack.type(_draft.ref.type);
    for (final file in details.files) {
      final path = await _c.addImageFile(
        file.path,
        folder: type?.plural ?? 'images',
      );
      if (path != null) attachImage(_draft, path);
    }
  }

  Future<void> _changeId() async {
    final slug = await askText(
      context,
      title: 'Change id (links are updated too)',
      label: 'New id',
      confirm: 'Change',
      validate: (v) =>
          isValidSlug(v) ? null : 'Lowercase words joined by hyphens',
    );
    if (slug != null) await _c.renameEntry(_draft.ref, slug);
  }

  Future<void> _trash() async {
    final sure = await askConfirm(
      context,
      title: 'Move to the trash?',
      message: 'You can restore it from Trash. A backup is made first.',
      confirm: 'Move to trash',
    );
    if (sure) await _c.trashEntry(_draft.ref);
  }

  Future<void> _addTag(List<String> tags) async {
    final tag = await askText(
      context,
      title: 'Add a tag',
      label: 'Tag',
      confirm: 'Add',
      validate: (v) => !_tag.hasMatch(v)
          ? 'Use lowercase letters, digits and hyphens'
          : tags.length >= 12
          ? 'An entry can have up to 12 tags'
          : null,
    );
    if (tag != null && !tags.contains(tag)) {
      _draft.setValue('tags', [...tags, tag]);
    }
  }

  List<String> get _tags => switch (_draft.data['tags']) {
    final List<Object?> l => l.whereType<String>().toList(),
    _ => const [],
  };

  Widget _saveIndicator() {
    final (icon, label) = switch (_draft.state) {
      SaveState.saved => (Icons.check, 'Saved'),
      SaveState.unsaved => (Icons.circle_outlined, 'Unsaved'),
      SaveState.saving => (Icons.sync, 'Saving'),
      SaveState.error => (Icons.error_outline, 'Error'),
    };
    return Semantics(
      liveRegion: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [Icon(icon, size: 16), const SizedBox(width: 4), Text(label)],
      ),
    );
  }

  Widget _header(TypeDefinition type, bool panel) {
    final ref = _draft.ref;
    final origin = _c.repo.originOf(ref);
    final pinned = _c.pins.contains(ref);
    final t = ForgeTokens.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Back to the list',
                icon: const Icon(Icons.arrow_back),
                onPressed: () => unawaited(_c.leaveEntry()),
              ),
              Icon(
                typeIcon(type.icon),
                color: t.primary,
                semanticLabel: type.label,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  key: ValueKey('name ${_draft.revision}'),
                  initialValue: '${_draft.data['name'] ?? ''}',
                  style: Theme.of(context).textTheme.headlineSmall,
                  maxLength: 120,
                  decoration: const InputDecoration(
                    isDense: true,
                    hintText: 'Name',
                    counterText: '',
                    border: InputBorder.none,
                  ),
                  onChanged: (value) => _draft.setValue('name', value),
                ),
              ),
              _saveIndicator(),
              IconButton(
                tooltip: pinned ? 'Unpin' : 'Pin to the top of lists',
                isSelected: pinned,
                icon: Icon(pinned ? Icons.push_pin : Icons.push_pin_outlined),
                onPressed: () => unawaited(_c.setPinned(ref, pinned: !pinned)),
              ),
              IconButton(
                tooltip: panel ? 'Hide images and links' : 'Images and links',
                isSelected: panel,
                icon: const Icon(Icons.view_sidebar_outlined),
                onPressed: () => setState(() => _panelOpen = !panel),
              ),
              PopupMenuButton<VoidCallback>(
                tooltip: 'More',
                onSelected: (run) => run(),
                // Not named "context": the dialog must open from this page,
                // since the menu's own context is gone once it closes.
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: () =>
                        unawaited(startExport(context, _c, only: _draft.ref)),
                    child: const Text('Export…'),
                  ),
                  PopupMenuItem(
                    value: () => unawaited(_changeId()),
                    child: const Text('Change id…'),
                  ),
                  PopupMenuItem(
                    value: () => unawaited(_trash()),
                    child: const Text('Move to trash'),
                  ),
                ],
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilterChip(
                  avatar: Icon(
                    _draft.data['visibility'] == 'players'
                        ? Icons.visibility_outlined
                        : Icons.lock_outline,
                    size: 18,
                  ),
                  label: Text(
                    _draft.data['visibility'] == 'players'
                        ? 'Players'
                        : 'DM only',
                  ),
                  tooltip: 'Who can see this entry',
                  showCheckmark: false,
                  selected: _draft.data['visibility'] == 'players',
                  onSelected: (players) =>
                      _draft.setValue('visibility', players ? 'players' : 'dm'),
                ),
                ProvenanceBadge(origin),
                if (origin == Origin.aiDraft)
                  TextButton.icon(
                    icon: const Icon(Icons.verified_outlined),
                    label: const Text('Mark reviewed'),
                    onPressed: () => unawaited(_c.markReviewed([ref])),
                  ),
                for (final tag in _tags)
                  InputChip(
                    label: Text(tag),
                    deleteButtonTooltipMessage: 'Remove tag $tag',
                    onDeleted: () => _draft.setValue('tags', [
                      ..._tags.where((other) => other != tag),
                    ]),
                  ),
                ActionChip(
                  avatar: const Icon(Icons.add, size: 16),
                  label: const Text('Tag'),
                  onPressed: () => unawaited(_addTag(_tags)),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 12, 4),
            child: TextFormField(
              key: ValueKey('summary ${_draft.revision}'),
              initialValue: '${_draft.data['summary'] ?? ''}',
              maxLength: 200,
              decoration: const InputDecoration(
                isDense: true,
                hintText: 'One-line summary',
                counterText: '',
              ),
              onChanged: (value) => _draft.setValue('summary', value),
            ),
          ),
        ],
      ),
    );
  }

  /// The pack's fields: a form, or for stat blocks a sheet with an Edit switch.
  Widget _details(TypeDefinition type, double maxHeight) {
    if (type.fields.isEmpty) return const SizedBox.shrink();
    final sheet = type.view == 'statblock';
    final open = _detailsOpen || sheet;
    final Widget content = sheet && !_editingStats
        ? StatView(fields: type.fields, data: _draft.data, view: _view(context))
        : Column(
            key: ValueKey('form ${_draft.revision}'),
            children: [
              for (final field in type.fields)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: FieldEditor(
                    key: ValueKey(field.key),
                    field: field,
                    value: _draft.data[field.key],
                    onChanged: (value) => _draft.setValue(field.key, value),
                    choices: (type) => [
                      for (final c in _choices())
                        if (type == null || c.ref.type == type)
                          (ref: c.ref, name: c.name),
                    ],
                  ),
                ),
            ],
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              if (sheet)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Text(
                    'Stat block',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                )
              else
                TextButton.icon(
                  icon: Icon(
                    _detailsOpen ? Icons.expand_less : Icons.expand_more,
                  ),
                  label: const Text('Details'),
                  onPressed: () => setState(() => _detailsOpen = !_detailsOpen),
                ),
              const Spacer(),
              if (sheet)
                TextButton.icon(
                  icon: Icon(_editingStats ? Icons.check : Icons.edit_outlined),
                  label: Text(_editingStats ? 'Done' : 'Edit stats'),
                  onPressed: () =>
                      setState(() => _editingStats = !_editingStats),
                ),
            ],
          ),
        ),
        if (type.view == 'encounter') _encounterXp(),
        if (open)
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: content,
            ),
          ),
        const Divider(height: 1),
      ],
    );
  }

  /// The plain sum of XP for the listed creatures. Nothing else is claimed.
  Widget _encounterXp() {
    final sum = encounterXp(_draft.data, (ref) {
      final xp = _c.repo.read(ref)?.parsed.data?['xp'];
      return xp is int ? xp : null;
    });
    final missing = sum.unknown.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      child: Semantics(
        liveRegion: true,
        child: Text(
          'Total XP from listed creatures: ${sum.total}'
          '${missing == 0 ? '' : ' ($missing listed with no XP, not counted)'}',
          style: Theme.of(context).textTheme.titleSmall,
        ),
      ),
    );
  }

  /// The map picture with its pins. [pins] overrides the file's pins (the
  /// players' preview passes the filtered list).
  Widget _map({required bool editable, Map<String, Object?>? data}) {
    final source = data ?? _draft.data;
    final image = source['image'];
    return MapPane(
      files: _c.repo.files,
      imagePath: image is String && image.isNotEmpty ? image : null,
      pins: parsePins(source['pins']),
      summaryOf: (ref) {
        final parsed = EntityRef.tryParse(ref);
        final entry = parsed == null ? null : _c.repo.index[parsed];
        return entry == null
            ? null
            : (name: entry.name, summary: entry.summary);
      },
      choices: () => [for (final e in _choices()) (ref: e.ref, name: e.name)],
      onOpen: (ref) => unawaited(_c.openEntry(ref)),
      onCreateStub: editable ? (ref) => unawaited(_c.createStub(ref)) : null,
      onPinsChanged: editable
          ? (pins) => _draft.setValue('pins', pinsToData(pins))
          : null,
      onChooseImage: editable ? () => unawaited(_chooseMapImage()) : null,
    );
  }

  Future<void> _chooseMapImage() async {
    final picked = await _c.platform.pickImages();
    if (picked.isEmpty) return;
    final path = await _c.addImageFile(picked.first, folder: 'maps');
    if (path != null && mounted) _draft.setValue('image', path);
  }

  Widget _editor() => BodyEditor(
    key: ValueKey('body ${_draft.revision}'),
    draft: _draft,
    hooks: EditorHooks(
      files: _c.repo.files,
      choices: _choices,
      nameOf: (ref) => _c.repo.index[ref]?.name,
      openEntry: (ref) => unawaited(_c.openEntry(ref)),
      openLink: (href) => unawaited(confirmAndOpen(context, _c.platform, href)),
      addImage: _addBodyImage,
    ),
  );

  Widget _playersPage(TypeDefinition type) {
    bool canSee(EntityRef ref) => _c.repo.index[ref]?.playersCanSee ?? false;
    final data = playerData(type, _draft.data, canSee);
    final blocks = playerBlocks(_draft.markdown.blocks, canSee);
    final view = _view(context);
    final text = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Back to the list',
              icon: const Icon(Icons.arrow_back),
              onPressed: () => unawaited(_c.leaveEntry()),
            ),
            Expanded(child: Text('${data['name']}', style: text.headlineSmall)),
          ],
        ),
        if (data['summary'] case final String summary) Text(summary),
        for (final image in imagesOf(data))
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Column(
              children: [
                SizedBox(
                  height: 240,
                  child: CampaignImage(
                    files: _c.repo.files,
                    path: '${image['file']}',
                    thumbnail: false,
                    fit: BoxFit.contain,
                    label: '${image['alt'] ?? ''}',
                  ),
                ),
                if (image['caption'] case final String caption) Text(caption),
              ],
            ),
          ),
        if (type.view == 'map')
          SizedBox(height: 460, child: _map(editable: false, data: data)),
        const SizedBox(height: 12),
        StatView(fields: type.fields, data: data, view: view),
        const SizedBox(height: 12),
        MarkdownView(blocks, view: view),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _draft,
    builder: (context, _) {
      final type = _c.repo.pack.type(_draft.ref.type);
      if (type == null || _draft.missing) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 40),
              const SizedBox(height: 8),
              Text(
                'This file can\'t be read any more. '
                '${_draft.error ?? 'It was moved, deleted or its header is '
                        'broken.'}',
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _c.discardEntry,
                child: const Text('Back to the list'),
              ),
            ],
          ),
        );
      }
      if (_c.playersView) return _playersPage(type);
      return DropTarget(
        onDragDone: (details) {
          setState(() => _dropping = false);
          unawaited(_drop(details));
        },
        onDragEntered: (_) => setState(() => _dropping = true),
        onDragExited: (_) => setState(() => _dropping = false),
        child: LayoutBuilder(
          builder: (context, box) {
            // A map needs the room more than the side panel does.
            final panel =
                _panelOpen ?? box.maxWidth >= (type.view == 'map' ? 1100 : 640);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_dropping)
                  const Padding(
                    padding: EdgeInsets.all(8),
                    child: Text('Drop images to add them to this entry'),
                  ),
                _header(type, panel),
                if (_draft.error case final error?)
                  NoticeBanner(
                    message: error,
                    actionLabel: _draft.conflict != null
                        ? 'Resolve…'
                        : 'Discard changes',
                    onAction: _draft.conflict != null
                        ? () => unawaited(_resolveConflict())
                        : _draft.reload,
                  ),
                if (_draft.bodyReadOnly)
                  NoticeBanner(
                    icon: Icons.lock_outline,
                    message:
                        'The body is read only: it uses Markdown the app '
                        'can\'t save back (${_draft.markdown.unsupported.join(', ')}). '
                        'Edit the file in another program to change it.',
                  ),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, main) => Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (type.view == 'map') ...[
                                _details(type, main.maxHeight * 0.3),
                                Expanded(flex: 5, child: _map(editable: true)),
                                const Divider(height: 1),
                                Expanded(flex: 2, child: _editor()),
                              ] else ...[
                                _details(type, main.maxHeight * 0.5),
                                Expanded(child: _editor()),
                              ],
                            ],
                          ),
                        ),
                      ),
                      if (panel)
                        SizedBox(
                          width: box.maxWidth >= 860 ? 280 : 240,
                          child: SidePanel(campaign: _c, draft: _draft),
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      );
    },
  );
}

class _ConflictDialog extends StatefulWidget {
  const _ConflictDialog({required this.mine, required this.theirs});

  final String mine;
  final String theirs;

  @override
  State<_ConflictDialog> createState() => _ConflictDialogState();
}

class _ConflictDialogState extends State<_ConflictDialog> {
  bool _both = false;

  Widget _version(String title, String text) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleSmall),
        Expanded(
          child: SingleChildScrollView(
            child: SelectableText(
              text,
              style: const TextStyle(fontFamily: 'monospace'),
            ),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('This file changed outside the app'),
    content: SizedBox(
      width: _both ? 820 : 460,
      height: _both ? 420 : null,
      child: _both
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _version('Mine', widget.mine),
                const SizedBox(width: 16),
                _version('On disk', widget.theirs),
              ],
            )
          : const Text(
              'You have unsaved changes here and the file was also changed '
              'somewhere else. Nothing has been overwritten.',
            ),
    ),
    actions: [
      if (!_both)
        TextButton(
          autofocus: true,
          onPressed: () => setState(() => _both = true),
          child: const Text('View both'),
        ),
      TextButton(
        onPressed: () => Navigator.of(context).pop(false),
        child: const Text('Take disk version'),
      ),
      FilledButton(
        onPressed: () => Navigator.of(context).pop(true),
        child: const Text('Keep mine'),
      ),
    ],
  );
}
