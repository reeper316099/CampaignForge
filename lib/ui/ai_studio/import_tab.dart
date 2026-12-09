/// The Import tab: bring an AI's reply into the campaign, safely.
library;

import 'dart:async';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/format/issue.dart';
import '../../domain/importing/diff.dart';
import '../../domain/importing/import_session.dart';
import '../../domain/importing/plan.dart';
import '../campaign/campaign_controller.dart';
import '../common/dialogs.dart';
import '../common/empty_state.dart';
import '../common/links.dart';
import '../entity/markdown_view.dart';
import '../entity/stat_view.dart';
import '../entity/view_context.dart';
import '../theme/tokens.dart';
import 'studio_controller.dart';

/// The whole tab; shows whichever step the import is on.
class ImportTab extends StatefulWidget {
  /// Creates the tab.
  const ImportTab({required this.campaign, super.key});

  /// Campaign state.
  final CampaignController campaign;

  @override
  State<ImportTab> createState() => _ImportTabState();
}

class _ImportTabState extends State<ImportTab> {
  final _paste = TextEditingController();
  bool _dropping = false;

  StudioController get _studio => widget.campaign.studio;

  @override
  void dispose() {
    _paste.dispose();
    super.dispose();
  }

  Future<void> _drop(DropDoneDetails details) async {
    setState(() => _dropping = false);
    if (details.files.length != 1) {
      _studio
        ..message = 'Drop one zip, folder or text file at a time.'
        ..notifyListeners();
      return;
    }
    await _studio.checkDropped(details.files.first.path);
  }

  Widget _start(BuildContext context) {
    final t = ForgeTokens.of(context);
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          'Paste the AI\'s whole reply here',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _paste,
          minLines: 8,
          maxLines: 14,
          decoration: const InputDecoration(
            hintText: '=====FORGE FILE: entities/npcs/example.md=====\n…',
            alignLabelWithHint: true,
          ),
          style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              icon: const Icon(Icons.fact_check_outlined),
              label: const Text('Check pasted reply'),
              onPressed: () => unawaited(_studio.checkPaste(_paste.text)),
            ),
            OutlinedButton.icon(
              icon: const Icon(Icons.description_outlined),
              label: const Text('Choose .md or text file…'),
              onPressed: () async {
                final path = await widget.campaign.platform.pickTextFile();
                if (path != null) await _studio.checkDropped(path);
              },
            ),
            OutlinedButton.icon(
              icon: const Icon(Icons.folder_zip_outlined),
              label: const Text('Choose zip…'),
              onPressed: () async {
                final path = await widget.campaign.platform.pickZip();
                if (path != null) await _studio.checkZip(path);
              },
            ),
            OutlinedButton.icon(
              icon: const Icon(Icons.folder_open),
              label: const Text('Choose folder…'),
              onPressed: () async {
                final path = await widget.campaign.platform.pickFolder(
                  confirmLabel: 'Import this folder',
                );
                if (path != null) await _studio.checkFolder(path);
              },
            ),
          ],
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            border: Border.all(
              color: _dropping ? t.primary : t.border,
              width: _dropping ? 2 : 1,
            ),
            borderRadius: BorderRadius.circular(t.radius),
          ),
          child: Column(
            children: [
              const Icon(Icons.move_to_inbox_outlined, size: 32),
              const SizedBox(height: 8),
              Text(
                _dropping
                    ? 'Drop it to check it'
                    : 'Or drop a zip, a folder or a text file anywhere here',
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'Nothing is written until you review the result and choose what to '
          'accept. A backup is made first, and you can undo the import later.',
        ),
      ],
    );
  }

  Widget _reading(ImportReading stage) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const CircularProgressIndicator(),
        const SizedBox(height: 12),
        Text('Checking ${stage.label}…'),
        if (stage.total > 0) Text('${stage.done} of ${stage.total} files'),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: _studio.cancelReading,
          child: const Text('Cancel'),
        ),
      ],
    ),
  );

  Widget _done(ImportDone done) {
    final record = done.record;
    return EmptyState(
      icon: Icons.check_circle_outline,
      title:
          'Imported ${record.files.length} '
          '${record.files.length == 1 ? 'entry' : 'entries'}',
      message: [
        'They are marked "AI draft" until you read them and mark them '
            'reviewed.',
        ...done.notes,
      ].join('\n'),
      action: Wrap(
        spacing: 8,
        children: [
          FilledButton(
            onPressed: () => widget.campaign.go(const ReviewSection()),
            child: const Text('Open the review queue'),
          ),
          OutlinedButton(
            onPressed: () => unawaited(_studio.undo(record.id)),
            child: const Text('Undo this import'),
          ),
          TextButton(
            onPressed: _studio.startOver,
            child: const Text('Import something else'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => DropTarget(
    onDragEntered: (_) => setState(() => _dropping = true),
    onDragExited: (_) => setState(() => _dropping = false),
    onDragDone: (d) => unawaited(_drop(d)),
    child: ListenableBuilder(
      listenable: _studio,
      builder: (context, _) => switch (_studio.stage) {
        ImportIdle() => _start(context),
        final ImportReading r => _reading(r),
        ImportReview() => _Review(campaign: widget.campaign),
        final ImportDone d => _done(d),
      },
    ),
  );
}

/// The checked import, with a decision for each item.
class _Review extends StatelessWidget {
  const _Review({required this.campaign});

  final CampaignController campaign;

  @override
  Widget build(BuildContext context) {
    final s = campaign.studio;
    final session = s.session;
    if (session == null) return const SizedBox.shrink();
    final fresh = session.of(ItemKind.fresh).length;
    final updates = session.of(ItemKind.update).length;
    final unchanged = session.items.where((i) => i.unchanged).length;
    final invalid = session.of(ItemKind.invalid).length;
    final general = session.issues
        .where((i) => i.severity != Severity.info)
        .toList();
    final missing = s.missingLinks;
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Review: ${session.raw.label}', style: text.titleMedium),
              const SizedBox(height: 4),
              Semantics(
                liveRegion: true,
                child: Text(
                  '$fresh new · ${updates - unchanged} changed · '
                  '$unchanged unchanged · '
                  '$invalid with errors · ${s.chosenCount} chosen',
                ),
              ),
              if (updates > 0 && s.changedUpdateCount == 0 && fresh == 0)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Everything in this reply is already in your campaign '
                    'exactly as written, so there is nothing to replace. If '
                    'you expected new information, it was probably imported '
                    'already, or the reply did not contain it.',
                    style: text.bodySmall,
                  ),
                ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    icon: const Icon(Icons.download_done),
                    label: Text('Apply ${s.chosenCount} chosen'),
                    onPressed: s.chosenCount == 0
                        ? null
                        : () => unawaited(s.apply()),
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.done_all),
                    label: const Text('Accept all valid new items'),
                    onPressed: fresh == 0 ? null : s.acceptAllNew,
                  ),
                  if (s.changedUpdateCount > 0)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.sync_alt),
                      label: Text(
                        'Replace all ${s.changedUpdateCount} changed',
                      ),
                      onPressed: () async {
                        final ok = await askConfirm(
                          context,
                          title: 'Replace existing entries?',
                          message:
                              'This chooses "Replace existing" for '
                              '${s.changedUpdateCount} entries that already '
                              'exist, including any you edited by hand. '
                              'Nothing is written until you press Apply, '
                              'and every import can be undone.',
                          confirm: 'Choose them',
                        );
                        if (ok) s.replaceAllChanged();
                      },
                    ),
                  if (s.chosenCount > 0)
                    TextButton(
                      onPressed: s.skipAll,
                      child: const Text('Skip all'),
                    ),
                  if (invalid > 0 ||
                      session.issues.any((i) => i.severity == Severity.error))
                    OutlinedButton.icon(
                      icon: const Icon(Icons.healing),
                      label: const Text('Copy fix request'),
                      onPressed: () => unawaited(s.copyFixRequest()),
                    ),
                  TextButton(
                    onPressed: s.discard,
                    child: const Text('Discard'),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            children: [
              if (session.raw.notes.isNotEmpty)
                _Section(
                  title: 'AI notes',
                  icon: Icons.sticky_note_2_outlined,
                  child: SelectableText(session.raw.notes),
                ),
              if (general.isNotEmpty)
                _Section(
                  title: 'Problems with the whole input',
                  icon: Icons.error_outline,
                  child: _IssueList(general),
                ),
              if (missing.isNotEmpty)
                _Section(
                  title: 'Links that point at nothing (${missing.length})',
                  icon: Icons.link_off,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(missing.join(', ')),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: s.createStubs,
                        title: const Text('Create stubs for these'),
                        subtitle: const Text(
                          'Empty placeholder entries, marked "AI draft" and '
                          'tagged stub. Otherwise the links stay broken.',
                        ),
                        onChanged: (v) => s.setCreateStubs(value: v ?? false),
                      ),
                    ],
                  ),
                ),
              for (final (i, item) in session.items.indexed)
                _ItemCard(
                  key: ValueKey('${item.path} $i'),
                  campaign: campaign,
                  item: item,
                  index: i,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.icon,
    required this.child,
  });

  final String title;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = ForgeTokens.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: t.surface,
        border: Border.all(color: t.border),
        borderRadius: BorderRadius.circular(t.radius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18),
              const SizedBox(width: 6),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Material(type: MaterialType.transparency, child: child),
        ],
      ),
    );
  }
}

class _IssueList extends StatelessWidget {
  const _IssueList(this.issues);

  final List<Issue> issues;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final issue in issues)
        Padding(
          padding: const EdgeInsets.only(bottom: 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                switch (issue.severity) {
                  Severity.error => Icons.error_outline,
                  Severity.warning => Icons.warning_amber,
                  Severity.info => Icons.info_outline,
                },
                size: 16,
                semanticLabel: switch (issue.severity) {
                  Severity.error => 'Error',
                  Severity.warning => 'Warning',
                  Severity.info => 'Note',
                },
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${issue.line == null ? '' : 'line ${issue.line}: '}'
                  '${issue.message}',
                ),
              ),
            ],
          ),
        ),
    ],
  );
}

String _decisionLabel(Decision d, ItemKind kind) => switch (d) {
  Decision.skip => 'Skip',
  Decision.accept => 'Accept',
  Decision.replace => 'Replace existing',
  Decision.keepBoth => 'Keep both',
};

class _ItemCard extends StatefulWidget {
  const _ItemCard({
    required this.campaign,
    required this.item,
    required this.index,
    super.key,
  });

  final CampaignController campaign;
  final ImportItem item;
  final int index;

  @override
  State<_ItemCard> createState() => _ItemCardState();
}

class _ItemCardState extends State<_ItemCard> {
  bool _open = false;

  ViewContext _view() {
    final c = widget.campaign;
    final names = {
      for (final i in c.studio.session?.items ?? const <ImportItem>[])
        if (i.ref != null) i.ref: i.name,
    };
    return ViewContext(
      files: c.repo.files,
      nameOf: (ref) => c.repo.index[ref]?.name ?? names[ref],
      openEntry: (_) {},
      openLink: (context, href) =>
          unawaited(confirmAndOpen(context, c.platform, href)),
    );
  }

  Widget _changes(BuildContext context) {
    final item = widget.item;
    final before = item.existing;
    if (before == null) return const SizedBox.shrink();
    final c = widget.campaign;
    final oldData = c.repo.read(item.ref!)?.parsed.data ?? const {};
    final fields = diffFields(oldData, item.data);
    final lines = diffLines(before, item.content);
    final changed = lines.any((l) => l.kind != DiffKind.same);
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('What would change', style: text.titleSmall),
        if (!changed) const Text('Nothing: the file would be identical.'),
        for (final f in fields)
          Text(
            '${f.key}: ${f.before == null
                ? 'added'
                : f.after == null
                ? 'removed'
                : 'changed'}',
          ),
        const SizedBox(height: 6),
        if (changed)
          Container(
            padding: const EdgeInsets.all(8),
            color: ForgeTokens.of(context).surface2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final line in lines)
                  Text(
                    '${switch (line.kind) {
                      DiffKind.added => '+ ',
                      DiffKind.removed => '− ',
                      DiffKind.same => '  ',
                    }}${line.text}',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final c = widget.campaign;
    final s = c.studio;
    final t = ForgeTokens.of(context);
    final type = item.ref == null ? null : c.repo.pack.type(item.ref!.type);
    final choice = s.decisions[widget.index] ?? Decision.skip;
    final errors = item.issues.where((i) => i.severity == Severity.error);
    final warnings = item.issues.where((i) => i.severity == Severity.warning);
    final (kindIcon, kindLabel) = switch (item.kind) {
      ItemKind.fresh => (Icons.add_circle_outline, 'New'),
      ItemKind.update when item.unchanged => (
        Icons.check_circle_outline,
        'Unchanged',
      ),
      ItemKind.update => (Icons.sync_alt, 'Update'),
      ItemKind.invalid => (Icons.block, 'Has errors'),
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: t.surface,
        border: Border.all(color: t.border),
        borderRadius: BorderRadius.circular(t.radius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(kindIcon, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.kind == ItemKind.invalid ? item.path : item.name,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    Text(
                      '$kindLabel · ${item.kind == ItemKind.invalid ? '' : '${item.path} · '}'
                      '${errors.length} error${errors.length == 1 ? '' : 's'} · '
                      '${warnings.length} warning${warnings.length == 1 ? '' : 's'}',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: t.textMuted),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                icon: Icon(_open ? Icons.expand_less : Icons.expand_more),
                label: Text(_open ? 'Hide' : 'Details'),
                onPressed: () => setState(() => _open = !_open),
              ),
            ],
          ),
          Wrap(
            spacing: 6,
            children: [
              for (final d
                  in item.unchanged
                      ? const [Decision.skip]
                      : choicesFor(item.kind))
                ChoiceChip(
                  label: Text(_decisionLabel(d, item.kind)),
                  selected: choice == d,
                  onSelected: item.kind == ItemKind.invalid
                      ? null
                      : (_) => s.decide(widget.index, d),
                ),
            ],
          ),
          if (_open) ...[
            const SizedBox(height: 8),
            if (item.issues.isNotEmpty) _IssueList(item.issues),
            if (item.kind == ItemKind.update) ...[
              const SizedBox(height: 8),
              _changes(context),
            ],
            if (item.kind != ItemKind.invalid && type != null) ...[
              const SizedBox(height: 8),
              Text('Preview', style: Theme.of(context).textTheme.titleSmall),
              StatView(fields: type.fields, data: item.data, view: _view()),
              const SizedBox(height: 8),
              MarkdownView(item.markdown.blocks, view: _view()),
            ],
          ],
        ],
      ),
    );
  }
}
